variable "alert_emails" {
  description = "Email addresses subscribed to the security alerts topic (each must confirm the SNS subscription mail)."
  type        = list(string)
  sensitive   = false

  validation {
    condition     = length(var.alert_emails) >= 1 && alltrue([for e in var.alert_emails : strcontains(e, "@")])
    error_message = "alert_emails must contain at least one address and every entry must contain '@'."
  }
}

variable "trail_log_retention_days" {
  description = "Days after which CloudTrail log objects are deleted from the trail bucket."
  type        = number
  default     = 365
}
