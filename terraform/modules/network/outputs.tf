output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_ids" {
  value = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  value = aws_subnet.private[*].id
}

output "sg_api_id" {
  value = aws_security_group.api.id
}

output "sg_ai_id" {
  value = aws_security_group.ai.id
}

output "sg_db_id" {
  value = aws_security_group.db.id
}
