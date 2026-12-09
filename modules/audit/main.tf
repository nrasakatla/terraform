################################################################################
# Audit baseline
# CloudTrail (all regions, log file validation) and AWS Config with managed
# rules, both delivering to one KMS-encrypted, versioned, TLS-only bucket.
# Run this once per account (CloudTrail) and region (AWS Config).
################################################################################

data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  trail_name = "${var.name_prefix}-trail"
  trail_arn  = "arn:${local.partition}:cloudtrail:${local.region}:${local.account_id}:trail/${local.trail_name}"

  bucket_name = "${var.name_prefix}-audit-${local.account_id}-${local.region}"
  bucket_arn  = "arn:${local.partition}:s3:::${local.bucket_name}"

  config_rules = {
    s3-bucket-public-read-prohibited       = "S3_BUCKET_PUBLIC_READ_PROHIBITED"
    s3-bucket-ssl-requests-only            = "S3_BUCKET_SSL_REQUESTS_ONLY"
    encrypted-volumes                      = "ENCRYPTED_VOLUMES"
    root-account-mfa-enabled               = "ROOT_ACCOUNT_MFA_ENABLED"
    iam-root-access-key-check              = "IAM_ROOT_ACCESS_KEY_CHECK"
    cloudtrail-enabled                     = "CLOUD_TRAIL_ENABLED"
    cloudtrail-log-file-validation-enabled = "CLOUD_TRAIL_LOG_FILE_VALIDATION_ENABLED"
    vpc-flow-logs-enabled                  = "VPC_FLOW_LOGS_ENABLED"
    eks-secrets-encrypted                  = "EKS_SECRETS_ENCRYPTED"
    eks-endpoint-no-public-access          = "EKS_ENDPOINT_NO_PUBLIC_ACCESS"
  }
}

################################################################################
# KMS key for audit logs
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

  statement {
    sid       = "CloudTrailEncrypt"
    actions   = ["kms:GenerateDataKey*"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "kms:EncryptionContext:aws:cloudtrail:arn"
      values   = ["arn:${local.partition}:cloudtrail:*:${local.account_id}:trail/*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "CloudTrailDescribeKey"
    actions   = ["kms:DescribeKey"]
    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }
  }
}

resource "aws_kms_key" "audit" {
  description             = "${var.name_prefix} audit logs (CloudTrail, AWS Config)"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json

  tags = var.tags
}

resource "aws_kms_alias" "audit" {
  name          = "alias/${var.name_prefix}-audit"
  target_key_id = aws_kms_key.audit.key_id
}

################################################################################
# Audit log bucket
################################################################################

data "aws_iam_policy_document" "bucket" {
  statement {
    sid       = "CloudTrailAclCheck"
    actions   = ["s3:GetBucketAcl"]
    resources = [local.bucket_arn]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }

  statement {
    sid       = "CloudTrailWrite"
    actions   = ["s3:PutObject"]
    resources = ["${local.bucket_arn}/cloudtrail/AWSLogs/${local.account_id}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = [local.trail_arn]
    }
  }
}

module "audit_bucket" {
  source = "../s3-secure-bucket"

  bucket_name            = local.bucket_name
  kms_key_arn            = aws_kms_key.audit.arn
  force_destroy          = var.force_destroy
  additional_policy_json = data.aws_iam_policy_document.bucket.json

  lifecycle_rules = [{
    id = "archive-then-expire"
    transitions = [{
      days          = var.archive_after_days
      storage_class = "GLACIER"
    }]
    expiration_days            = var.log_retention_days
    noncurrent_expiration_days = 30
  }]

  tags = var.tags
}

################################################################################
# CloudTrail
################################################################################

resource "aws_cloudtrail" "this" {
  count = var.enable_cloudtrail ? 1 : 0

  name                          = local.trail_name
  s3_bucket_name                = module.audit_bucket.id
  s3_key_prefix                 = "cloudtrail"
  kms_key_id                    = aws_kms_key.audit.arn
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true

  tags = var.tags

  # The bucket policy must allow CloudTrail before the trail is created
  depends_on = [module.audit_bucket]
}

################################################################################
# AWS Config
################################################################################

data "aws_iam_policy_document" "config_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["config.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "config" {
  count = var.enable_config ? 1 : 0

  name               = "${var.name_prefix}-aws-config"
  assume_role_policy = data.aws_iam_policy_document.config_assume.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "config" {
  count = var.enable_config ? 1 : 0

  role       = aws_iam_role.config[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AWS_ConfigRole"
}

data "aws_iam_policy_document" "config_delivery" {
  statement {
    sid       = "BucketAcl"
    actions   = ["s3:GetBucketAcl", "s3:ListBucket"]
    resources = [module.audit_bucket.arn]
  }

  statement {
    sid       = "PutConfigHistory"
    actions   = ["s3:PutObject"]
    resources = ["${module.audit_bucket.arn}/config/AWSLogs/${local.account_id}/Config/*"]
  }

  statement {
    sid       = "EncryptConfigHistory"
    actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.audit.arn]
  }
}

resource "aws_iam_role_policy" "config_delivery" {
  count = var.enable_config ? 1 : 0

  name   = "config-delivery"
  role   = aws_iam_role.config[0].id
  policy = data.aws_iam_policy_document.config_delivery.json
}

resource "aws_config_configuration_recorder" "this" {
  count = var.enable_config ? 1 : 0

  name     = "${var.name_prefix}-recorder"
  role_arn = aws_iam_role.config[0].arn

  recording_group {
    all_supported = true
    # Record IAM and other global resources in one region only, or they are counted twice
    include_global_resource_types = var.record_global_resources
  }
}

resource "aws_config_delivery_channel" "this" {
  count = var.enable_config ? 1 : 0

  name           = "${var.name_prefix}-delivery"
  s3_bucket_name = module.audit_bucket.id
  s3_key_prefix  = "config"
  s3_kms_key_arn = aws_kms_key.audit.arn

  depends_on = [aws_config_configuration_recorder.this, aws_iam_role_policy.config_delivery]
}

resource "aws_config_configuration_recorder_status" "this" {
  count = var.enable_config ? 1 : 0

  name       = aws_config_configuration_recorder.this[0].name
  is_enabled = true

  depends_on = [aws_config_delivery_channel.this]
}

resource "aws_config_config_rule" "this" {
  for_each = var.enable_config ? local.config_rules : {}

  name = each.key

  source {
    owner             = "AWS"
    source_identifier = each.value
  }

  tags = var.tags

  depends_on = [aws_config_configuration_recorder_status.this]
}

################################################################################
# Account defaults
################################################################################

# Every new EBS volume in this region is encrypted, whoever creates it
resource "aws_ebs_encryption_by_default" "this" {
  count = var.enable_ebs_encryption_by_default ? 1 : 0

  enabled = true
}
