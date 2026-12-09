variable "name_prefix" {
  description = "Prefix for bucket, key and database names."
  type        = string
}

variable "zones" {
  description = "Data lake zones; one bucket is created per zone."
  type        = list(string)
  default     = ["raw", "curated"]

  validation {
    condition     = length(var.zones) > 0 && alltrue([for z in var.zones : can(regex("^[a-z0-9-]+$", z))])
    error_message = "zones must be a non-empty list of lowercase names (a-z, 0-9, -)."
  }
}

variable "infrequent_access_after_days" {
  description = "Days before objects move to S3 Standard-IA."
  type        = number
  default     = 30

  validation {
    condition     = var.infrequent_access_after_days >= 30
    error_message = "S3 requires at least 30 days before a transition to Standard-IA."
  }
}

variable "noncurrent_version_retention_days" {
  description = "Days to keep previous object versions."
  type        = number
  default     = 30
}

variable "access_log_retention_days" {
  description = "Days to keep S3 server access logs."
  type        = number
  default     = 90
}

variable "glue_database_name" {
  description = "Glue database name. Defaults to <name_prefix>_lake."
  type        = string
  default     = null
}

variable "force_destroy" {
  description = "Allow buckets to be deleted while they hold data. Keep false outside throwaway environments."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
