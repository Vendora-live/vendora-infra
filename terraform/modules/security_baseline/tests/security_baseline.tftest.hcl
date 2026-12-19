mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

mock_provider "aws" {
  alias = "us_east_1"

  # The provider validates ARN syntax even for mocked values.
  mock_resource "aws_sns_topic" {
    defaults = {
      arn = "arn:aws:sns:us-east-1:123456789012:vendora-security-alerts"
    }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = {
      arn = "arn:aws:events:us-east-1:123456789012:rule/vendora-root-login"
    }
  }
}

variables {
  alert_emails = ["ops@example.com"]
}

run "account_level_settings" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition = alltrue([
      aws_s3_account_public_access_block.account.block_public_acls,
      aws_s3_account_public_access_block.account.block_public_policy,
      aws_s3_account_public_access_block.account.ignore_public_acls,
      aws_s3_account_public_access_block.account.restrict_public_buckets,
    ])
    error_message = "Account-wide S3 public access block must enable all four settings."
  }
  assert {
    condition     = aws_ebs_encryption_by_default.this.enabled == true
    error_message = "EBS encryption by default must be enabled."
  }
  assert {
    condition = alltrue([
      aws_iam_account_password_policy.this.minimum_password_length == 14,
      aws_iam_account_password_policy.this.require_lowercase_characters,
      aws_iam_account_password_policy.this.require_uppercase_characters,
      aws_iam_account_password_policy.this.require_numbers,
      aws_iam_account_password_policy.this.require_symbols,
      aws_iam_account_password_policy.this.password_reuse_prevention == 24,
      aws_iam_account_password_policy.this.allow_users_to_change_password,
    ])
    error_message = "Password policy: length 14, all four character classes, reuse prevention 24, users may change password."
  }
  assert {
    condition     = aws_accessanalyzer_analyzer.this.analyzer_name == "vendora-account" && aws_accessanalyzer_analyzer.this.type == "ACCOUNT"
    error_message = "Access Analyzer must be an ACCOUNT analyzer named vendora-account."
  }
}

run "cloudtrail_trail" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition = alltrue([
      aws_cloudtrail.vendora.name == "vendora",
      aws_cloudtrail.vendora.is_multi_region_trail,
      aws_cloudtrail.vendora.include_global_service_events,
      aws_cloudtrail.vendora.enable_log_file_validation,
    ])
    error_message = "Trail must be multi-region, include global events and validate log files."
  }
  assert {
    condition     = aws_cloudtrail.vendora.s3_bucket_name == "vendora-cloudtrail-123456789012" && output.cloudtrail_bucket_name == "vendora-cloudtrail-123456789012"
    error_message = "Trail bucket must be vendora-cloudtrail-<account_id>."
  }
  assert {
    condition     = length(aws_cloudtrail.vendora.event_selector) == 0 && length(aws_cloudtrail.vendora.advanced_event_selector) == 0
    error_message = "No data events (paid): management events only."
  }
}

run "cloudtrail_bucket_hardening" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.trail.block_public_acls,
      aws_s3_bucket_public_access_block.trail.block_public_policy,
      aws_s3_bucket_public_access_block.trail.ignore_public_acls,
      aws_s3_bucket_public_access_block.trail.restrict_public_buckets,
    ])
    error_message = "Trail bucket must block all public access."
  }
  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.trail.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "Trail bucket must use SSE-S3."
  }
  assert {
    condition     = aws_s3_bucket_versioning.trail.versioning_configuration[0].status == "Enabled"
    error_message = "Trail bucket versioning must be enabled."
  }
  assert {
    condition     = aws_s3_bucket.trail.force_destroy == false
    error_message = "Trail bucket must not be force-destroyable."
  }
  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.trail.rule[*].expiration[0].days) == 365 && one(aws_s3_bucket_lifecycle_configuration.trail.rule[*].noncurrent_version_expiration[0].noncurrent_days) == 30
    error_message = "Objects expire after trail_log_retention_days (365), noncurrent versions after 30 days."
  }
}

# plan, not apply: the mock provider crashes when it updates a lifecycle configuration in place.
run "retention_is_configurable" {
  command = plan

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  variables {
    trail_log_retention_days = 90
  }

  assert {
    condition     = one(aws_s3_bucket_lifecycle_configuration.trail.rule[*].expiration[0].days) == 90
    error_message = "trail_log_retention_days must drive the expiration."
  }
}

