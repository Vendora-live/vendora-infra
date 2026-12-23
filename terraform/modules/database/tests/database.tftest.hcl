mock_provider "aws" {
  mock_data "aws_rds_engine_version" {
    defaults = {
      version = "18.1"
    }
  }
  mock_data "aws_db_snapshot" {
    defaults = {
      id = "vendora-db-final-abcd"
    }
  }
}

mock_provider "random" {}

variables {
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids = ["sg-0123456789abcdef0"]
  master_password    = "test-only-password"
}

run "hardening" {
  command = apply

  assert {
    condition     = aws_db_instance.this.publicly_accessible == false && aws_db_instance.this.storage_encrypted == true
    error_message = "RDS must be private and encrypted."
  }
  assert {
    condition     = aws_db_instance.this.skip_final_snapshot == false && startswith(aws_db_instance.this.final_snapshot_identifier, "vendora-db-final-")
    error_message = "A final snapshot is mandatory."
  }
  assert {
    condition     = aws_db_instance.this.multi_az == false && aws_db_instance.this.backup_retention_period == 1 && aws_db_instance.this.instance_class == "db.t4g.micro"
    error_message = "Single-AZ t4g.micro with 1 day of backups (AWS free plan maximum)."
  }
  assert {
    condition     = aws_db_instance.this.username == "vendora_admin" && aws_db_instance.this.identifier == "vendora-db"
    error_message = "Master user and identifier are fixed."
  }
  assert {
    condition     = aws_db_instance.this.db_name == "vendora_db"
    error_message = "The app database must exist before the restore connects to it."
  }
  assert {
    condition     = toset(aws_db_subnet_group.this.subnet_ids) == toset(var.subnet_ids)
    error_message = "DB lives in the private subnets."
  }
  assert {
    condition     = one([for p in aws_db_parameter_group.this.parameter : p.value if p.name == "rds.force_ssl"]) == "1"
    error_message = "TLS must be forced."
  }
  assert {
    condition     = aws_db_parameter_group.this.family == "postgres18"
    error_message = "postgres18 family."
  }
}

# The provider mock invents values for computed attributes, so assert on the local that feeds snapshot_identifier.
run "fresh_database_has_no_snapshot" {
  command = plan

  assert {
    condition     = length(data.aws_db_snapshot.latest) == 0 && local.snapshot_identifier == null
    error_message = "restore_from_snapshot=false must not restore."
  }
}

run "restore_uses_snapshot" {
  command = plan

  variables {
    restore_from_snapshot = true
  }

  assert {
    condition     = local.snapshot_identifier == "vendora-db-final-abcd"
    error_message = "restore_from_snapshot=true must use the latest manual snapshot."
  }
}
