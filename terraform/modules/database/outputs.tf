output "address" {
  description = "RDS hostname without port."
  value       = aws_db_instance.this.address
}

output "endpoint" {
  description = "RDS host:port."
  value       = aws_db_instance.this.endpoint
}

output "subnet_ids" {
  description = "Subnets of the DB subnet group."
  value       = aws_db_subnet_group.this.subnet_ids
}

output "security_group_ids" {
  description = "Security groups attached to the DB."
  value       = aws_db_instance.this.vpc_security_group_ids
}
