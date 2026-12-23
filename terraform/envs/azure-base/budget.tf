# The spending limit already stops everything when the credit runs out; this is
# the early warning. Percentages of 150 USD: about 50, 100 and 150.
resource "azurerm_consumption_budget_subscription" "main" {
  name            = "vendora-test"
  subscription_id = "/subscriptions/${var.subscription_id}"
  amount          = 150
  time_grain      = "Monthly"

  time_period {
    start_date = "2026-12-01T00:00:00Z"
    end_date   = "2027-02-01T00:00:00Z"
  }

  dynamic "notification" {
    for_each = [
      { type = "Actual", threshold = 33 },
      { type = "Actual", threshold = 67 },
      { type = "Actual", threshold = 100 },
      { type = "Forecasted", threshold = 100 },
    ]

    content {
      threshold_type = notification.value.type
      threshold      = notification.value.threshold
      operator       = "GreaterThanOrEqualTo"
      contact_emails = var.alert_emails
    }
  }
}
