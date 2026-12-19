variable "alert_emails" {
  description = "Email addresses subscribed to every budget notification."
  type        = list(string)
  sensitive   = false

  validation {
    condition     = length(var.alert_emails) >= 1 && alltrue([for e in var.alert_emails : strcontains(e, "@")])
    error_message = "alert_emails must contain at least one address and every entry must contain '@'."
  }
}

variable "monthly_limit_usd" {
  description = "Monthly budget limit in USD."
  type        = number
  default     = 150
}

variable "actual_thresholds_usd" {
  description = "Absolute USD amounts of actual spend that trigger an alert. 1 USD proves the alert mail works on the first small charge."
  type        = list(number)
  default     = [1, 50, 100, 150]

  validation {
    condition     = length(var.actual_thresholds_usd) >= 1 && length(var.actual_thresholds_usd) <= 5
    error_message = "actual_thresholds_usd must have 1 to 5 entries (AWS allows at most 5 notifications per budget)."
  }
}

variable "forecast_thresholds_usd" {
  description = "Absolute USD amounts of forecasted spend that trigger an alert."
  type        = list(number)
  default     = [50, 100, 150]

  validation {
    condition     = length(var.forecast_thresholds_usd) >= 1 && length(var.forecast_thresholds_usd) <= 5
    error_message = "forecast_thresholds_usd must have 1 to 5 entries (AWS allows at most 5 notifications per budget)."
  }
}
