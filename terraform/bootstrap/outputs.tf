output "state_bucket_name" {
  description = "Name of the S3 bucket holding remote Terraform state."
  value       = aws_s3_bucket.state.bucket
}

output "region" {
  description = "Region the state bucket lives in."
  value       = var.region
}
