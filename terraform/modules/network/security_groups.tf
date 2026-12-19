locals {
  public_v4_rules = {
    for cidr in toset(var.public_ingress_ipv4_cidrs) : cidr => cidr
  }
}

resource "aws_security_group" "api" {
  name        = "${var.name_prefix}-api"
  description = "Vendora API host"
  vpc_id      = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-api" })
}

resource "aws_security_group" "ai" {
  name        = "${var.name_prefix}-ai"
  description = "Vendora AI agent"
  vpc_id      = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-ai" })
}

resource "aws_security_group" "db" {
  name        = "${var.name_prefix}-db"
  description = "Vendora RDS PostgreSQL"
  vpc_id      = aws_vpc.this.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-db" })
}

# ---- api: ingress (the only CIDR-based door: Cloudflare ranges) ----

resource "aws_vpc_security_group_ingress_rule" "api_public_v4" {
  for_each = local.public_v4_rules

  security_group_id = aws_security_group.api.id
  description       = "Cloudflare 443/tcp"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.value

  tags = merge(local.tags, { Name = "${var.name_prefix}-api-in-443-${each.key}" })
}

# ---- api: egress ----

# External API IPs (GHCR, Stripe, LLM, SSM) are not fixed; egress is limited to 443 only.
#trivy:ignore:AVD-AWS-0104
resource "aws_vpc_security_group_egress_rule" "api_https" {
  security_group_id = aws_security_group.api.id
  description       = "HTTPS out (GHCR, Stripe, Resend, Google, SSM)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"

  tags = merge(local.tags, { Name = "${var.name_prefix}-api-out-https" })
}

resource "aws_vpc_security_group_egress_rule" "api_to_db" {
  security_group_id            = aws_security_group.api.id
  description                  = "PostgreSQL to db"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.db.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-api-out-db" })
}

resource "aws_vpc_security_group_egress_rule" "api_to_ai" {
  security_group_id            = aws_security_group.api.id
  description                  = "AI agent API"
  ip_protocol                  = "tcp"
  from_port                    = 8000
  to_port                      = 8000
  referenced_security_group_id = aws_security_group.ai.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-api-out-ai" })
}

# ---- ai ----

resource "aws_vpc_security_group_ingress_rule" "ai_from_api" {
  security_group_id            = aws_security_group.ai.id
  description                  = "AI agent API from api"
  ip_protocol                  = "tcp"
  from_port                    = 8000
  to_port                      = 8000
  referenced_security_group_id = aws_security_group.api.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-ai-in-api" })
}

# External API IPs (GHCR, Stripe, LLM, SSM) are not fixed; egress is limited to 443 only.
#trivy:ignore:AVD-AWS-0104
resource "aws_vpc_security_group_egress_rule" "ai_https" {
  security_group_id = aws_security_group.ai.id
  description       = "HTTPS out (LLM API, SSM)"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"

  tags = merge(local.tags, { Name = "${var.name_prefix}-ai-out-https" })
}

resource "aws_vpc_security_group_egress_rule" "ai_to_db" {
  security_group_id            = aws_security_group.ai.id
  description                  = "PostgreSQL to db"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.db.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-ai-out-db" })
}

# ---- db: ingress from app SGs only, no egress ----

resource "aws_vpc_security_group_ingress_rule" "db_from_api" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from api"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.api.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-db-in-api" })
}

resource "aws_vpc_security_group_ingress_rule" "db_from_ai" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from ai"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.ai.id

  tags = merge(local.tags, { Name = "${var.name_prefix}-db-in-ai" })
}
