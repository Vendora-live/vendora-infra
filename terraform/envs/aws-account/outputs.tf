output "budget_names" {
  value = module.budget.budget_names
}

output "cloudtrail_bucket_name" {
  value = module.security_baseline.cloudtrail_bucket_name
}

output "alerts_topic_arn" {
  value = module.security_baseline.alerts_topic_arn
}
