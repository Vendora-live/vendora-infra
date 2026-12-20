data "aws_caller_identity" "current" {}

locals {
  bucket_name = "vendora-ops-${data.aws_caller_identity.current.account_id}"

  tags = {
    Component = "ops"
  }

  # S3 has no folders; zero-byte keys ending in "/" make the layout visible in
  # the console and give the EC2 role's prefix-scoped policies something to name.
  prefixes = ["config/api/", "config/ai/", "uploads/"]
}

# Holds runtime config (nginx/compose files) and product uploads. It outlives
# every `destroy` of aws-prod, so it is protected from deletion here.
# No access logging: a log bucket for a small ops bucket is not worth its cost.
#trivy:ignore:AVD-AWS-0089
resource "aws_s3_bucket" "this" {
  bucket        = local.bucket_name
  force_destroy = false

  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

# SSE-S3 (AES256): a customer KMS key would add cost; SSE-S3 still encrypts at rest.
#trivy:ignore:AVD-AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.this.arn,
          "${aws_s3_bucket.this.arn}/*",
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      },
    ]
  })

  # Serialise with the public access block (same bucket, avoids conflicting updates).
  depends_on = [aws_s3_bucket_public_access_block.this]
}

resource "aws_s3_object" "prefix" {
  for_each = toset(local.prefixes)

  bucket  = aws_s3_bucket.this.id
  key     = each.value
  content = ""

  tags = local.tags

  depends_on = [aws_s3_bucket_policy.this]
}
