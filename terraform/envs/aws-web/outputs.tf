# Not secret: they go into the GitHub environment "production" of vendora-frontend.
output "aws_deploy_role_arn" {
  value = aws_iam_role.deploy.arn
}

output "web_bucket" {
  value = aws_s3_bucket.web.bucket
}

output "web_distribution_id" {
  value = aws_cloudfront_distribution.web.id
}
