output "bucket_names" {
  description = "Bucket name per zone."
  value       = { for zone, bucket in module.zone : zone => bucket.id }
}

output "bucket_arns" {
  description = "Bucket ARN per zone."
  value       = { for zone, bucket in module.zone : zone => bucket.arn }
}

output "access_log_bucket_name" {
  description = "Bucket receiving S3 server access logs."
  value       = module.access_logs.id
}

output "kms_key_arn" {
  description = "KMS key encrypting the data lake."
  value       = aws_kms_key.lake.arn
}

output "glue_database_name" {
  description = "Glue Data Catalog database."
  value       = aws_glue_catalog_database.lake.name
}
