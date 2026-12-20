# Persistent secrets Terraform generates. They live in aws-account, not in
# aws-prod: a DB restored from a snapshot keeps the passwords it was created
# with, so they must survive every destroy/apply cycle of aws-prod.
# Values the user types by hand (Stripe, mail, Google, OpenAI) are NOT managed
# here on purpose: they never enter Terraform state.

locals {
  tags = {
    Component = "secrets"
  }

  # Characters that are valid in RDS master passwords (no / @ " or space).
  db_special = "!#%*-_=+"
}

resource "random_password" "db_master" {
  length           = 32
  special          = true
  override_special = local.db_special
}

# App and AI passwords end up in connection settings: alphanumeric keeps them
# URL- and shell-safe (62^32 is plenty of entropy).
resource "random_password" "db_app" {
  length  = 32
  special = false
}

resource "random_password" "db_ai" {
  length  = 32
  special = false
}

resource "random_password" "redis" {
  length  = 40
  special = false
}

# vendora-backend decodes jwt.secret with io.jsonwebtoken Decoders.BASE64
# (standard alphabet) and feeds it to Keys.hmacShaKeyFor: 64 random bytes,
# standard base64, gives a 512-bit key (HS512-capable).
resource "random_bytes" "jwt" {
  length = 64
}

resource "tls_private_key" "origin" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_cert_request" "origin" {
  private_key_pem = tls_private_key.origin.private_key_pem
  dns_names       = [var.origin_hostname]

  subject {
    common_name = var.origin_hostname
  }
}

# Cloudflare-only trust: nginx serves this certificate, Cloudflare (SSL mode
# "strict") validates it. Browsers never see it.
resource "cloudflare_origin_ca_certificate" "origin" {
  csr                = tls_cert_request.origin.cert_request_pem
  hostnames          = [var.origin_hostname]
  request_type       = "origin-rsa"
  requested_validity = var.origin_cert_validity_days
}

locals {
  # Names are kept apart from the (sensitive) values so for_each keys stay known.
  parameter_names = {
    api_db_pass        = "/vendora/prod/api/DB_PASS"
    api_redis_password = "/vendora/prod/api/REDIS_PASSWORD"
    api_jwt_secret     = "/vendora/prod/api/JWT_SECRET"
    api_origin_cert    = "/vendora/prod/api/ORIGIN_CERT"
    api_origin_key     = "/vendora/prod/api/ORIGIN_KEY"
    ai_db_password     = "/vendora/prod/ai/DB_PASSWORD"
    admin_db_master    = "/vendora/prod/admin/DB_MASTER_PASSWORD"
  }

  parameter_values = {
    api_db_pass        = random_password.db_app.result
    api_redis_password = random_password.redis.result
    api_jwt_secret     = random_bytes.jwt.base64
    api_origin_cert    = cloudflare_origin_ca_certificate.origin.certificate
    api_origin_key     = tls_private_key.origin.private_key_pem
    ai_db_password     = random_password.db_ai.result
    admin_db_master    = random_password.db_master.result
  }
}

# AWS-managed key alias/aws/ssm: free, still encrypted at rest.
resource "aws_ssm_parameter" "this" {
  for_each = local.parameter_names

  name   = each.value
  type   = "SecureString"
  key_id = "alias/aws/ssm"
  value  = local.parameter_values[each.key]

  tags = local.tags
}