run "trail_bucket_policy_least_privilege" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Effect == "Deny" || (s.Principal == { Service = "cloudtrail.amazonaws.com" } && s.Condition.StringEquals["aws:SourceArn"] == "arn:aws:cloudtrail:eu-central-1:123456789012:trail/vendora")
    ])
    error_message = "Every Allow must be limited to the CloudTrail service principal and conditioned on the trail's aws:SourceArn."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Effect == "Deny" || (!contains(flatten([s.Action]), "*") && alltrue([for a in flatten([s.Action]) : !endswith(a, ":*")]))
    ])
    error_message = "No wildcard actions in any Allow of the trail bucket policy."
  }
  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement : s.Action if s.Effect == "Allow"
    ])) == toset(["s3:GetBucketAcl", "s3:PutObject"])
    error_message = "Allow statements may only grant s3:GetBucketAcl and s3:PutObject."
  }
  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Effect == "Allow" && s.Action == "s3:PutObject"
      && s.Resource == "arn:aws:s3:::vendora-cloudtrail-123456789012/AWSLogs/123456789012/*"
      && s.Condition.StringEquals["s3:x-amz-acl"] == "bucket-owner-full-control"
    ])
    error_message = "PutObject must be limited to AWSLogs/<account_id>/* and require bucket-owner-full-control."
  }
  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.trail.policy).Statement :
      s.Effect == "Deny" && s.Principal == "*" && s.Condition.Bool["aws:SecureTransport"] == "false"
    ])
    error_message = "The policy must deny requests that do not use TLS."
  }
}

run "root_login_alarm" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition     = aws_sns_topic.alerts.name == "vendora-security-alerts"
    error_message = "Alert topic must be vendora-security-alerts."
  }
  assert {
    condition     = length(aws_sns_topic_subscription.alerts) == 1 && alltrue([for s in aws_sns_topic_subscription.alerts : s.protocol == "email" && s.endpoint == "ops@example.com"])
    error_message = "Every alert email gets an email subscription."
  }
  assert {
    condition     = aws_cloudwatch_event_rule.root_login.name == "vendora-root-login"
    error_message = "Rule must be named vendora-root-login."
  }
  assert {
    condition = jsondecode(aws_cloudwatch_event_rule.root_login.event_pattern) == {
      "detail-type" = ["AWS Console Sign In via CloudTrail"]
      detail        = { userIdentity = { type = ["Root"] } }
    }
    error_message = "Event pattern must match console sign-ins by Root."
  }
  assert {
    condition     = aws_cloudwatch_event_target.root_login.arn == aws_sns_topic.alerts.arn && aws_cloudwatch_event_target.root_login.rule == aws_cloudwatch_event_rule.root_login.name
    error_message = "The rule must target the alerts topic."
  }
  assert {
    condition     = output.alerts_topic_arn == aws_sns_topic.alerts.arn
    error_message = "alerts_topic_arn output must expose the topic ARN."
  }
}

run "sns_policy_least_privilege" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_sns_topic_policy.alerts.policy).Statement :
      s.Effect == "Allow" && s.Principal == { Service = "events.amazonaws.com" } && s.Action == "sns:Publish"
      && s.Condition.ArnEquals["aws:SourceArn"] == aws_cloudwatch_event_rule.root_login.arn
    ])
    error_message = "Topic policy: only events.amazonaws.com may sns:Publish, only from the root-login rule."
  }
}

run "multiple_emails_get_subscriptions" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  variables {
    alert_emails = ["a@example.com", "b@example.com"]
  }

  assert {
    condition     = length(aws_sns_topic_subscription.alerts) == 2
    error_message = "One subscription per alert email."
  }
}

run "component_tag" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  assert {
    condition = alltrue([
      aws_s3_bucket.trail.tags["Component"] == "security",
      aws_cloudtrail.vendora.tags["Component"] == "security",
      aws_sns_topic.alerts.tags["Component"] == "security",
      aws_cloudwatch_event_rule.root_login.tags["Component"] == "security",
      aws_accessanalyzer_analyzer.this.tags["Component"] == "security",
    ])
    error_message = "Component tag must be security."
  }
}

run "empty_emails_rejected" {
  command = plan

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  variables {
    alert_emails = []
  }

  expect_failures = [var.alert_emails]
}

run "email_without_at_rejected" {
  command = plan

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  variables {
    alert_emails = ["not-an-email"]
  }

  expect_failures = [var.alert_emails]
}
