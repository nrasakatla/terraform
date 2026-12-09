output "vpc_id" {
  description = "VPC ID."
  value       = module.network.vpc_id
}

output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = module.eks.cluster_endpoint
}

output "configure_kubectl" {
  description = "Command to point kubectl at the cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "data_lake_buckets" {
  description = "Data lake bucket per zone."
  value       = module.data_lake.bucket_names
}

output "glue_database" {
  description = "Glue Data Catalog database."
  value       = module.data_lake.glue_database_name
}

output "audit_bucket" {
  description = "Bucket holding CloudTrail and AWS Config history."
  value       = module.audit.bucket_name
}
