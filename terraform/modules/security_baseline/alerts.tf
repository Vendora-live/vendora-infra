# Console sign-in events are only published in us-east-1, so the whole alarm
# chain (rule, topic, subscriptions) lives there.

# No customer KMS key: the AWS-managed key would block EventBridge from publishing,
# and a customer key adds cost. The topic carries no sensitive payload beyond the event itself.
#trivy:ignore:AVD-AWS-0095
resource "aws_sns_topic" "alerts" {
  provider = aws.us_east_1

  name = "vendora-security-alerts"

  tags = local.tags
}

resource "aws_sns_topic_subscription" "alerts" {
  provider = aws.us_east_1
  for_each = toset(var.alert_emails)

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_cloudwatch_event_rule" "root_login" {
  provider = aws.us_east_1

  name        = "vendora-root-login"
  description = "Console sign-in by the account root user"

  event_pattern = jsonencode({
    "detail-type" = ["AWS Console Sign In via CloudTrail"]
    detail = {
      userIdentity = { type = ["Root"] }
    }
  })

  tags = local.tags
}

resource "aws_cloudwatch_event_target" "root_login" {
  provider = aws.us_east_1

  rule = aws_cloudwatch_event_rule.root_login.name
  arn  = aws_sns_topic.alerts.arn
}

resource "aws_sns_topic_policy" "alerts" {
  provider = aws.us_east_1

  arn = aws_sns_topic.alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowRootLoginRulePublish"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.alerts.arn
        Condition = {
          ArnEquals = { "aws:SourceArn" = aws_cloudwatch_event_rule.root_login.arn }
        }
      },
    ]
  })
}
