output "instance_id" {
  value = aws_instance.this.id
}

output "private_ip" {
  value = aws_instance.this.private_ip
}

output "public_ip" {
  description = "The Elastic IP when attached, otherwise the instance public IP (empty in private subnets)."
  value       = var.attach_eip ? aws_eip.this[0].public_ip : aws_instance.this.public_ip
}

output "role_name" {
  value = aws_iam_role.this.name
}
