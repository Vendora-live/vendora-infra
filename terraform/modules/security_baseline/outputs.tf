output "cloudtrail_bucket_name" {
  description = "Name of the S3 bucket that holds the CloudTrail logs."
  value       = aws_s3_bucket.trail.bucket
}

output "alerts_topic_arn" {
  description = "ARN of the security alerts SNS topic (us-east-1)."
  value       = aws_sns_topic.alerts.arn
}
