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

mock_provider "cloudflare" {
  mock_data "cloudflare_zone" {
    defaults = {
      zone_id = "023e105f4ecef8ad9ca31a8372d0c353"
    }
  }
}

mock_provider "random" {}
mock_provider "tls" {}

variables {
  alert_emails = ["ops@example.com"]
}

run "resource_group_queries_project_tag" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
    cloudflare    = cloudflare
    random        = random
    tls           = tls
  }

  assert {
    condition     = jsondecode(aws_resourcegroups_group.vendora.resource_query[0].query).TagFilters[0].Key == "Project" && jsondecode(aws_resourcegroups_group.vendora.resource_query[0].query).TagFilters[0].Values == ["vendora"]
    error_message = "Resource group must select resources by Project=vendora."
  }

  assert {
    condition     = aws_resourcegroups_group.vendora.resource_query[0].type == "TAG_FILTERS_1_0"
    error_message = "Resource group must use TAG_FILTERS_1_0."
  }
  assert {
    condition     = can(regex("^[\\sa-zA-Z0-9_.-]*$", aws_resourcegroups_group.vendora.description))
    error_message = "Resource group description may only contain letters, digits, spaces, '_', '.', '-' (AWS API pattern)."
  }
}

run "modules_are_wired" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
    cloudflare    = cloudflare
    random        = random
    tls           = tls
  }

  assert {
    condition     = output.budget_names == ["vendora-monthly-actual", "vendora-monthly-forecast"]
    error_message = "The budget module must be composed into this root."
  }
  assert {
    condition     = output.cloudtrail_bucket_name == "vendora-cloudtrail-123456789012"
    error_message = "The security_baseline module must be composed into this root."
  }
  assert {
    condition     = output.alerts_topic_arn == "arn:aws:sns:us-east-1:123456789012:vendora-security-alerts"
    error_message = "The alerts topic must be exposed from the us-east-1 provider."
  }
}

run "ops_bucket_and_secrets_wired" {
  command = apply

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
    cloudflare    = cloudflare
    random        = random
    tls           = tls
  }

  assert {
    condition     = output.ops_bucket_name == "vendora-ops-123456789012"
    error_message = "The ops_bucket module must be composed into this root."
  }
  assert {
    condition     = length(module.app_secrets.parameter_names) == 7
    error_message = "The app_secrets module must be composed into this root."
  }
}
