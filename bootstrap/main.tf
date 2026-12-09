################################################################################
# Bootstrap: the S3 bucket that holds Terraform state for every environment.
# Run once per account with local state:
#   terraform init && terraform apply -var="region=ap-south-1"
# Then put the bucket name in envs/<env>/backend.hcl.
################################################################################

terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59, < 7.0"
    }
  }
}

variable "region" {
  description = "AWS region for the state bucket."
  type        = string
}

variable "project" {
  description = "Project name, used in the bucket name."
  type        = string
  default     = "platform"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      Purpose   = "terraform-state"
      ManagedBy = "Terraform"
    }
  }
}

data "aws_caller_identity" "current" {}

module "state_bucket" {
  source = "../modules/s3-secure-bucket"

  bucket_name = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}-${var.region}"

  # Old state versions are the undo button: keep them for 90 days
  lifecycle_rules = [{
    id                         = "expire-old-state-versions"
    noncurrent_expiration_days = 90
  }]
}

output "state_bucket" {
  description = "Use this as `bucket` in envs/<env>/backend.hcl."
  value       = module.state_bucket.id
}
