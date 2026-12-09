output "bucket_name" {
  description = "Audit log bucket."
  value       = module.audit_bucket.id
}

output "kms_key_arn" {
  description = "KMS key that encrypts audit logs."
  value       = aws_kms_key.audit.arn
}

output "cloudtrail_arn" {
  description = "CloudTrail trail ARN, if created."
  value       = try(aws_cloudtrail.this[0].arn, null)
}

output "config_rule_names" {
  description = "AWS Config managed rules that were created."
  value       = keys(aws_config_config_rule.this)
}
