################################################################################
# Data lake storage
# One KMS-encrypted bucket per zone (raw, curated, ...), server access logs to a
# separate bucket, lifecycle tiering, and a Glue Data Catalog database.
################################################################################

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  access_log_bucket_name = "${var.name_prefix}-s3-access-logs-${local.account_id}-${local.region}"
  glue_database_name     = coalesce(var.glue_database_name, replace(lower("${var.name_prefix}_lake"), "-", "_"))
}

################################################################################
# KMS key
################################################################################

data "aws_iam_policy_document" "kms" {
  # Key policies are attached to one key, so "*" means "this key". The account-root
  # statement is the AWS default that lets IAM policies grant access to the key.
  #checkov:skip=CKV_AWS_109:Key policy resource "*" refers to this key only
  #checkov:skip=CKV_AWS_111:Key policy resource "*" refers to this key only
  #checkov:skip=CKV_AWS_356:Key policy resource "*" refers to this key only
  statement {
    sid       = "AccountAdministration"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${local.partition}:iam::${local.account_id}:root"]
    }
  }
}

resource "aws_kms_key" "lake" {
  description             = "${var.name_prefix} data lake"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json

  tags = var.tags
}

resource "aws_kms_alias" "lake" {
  name          = "alias/${var.name_prefix}-data-lake"
  target_key_id = aws_kms_key.lake.key_id
}

################################################################################
# Server access log bucket (SSE-S3: S3 log delivery does not support SSE-KMS targets)
################################################################################

data "aws_iam_policy_document" "access_logs" {
  statement {
    sid       = "S3ServerAccessLogDelivery"
    actions   = ["s3:PutObject"]
    resources = ["arn:${local.partition}:s3:::${local.access_log_bucket_name}/*"]

    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

module "access_logs" {
  source = "../s3-secure-bucket"

  bucket_name            = local.access_log_bucket_name
  force_destroy          = var.force_destroy
  additional_policy_json = data.aws_iam_policy_document.access_logs.json

  lifecycle_rules = [{
    id                         = "expire-access-logs"
    expiration_days            = var.access_log_retention_days
    noncurrent_expiration_days = 7
  }]

  tags = var.tags
}

################################################################################
# Zone buckets
################################################################################

module "zone" {
  source   = "../s3-secure-bucket"
  for_each = toset(var.zones)

  bucket_name       = "${var.name_prefix}-${each.key}-${local.account_id}-${local.region}"
  kms_key_arn       = aws_kms_key.lake.arn
  force_destroy     = var.force_destroy
  access_log_bucket = module.access_logs.id
  access_log_prefix = "${each.key}/"

  lifecycle_rules = [{
    id = "tiering"
    transitions = [{
      days          = var.infrequent_access_after_days
      storage_class = "STANDARD_IA"
    }]
    noncurrent_expiration_days = var.noncurrent_version_retention_days
  }]

  tags = merge(var.tags, { DataZone = each.key })
}

################################################################################
# Glue Data Catalog
################################################################################

resource "aws_glue_catalog_database" "lake" {
  name         = local.glue_database_name
  description  = "Tables over the ${var.name_prefix} data lake"
  location_uri = contains(var.zones, "curated") ? "s3://${module.zone["curated"].id}/" : null

  tags = var.tags
}
