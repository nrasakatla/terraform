variable "bucket_name" {
  description = "Globally unique name of the bucket."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN for SSE-KMS. Leave null to use SSE-S3 (required for S3 server access log target buckets)."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow Terraform to delete the bucket even if it still holds objects. Keep false outside throwaway environments."
  type        = bool
  default     = false
}

variable "versioning_enabled" {
  description = "Enable object versioning."
  type        = bool
  default     = true
}

variable "access_log_bucket" {
  description = "Name of the bucket that receives S3 server access logs for this bucket. Null disables access logging."
  type        = string
  default     = null
}

variable "access_log_prefix" {
  description = "Key prefix for this bucket's access logs in the access log bucket."
  type        = string
  default     = ""
}

variable "lifecycle_rules" {
  description = "Lifecycle rules. An abort-incomplete-multipart-uploads rule is always added."
  type = list(object({
    id     = string
    prefix = optional(string, "")
    transitions = optional(list(object({
      days          = number
      storage_class = string
    })), [])
    expiration_days            = optional(number)
    noncurrent_expiration_days = optional(number)
    abort_multipart_days       = optional(number)
  }))
  default = []
}

variable "additional_policy_json" {
  description = "Extra bucket policy statements (JSON) merged with the TLS-only statement, for example service write access."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags for the bucket."
  type        = map(string)
  default     = {}
}
