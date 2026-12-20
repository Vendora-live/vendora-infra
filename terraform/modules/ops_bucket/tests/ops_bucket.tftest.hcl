mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

run "bucket_name_and_tags" {
  command = apply

  assert {
    condition     = aws_s3_bucket.this.bucket == "vendora-ops-123456789012"
    error_message = "Bucket must be named vendora-ops-<account_id>."
  }
  assert {
    condition     = aws_s3_bucket.this.tags["Component"] == "ops" && aws_s3_bucket.this.force_destroy == false
    error_message = "Bucket must carry Component=ops and must not be force-destroyable."
  }
  assert {
    condition     = output.bucket_name == "vendora-ops-123456789012"
    error_message = "bucket_name output must expose the bucket."
  }
}

run "public_access_fully_blocked" {
  command = apply

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "All four public access block settings must be on."
  }
}

run "tls_only_policy" {
  command = apply

  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.this.policy).Statement :
      s.Effect == "Deny" && s.Condition.Bool["aws:SecureTransport"] == "false" && s.Action == "s3:*"
    ])
    error_message = "Bucket policy must deny every request made without TLS."
  }
}

run "versioning_encryption_lifecycle" {
  command = apply

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning must be enabled."
  }
  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "Default encryption must be SSE-S3."
  }
  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.this.rule).noncurrent_version_expiration[0].noncurrent_days == 30
    error_message = "Noncurrent versions must expire after 30 days."
  }
}

run "prefix_layout" {
  command = apply

  assert {
    condition     = toset(keys(aws_s3_object.prefix)) == toset(["config/api/", "config/ai/", "uploads/"])
    error_message = "Bucket must carry config/api/, config/ai/ and uploads/ prefixes."
  }
}
