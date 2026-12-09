variable "name_prefix" {
  description = "Prefix for audit resource names."
  type        = string
}

variable "enable_cloudtrail" {
  description = "Create the multi-region CloudTrail trail. One trail per account is enough; disable it in a second environment that shares the account."
  type        = bool
  default     = true
}

variable "enable_config" {
  description = "Enable the AWS Config recorder and managed rules. Only one recorder can exist per account and region."
  type        = bool
  default     = true
}

variable "record_global_resources" {
  description = "Record global resources (IAM) in this region. Enable in exactly one region per account."
  type        = bool
  default     = true
}

variable "enable_ebs_encryption_by_default" {
  description = "Turn on EBS encryption by default for this account and region."
  type        = bool
  default     = true
}

variable "archive_after_days" {
  description = "Days before audit logs move to S3 Glacier Flexible Retrieval."
  type        = number
  default     = 90
}

variable "log_retention_days" {
  description = "Days to keep audit logs before they expire. Set this to your compliance retention requirement."
  type        = number
  default     = 365

  validation {
    condition     = var.log_retention_days > var.archive_after_days
    error_message = "log_retention_days must be greater than archive_after_days."
  }
}

variable "force_destroy" {
  description = "Allow the audit bucket to be deleted while it holds logs. Keep false for anything but throwaway tests."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
