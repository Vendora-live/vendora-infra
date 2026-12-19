mock_provider "aws" {}

variables {
  alert_emails = ["ops@example.com"]
}

# Budgets net credits out by default, which would hide all spend on a credit-funded account.
run "budgets_ignore_credits" {
  command = apply

  assert {
    condition     = aws_budgets_budget.actual.cost_types[0].include_credit == false && aws_budgets_budget.forecast.cost_types[0].include_credit == false
    error_message = "include_credit must be false on both budgets, otherwise credits hide actual cost and alarms never fire"
  }
  assert {
    condition     = aws_budgets_budget.actual.cost_types[0].include_refund == false && aws_budgets_budget.forecast.cost_types[0].include_refund == false
    error_message = "include_refund must be false on both budgets"
  }
  assert {
    condition = alltrue([
      for b in [aws_budgets_budget.actual, aws_budgets_budget.forecast] :
      b.budget_type == "COST" && b.time_unit == "MONTHLY" && b.limit_amount == "150" && b.limit_unit == "USD"
    ])
    error_message = "both budgets must be COST / MONTHLY / 150 USD"
  }
  assert {
    condition     = aws_budgets_budget.actual.name == "vendora-monthly-actual" && aws_budgets_budget.forecast.name == "vendora-monthly-forecast"
    error_message = "budget names must be vendora-monthly-actual and vendora-monthly-forecast"
  }
  assert {
    condition     = output.budget_names == ["vendora-monthly-actual", "vendora-monthly-forecast"]
    error_message = "budget_names output must list both budgets"
  }
  assert {
    condition     = aws_budgets_budget.actual.tags["Component"] == "budget" && aws_budgets_budget.forecast.tags["Component"] == "budget"
    error_message = "Component tag must be budget on both budgets"
  }
}

# AWS allows at most 5 notifications per budget.
# The 1 USD threshold proves the alert mail works on the first small charge.
run "actual_thresholds" {
  command = apply

  assert {
    condition     = length(aws_budgets_budget.actual.notification) == 4
    error_message = "actual budget must have 4 notifications"
  }
  assert {
    condition     = toset([for n in aws_budgets_budget.actual.notification : n.threshold]) == toset([1, 50, 100, 150])
    error_message = "ACTUAL thresholds must be [1, 50, 100, 150]"
  }
  assert {
    condition     = alltrue([for n in aws_budgets_budget.actual.notification : n.notification_type == "ACTUAL"])
    error_message = "actual budget must only hold ACTUAL notifications"
  }
}

run "forecast_thresholds" {
  command = apply

  assert {
    condition     = length(aws_budgets_budget.forecast.notification) == 3
    error_message = "forecast budget must have 3 notifications"
  }
  assert {
    condition     = toset([for n in aws_budgets_budget.forecast.notification : n.threshold]) == toset([50, 100, 150])
    error_message = "FORECASTED thresholds must be [50, 100, 150]"
  }
  assert {
    condition     = alltrue([for n in aws_budgets_budget.forecast.notification : n.notification_type == "FORECASTED"])
    error_message = "forecast budget must only hold FORECASTED notifications"
  }
}

run "notifications_use_absolute_value_and_alert_emails" {
  command = apply

  assert {
    condition = alltrue([
      for n in concat(tolist(aws_budgets_budget.actual.notification), tolist(aws_budgets_budget.forecast.notification)) :
      n.threshold_type == "ABSOLUTE_VALUE" && n.comparison_operator == "GREATER_THAN"
      && toset(n.subscriber_email_addresses) == toset(["ops@example.com"])
    ])
    error_message = "all notifications must be ABSOLUTE_VALUE / GREATER_THAN and subscribe alert_emails"
  }
}

run "six_actual_thresholds_rejected" {
  command = plan

  variables {
    actual_thresholds_usd = [1, 10, 50, 100, 120, 150]
  }

  expect_failures = [var.actual_thresholds_usd]
}

run "six_forecast_thresholds_rejected" {
  command = plan

  variables {
    forecast_thresholds_usd = [10, 50, 100, 120, 140, 150]
  }

  expect_failures = [var.forecast_thresholds_usd]
}

run "empty_thresholds_rejected" {
  command = plan

  variables {
    actual_thresholds_usd = []
  }

  expect_failures = [var.actual_thresholds_usd]
}

run "empty_emails_rejected" {
  command = plan

  variables {
    alert_emails = []
  }

  expect_failures = [var.alert_emails]
}

run "email_without_at_rejected" {
  command = plan

  variables {
    alert_emails = ["not-an-email"]
  }

  expect_failures = [var.alert_emails]
}
