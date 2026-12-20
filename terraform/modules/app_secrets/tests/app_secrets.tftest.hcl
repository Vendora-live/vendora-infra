mock_provider "aws" {}
mock_provider "random" {}
mock_provider "tls" {}
mock_provider "cloudflare" {}

run "terraform_managed_parameters_exact" {
  command = apply

  assert {
    condition = toset([for p in aws_ssm_parameter.this : p.name]) == toset([
      "/vendora/prod/api/DB_PASS",
      "/vendora/prod/api/REDIS_PASSWORD",
      "/vendora/prod/api/JWT_SECRET",
      "/vendora/prod/api/ORIGIN_CERT",
      "/vendora/prod/api/ORIGIN_KEY",
      "/vendora/prod/ai/DB_PASSWORD",
      "/vendora/prod/admin/DB_MASTER_PASSWORD",
    ])
    error_message = "Exactly the Terraform-generated parameters must exist."
  }
  assert {
    condition     = length(aws_ssm_parameter.this) == 7 && length(output.parameter_names) == 7
    error_message = "Seven parameters expected."
  }
}

run "user_entered_parameters_not_managed" {
  command = apply

  assert {
    condition = length(setintersection(
      toset([for p in aws_ssm_parameter.this : p.name]),
      toset([
        "/vendora/prod/api/MAIL_API_KEY",
        "/vendora/prod/api/STRIPE_SECRET_KEY",
        "/vendora/prod/api/STRIPE_WEBHOOK_SECRET_KEY",
        "/vendora/prod/api/GOOGLE_CLIENT_ID",
        "/vendora/prod/api/GOOGLE_CLIENT_SECRET",
        "/vendora/prod/ai/OPENAI_API_KEY",
      ])
    )) == 0
    error_message = "User-entered secrets must never be managed (state) by Terraform."
  }
}

run "all_secure_string_with_aws_managed_key" {
  command = apply

  assert {
    condition     = alltrue([for p in aws_ssm_parameter.this : p.type == "SecureString" && p.key_id == "alias/aws/ssm"])
    error_message = "Every parameter must be a SecureString under the AWS-managed alias/aws/ssm key."
  }
  assert {
    condition     = alltrue([for p in aws_ssm_parameter.this : p.tags["Component"] == "secrets"])
    error_message = "Parameters must carry Component=secrets."
  }
}

run "db_master_isolated_under_admin" {
  command = apply

  assert {
    condition     = aws_ssm_parameter.this["admin_db_master"].name == "/vendora/prod/admin/DB_MASTER_PASSWORD"
    error_message = "db_master must live under /vendora/prod/admin/."
  }
  assert {
    condition = alltrue([
      for k, p in aws_ssm_parameter.this :
      k == "admin_db_master" ? true : !strcontains(p.name, "MASTER")
    ])
    error_message = "db_master must not be stored under any other parameter."
  }
  assert {
    condition = alltrue([
      for k, p in aws_ssm_parameter.this :
      (startswith(p.name, "/vendora/prod/api/") || startswith(p.name, "/vendora/prod/ai/")) ? k != "admin_db_master" : true
    ])
    error_message = "Nothing under api/ or ai/ may hold the master password."
  }
}

run "origin_certificate_hostname" {
  command = apply

  assert {
    condition     = cloudflare_origin_ca_certificate.origin.hostnames == tolist(["api.vendora.live"])
    error_message = "Origin certificate must be issued for api.vendora.live only."
  }
  assert {
    condition     = cloudflare_origin_ca_certificate.origin.request_type == "origin-rsa" && cloudflare_origin_ca_certificate.origin.requested_validity == 5475
    error_message = "Origin certificate must be origin-rsa with 5475 days validity."
  }
  assert {
    condition     = tls_cert_request.origin.subject[0].common_name == "api.vendora.live" && tls_private_key.origin.rsa_bits == 2048 && tls_private_key.origin.algorithm == "RSA"
    error_message = "CSR must be CN=api.vendora.live from an RSA 2048 key."
  }
}

run "password_shapes" {
  command = apply

  assert {
    condition     = random_password.redis.special == false && random_password.redis.length == 40
    error_message = "Redis password: 40 characters, no special characters."
  }
  assert {
    condition     = random_password.db_master.length == 32 && random_password.db_master.override_special == "!#%*-_=+"
    error_message = "db_master: 32 characters, specials limited to !#%*-_=+."
  }
  assert {
    condition     = random_password.db_app.length == 32 && random_password.db_ai.length == 32
    error_message = "db_app and db_ai must be 32 characters."
  }
}

run "jwt_secret_is_64_byte_standard_base64" {
  command = apply

  assert {
    condition     = random_bytes.jwt.length == 64
    error_message = "JWT secret must be 64 random bytes (512 bit, HS512-capable); backend decodes it with Decoders.BASE64."
  }
}
