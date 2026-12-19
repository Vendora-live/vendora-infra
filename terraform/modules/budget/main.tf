locals {
  tags = {
    Component = "budget"
  }

  # AWS allows at most 5 notifications per budget, so actual and forecasted
  # alerts live in two budgets (see the threshold validations).
  budgets = {
    actual = {
      name       = "vendora-monthly-actual"
      type       = "ACTUAL"
      thresholds = var.actual_thresholds_usd
    }
    forecast = {
      name       = "vendora-monthly-forecast"
      type       = "FORECASTED"
      thresholds = var.forecast_thresholds_usd
    }
  }
}

resource "aws_budgets_budget" "actual" {
  name         = local.budgets.actual.name
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = tostring(var.monthly_limit_usd)
  limit_unit   = "USD"

  # Budgets net credits out by default. The account runs on promotional credits,
  # so with the defaults actual cost would always read 0 and no alarm would fire.
  cost_types {
    include_credit = false
    include_refund = false
  }

  dynamic "notification" {
    for_each = local.budgets.actual.thresholds
    content {
      notification_type          = local.budgets.actual.type
      threshold                  = notification.value
      threshold_type             = "ABSOLUTE_VALUE"
      comparison_operator        = "GREATER_THAN"
      subscriber_email_addresses = var.alert_emails
    }
  }

  tags = local.tags
}

resource "aws_budgets_budget" "forecast" {
  name         = local.budgets.forecast.name
  budget_type  = "COST"
  time_unit    = "MONTHLY"
  limit_amount = tostring(var.monthly_limit_usd)
  limit_unit   = "USD"

  cost_types {
    include_credit = false
    include_refund = false
  }

  dynamic "notification" {
    for_each = local.budgets.forecast.thresholds
    content {
      notification_type          = local.budgets.forecast.type
      threshold                  = notification.value
      threshold_type             = "ABSOLUTE_VALUE"
      comparison_operator        = "GREATER_THAN"
      subscriber_email_addresses = var.alert_emails
    }
  }

  tags = local.tags
}
