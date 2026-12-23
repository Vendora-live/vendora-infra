locals {
  tags       = { Component = "database" }
  identifier = "vendora-db"

  snapshot_identifier = var.restore_from_snapshot ? data.aws_db_snapshot.latest[0].id : null
}

# Latest PostgreSQL 18 minor that RDS offers.
data "aws_rds_engine_version" "postgres" {
  engine = "postgres"
  # Major version only: with `latest` the newest 18.x is picked.
  version = "18"
  latest  = true
}

# Only read when restoring; the final snapshot of the previous destroy.
data "aws_db_snapshot" "latest" {
  count = var.restore_from_snapshot ? 1 : 0

  db_instance_identifier = local.identifier
  snapshot_type          = "manual"
  most_recent            = true
}

resource "random_id" "snap" {
  byte_length = 4
}

resource "aws_db_subnet_group" "this" {
  name       = "${local.identifier}-subnets"
  subnet_ids = var.subnet_ids

  tags = local.tags
}

resource "aws_db_parameter_group" "this" {
  name   = "${local.identifier}-pg18"
  family = "postgres18"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
    # 1 is already the RDS default, so AWS reports pending-reboot; anything else is a permanent diff.
    apply_method = "pending-reboot"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  tags = local.tags
}

# Deliberate exceptions (cost / destroy days):
#trivy:ignore:AVD-AWS-0177
# Reason: deletion protection stays off so idle days can `terraform destroy`; the final snapshot is the safety net.
#trivy:ignore:AVD-AWS-0133
# Reason: Performance Insights is not needed on db.t4g.micro.
#trivy:ignore:AVD-AWS-0176
# Reason: IAM database authentication is unused; apps use password users (vendora_app / vendora_ai).
resource "aws_db_instance" "this" {
  identifier     = local.identifier
  engine         = "postgres"
  engine_version = data.aws_rds_engine_version.postgres.version
  instance_class = "db.t4g.micro"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = "vendora_db"
  username = "vendora_admin"
  password = var.master_password

  db_subnet_group_name   = aws_db_subnet_group.this.name
  parameter_group_name   = aws_db_parameter_group.this.name
  vpc_security_group_ids = var.security_group_ids
  publicly_accessible    = false
  multi_az               = false

  # The AWS free plan rejects more than 1 day (FreeTierRestrictionError); raise to 7 on a paid plan.
  backup_retention_period    = 1
  deletion_protection        = false
  skip_final_snapshot        = false
  final_snapshot_identifier  = "${local.identifier}-final-${random_id.snap.hex}"
  copy_tags_to_snapshot      = true
  auto_minor_version_upgrade = true

  snapshot_identifier = local.snapshot_identifier

  lifecycle {
    ignore_changes = [snapshot_identifier]
  }

  tags = local.tags
}
