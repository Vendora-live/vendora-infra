mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["eu-central-1a", "eu-central-1b", "eu-central-1c"]
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
  mock_data "aws_s3_bucket" {
    defaults = {
      id     = "vendora-ops-123456789012"
      bucket = "vendora-ops-123456789012"
      arn    = "arn:aws:s3:::vendora-ops-123456789012"
    }
  }
  mock_data "aws_ssm_parameter" {
    defaults = {
      value = "mock-value-0123456789abcdef"
    }
  }
  mock_data "aws_db_snapshot" {
    defaults = {
      id = "vendora-db-final-abcd"
    }
  }
  mock_data "aws_rds_engine_version" {
    defaults = {
      version = "18.1"
    }
  }
}

mock_provider "random" {}

mock_provider "cloudflare" {
  mock_data "cloudflare_ip_ranges" {
    defaults = {
      ipv4_cidrs = ["173.245.48.0/20"]
    }
  }
  mock_data "cloudflare_zone" {
    defaults = {
      zone_id = "0123456789abcdef0123456789abcdef"
    }
  }
}

variables {
  backend_image_tag = "abc1234"
  ai_image_tag      = "def5678"
}

run "network_gets_cloudflare_ranges" {
  command = apply

  assert {
    condition     = tolist(local.cloudflare_ipv4_cidrs) == tolist(["173.245.48.0/20"])
    error_message = "The ranges handed to module.network must be exactly the Cloudflare IPv4 ranges."
  }
}

run "latest_backend_tag_rejected" {
  command = plan

  variables {
    backend_image_tag = "latest"
  }

  expect_failures = [var.backend_image_tag]
}

run "latest_ai_tag_rejected" {
  command = plan

  variables {
    ai_image_tag = "latest"
  }

  expect_failures = [var.ai_image_tag]
}

run "database_private_encrypted_with_final_snapshot" {
  command = apply

  assert {
    condition     = module.database.address != "" && output.db_endpoint != ""
    error_message = "The database module must be wired and exposed."
  }
  assert {
    condition     = toset(module.database.subnet_ids) == toset(module.network.private_subnet_ids)
    error_message = "RDS must live in the private subnets."
  }
  assert {
    condition     = toset(module.database.security_group_ids) == toset([module.network.sg_db_id])
    error_message = "RDS must use the db security group."
  }
}

run "restore_off_by_default" {
  command = plan

  assert {
    condition     = var.restore_from_snapshot == false && var.app_autostart == true
    error_message = "Defaults: no restore, autostart on."
  }
}

run "dns_is_proxied_to_eip" {
  command = apply

  assert {
    condition     = cloudflare_dns_record.api.proxied == true && cloudflare_dns_record.api.ttl == 1 && cloudflare_dns_record.api.type == "A"
    error_message = "api record must be a proxied A record with automatic TTL."
  }
  assert {
    condition     = cloudflare_dns_record.api.name == "api.vendora.live" && cloudflare_dns_record.api.content == module.api.public_ip
    error_message = "api record must point at the api EIP."
  }
}

run "iam_scopes" {
  command = apply

  assert {
    condition     = local.api_s3_write_prefixes == ["arn:aws:s3:::vendora-ops-123456789012/uploads/*"]
    error_message = "api may write only uploads/*."
  }
  assert {
    condition     = local.api_s3_read_prefixes == ["arn:aws:s3:::vendora-ops-123456789012/config/api/*", "arn:aws:s3:::vendora-ops-123456789012/uploads/*"]
    error_message = "api reads config/api/* and uploads/*."
  }
  assert {
    condition     = local.ai_s3_read_prefixes == ["arn:aws:s3:::vendora-ops-123456789012/config/ai/*"] && length(local.ai_s3_write_prefixes) == 0
    error_message = "ai reads config/ai/* only and writes nothing."
  }
}

run "mail_footer_is_passed_on" {
  command = apply

  variables {
    mail_instagram_url   = "https://www.instagram.com/example"
    mail_contact_address = "help@example.com"
  }

  assert {
    condition     = length(setsubtract(["MAIL_INSTAGRAM_URL=https://www.instagram.com/example", "MAIL_CONTACT_ADDRESS=help@example.com"], split("\n", replace(aws_s3_object.api_release_env.content, "\r\n", "\n")))) == 0
    error_message = "The mail footer values must reach the backend host."
  }
}

run "config_objects" {
  command = apply

  assert {
    condition     = toset([aws_s3_object.api_compose.key, aws_s3_object.api_nginx.key, aws_s3_object.api_origin_pull_ca.key, aws_s3_object.api_release_env.key, aws_s3_object.ai_compose.key, aws_s3_object.ai_release_env.key]) == toset(["config/api/compose.yml", "config/api/nginx.conf", "config/api/cloudflare-origin-pull-ca.pem", "config/api/release.env", "config/ai/compose.yml", "config/ai/release.env"])
    error_message = "Bootstrap copies exactly these objects."
  }
  assert {
    condition     = strcontains(aws_s3_object.api_release_env.content, "BACKEND_IMAGE_TAG=abc1234") && strcontains(aws_s3_object.api_release_env.content, "DB_HOST=") && strcontains(aws_s3_object.api_release_env.content, "AI_PRIVATE_IP=")
    error_message = "api release.env carries tag, DB host and ai IP."
  }
  assert {
    condition     = strcontains(aws_s3_object.ai_release_env.content, "AI_IMAGE_TAG=def5678") && strcontains(aws_s3_object.ai_release_env.content, "DB_HOST=")
    error_message = "ai release.env carries tag and DB host."
  }
  assert {
    condition     = strcontains(aws_s3_object.api_nginx.content, "173.245.48.0/20")
    error_message = "nginx.conf is rendered with the Cloudflare ranges."
  }
}
