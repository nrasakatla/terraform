locals {
  name = "${var.project}-${var.environment}"

  tags = {
    Project     = var.project
    Environment = var.environment
  }
}

module "network" {
  source = "../../modules/network"

  name                    = local.name
  cidr                    = var.vpc_cidr
  az_count                = var.az_count
  single_nat_gateway      = var.single_nat_gateway
  flow_log_retention_days = var.log_retention_days
  cluster_name            = local.name

  tags = local.tags
}

module "eks" {
  source = "../../modules/eks"

  cluster_name       = local.name
  kubernetes_version = var.kubernetes_version

  vpc_id                   = module.network.vpc_id
  subnet_ids               = module.network.private_subnet_ids
  control_plane_subnet_ids = module.network.intra_subnet_ids

  endpoint_public_access       = var.endpoint_public_access
  endpoint_public_access_cidrs = var.admin_cidrs
  log_retention_days           = var.log_retention_days

  system_node_instance_types = var.system_node_instance_types
  system_node_min_size       = var.system_node_min_size
  system_node_max_size       = var.system_node_max_size
  system_node_desired_size   = var.system_node_desired_size

  karpenter_chart_version       = var.karpenter_chart_version
  karpenter_spot_cpu_limit      = var.karpenter_spot_cpu_limit
  karpenter_on_demand_cpu_limit = var.karpenter_on_demand_cpu_limit

  tags = local.tags
}

module "data_lake" {
  source = "../../modules/data-lake"

  name_prefix   = local.name
  zones         = var.data_lake_zones
  force_destroy = var.force_destroy

  tags = local.tags
}

module "audit" {
  source = "../../modules/audit"

  name_prefix             = local.name
  enable_cloudtrail       = var.enable_cloudtrail
  enable_config           = var.enable_config
  record_global_resources = var.record_global_resources
  log_retention_days      = var.audit_log_retention_days
  force_destroy           = var.force_destroy

  tags = local.tags
}
