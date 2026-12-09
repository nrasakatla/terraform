terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59, < 7.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.0, < 4.0"
    }
  }

  # Partial configuration: pass bucket, key and region with
  #   terraform init -backend-config=backend.hcl
  # See backend.hcl.example. State locking uses S3 native lock files.
  backend "s3" {}
}
