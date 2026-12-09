output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = module.eks.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded cluster CA certificate."
  value       = module.eks.cluster_certificate_authority_data
}

output "cluster_version" {
  description = "Kubernetes version of the cluster."
  value       = module.eks.cluster_version
}

output "cluster_kms_key_arn" {
  description = "KMS key used to encrypt Kubernetes secrets."
  value       = module.eks.kms_key_arn
}

output "node_security_group_id" {
  description = "Shared node security group ID."
  value       = module.eks.node_security_group_id
}

output "karpenter_node_role_name" {
  description = "IAM role used by Karpenter-launched nodes."
  value       = module.karpenter.node_iam_role_name
}

output "karpenter_queue_name" {
  description = "SQS queue Karpenter uses for Spot interruption and rebalance events."
  value       = module.karpenter.queue_name
}
