variable "subnet_ids" {
  description = "Private subnet ids for the DB subnet group."
  type        = list(string)
}

variable "security_group_ids" {
  description = "Security groups attached to the DB (the db SG)."
  type        = list(string)
}

variable "master_password" {
  description = "Password of the vendora_admin master user (read from Parameter Store by the caller)."
  type        = string
  sensitive   = true
}

variable "restore_from_snapshot" {
  description = "Create the DB from the latest manual snapshot of vendora-db (set true after a destroy)."
  type        = bool
  default     = false
}
