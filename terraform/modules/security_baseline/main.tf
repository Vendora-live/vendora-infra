data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id

  tags = {
    Component = "security"
  }
}

# Account-wide guard rail: no bucket in this account can ever be made public.
resource "aws_s3_account_public_access_block" "account" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# New EBS volumes are encrypted without anyone having to remember to ask.
resource "aws_ebs_encryption_by_default" "this" {
  enabled = true
}

resource "aws_iam_account_password_policy" "this" {
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  password_reuse_prevention      = 24
  allow_users_to_change_password = true
}

# Reports resources shared outside this account (free for ACCOUNT-type analyzers).
resource "aws_accessanalyzer_analyzer" "this" {
  analyzer_name = "vendora-account"
  type          = "ACCOUNT"

  tags = local.tags
}
