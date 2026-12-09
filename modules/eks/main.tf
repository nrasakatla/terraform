################################################################################
# EKS cluster
# Private-by-default control plane, KMS-encrypted secrets, full control-plane
# logging, a small managed node group for system pods, and Karpenter for
# everything else.
################################################################################

data "aws_partition" "current" {}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  endpoint_private_access      = true
  endpoint_public_access       = var.endpoint_public_access
  endpoint_public_access_cidrs = var.endpoint_public_access ? var.endpoint_public_access_cidrs : null

  # Lets the identity running Terraform install Karpenter into the cluster.
  # Add further admins with access entries rather than the aws-auth ConfigMap.
  enable_cluster_creator_admin_permissions = true

  # Kubernetes secrets are envelope-encrypted with a module-managed KMS key (default).
  enabled_log_types                      = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  cloudwatch_log_group_retention_in_days = var.log_retention_days

  addons = {
    coredns = {}
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    vpc-cni = {
      before_compute = true
    }
    aws-ebs-csi-driver = {
      pod_identity_association = [{
        role_arn        = aws_iam_role.ebs_csi.arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  vpc_id                   = var.vpc_id
  subnet_ids               = var.subnet_ids
  control_plane_subnet_ids = var.control_plane_subnet_ids

  # Small, stable node group for cluster-critical pods (CoreDNS, Karpenter itself).
  # Application capacity comes from Karpenter NodePools.
  eks_managed_node_groups = {
    system = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = var.system_node_instance_types

      min_size     = var.system_node_min_size
      max_size     = var.system_node_max_size
      desired_size = var.system_node_desired_size

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = 50
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }

      labels = {
        "karpenter.sh/controller" = "true"
        "node-role"               = "system"
      }
    }
  }

  node_security_group_tags = merge(var.tags, {
    # Only this security group should carry the discovery tag in the account
    "karpenter.sh/discovery" = var.cluster_name
  })

  tags = var.tags
}

################################################################################
# EBS CSI driver IAM (EKS Pod Identity)
################################################################################

data "aws_iam_policy_document" "ebs_csi_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ebs_csi" {
  name               = "${var.cluster_name}-ebs-csi"
  assume_role_policy = data.aws_iam_policy_document.ebs_csi_assume.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

################################################################################
# Karpenter: IAM, interruption queue, controller and NodePools
################################################################################

module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "~> 21.30"

  cluster_name = module.eks.cluster_name

  # The node role name is referenced by the EC2NodeClass, so keep it predictable
  node_iam_role_use_name_prefix   = false
  node_iam_role_name              = "${var.cluster_name}-karpenter-node"
  create_pod_identity_association = true

  # SSM Session Manager instead of SSH for node access
  node_iam_role_additional_policies = {
    AmazonSSMManagedInstanceCore = "arn:${data.aws_partition.current.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
  }

  tags = var.tags
}

resource "helm_release" "karpenter" {
  namespace  = "kube-system"
  name       = "karpenter"
  repository = "oci://public.ecr.aws/karpenter"
  chart      = "karpenter"
  version    = var.karpenter_chart_version
  wait       = false

  values = [
    yamlencode({
      # Run the controller on the managed node group, never on nodes it manages
      nodeSelector = {
        "karpenter.sh/controller" = "true"
      }
      dnsPolicy = "Default"
      settings = {
        clusterName       = module.eks.cluster_name
        clusterEndpoint   = module.eks.cluster_endpoint
        interruptionQueue = module.karpenter.queue_name
      }
    })
  ]
}

# EC2NodeClass plus Spot and On-Demand NodePools, from the local chart in this repo.
# The Karpenter chart installs the CRDs first, so this release depends on it.
resource "helm_release" "karpenter_nodepools" {
  namespace = "kube-system"
  name      = "karpenter-nodepools"
  chart     = "${path.module}/../../charts/karpenter-nodepools"

  values = [
    yamlencode({
      clusterName        = module.eks.cluster_name
      nodeRoleName       = module.karpenter.node_iam_role_name
      spotCpuLimit       = var.karpenter_spot_cpu_limit
      onDemandCpuLimit   = var.karpenter_on_demand_cpu_limit
      instanceCategories = var.karpenter_instance_categories
    })
  ]

  depends_on = [helm_release.karpenter]
}
