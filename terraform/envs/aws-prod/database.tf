# Persistent values owned by aws-account are read by name (no remote state).
data "aws_caller_identity" "current" {}

data "aws_s3_bucket" "ops" {
  bucket = "vendora-ops-${data.aws_caller_identity.current.account_id}"
}

# Generated once in aws-account, so a snapshot restore keeps working with the old password.
data "aws_ssm_parameter" "db_master_password" {
  name            = "/vendora/prod/admin/DB_MASTER_PASSWORD"
  with_decryption = true
}

module "database" {
  source = "../../modules/database"

  subnet_ids            = module.network.private_subnet_ids
  security_group_ids    = [module.network.sg_db_id]
  master_password       = data.aws_ssm_parameter.db_master_password.value
  restore_from_snapshot = var.restore_from_snapshot
}
