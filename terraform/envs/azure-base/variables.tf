variable "subscription_id" {
  description = "Azure subscription (az account show --query id). Goes into the git-ignored terraform.tfvars."
  type        = string
}

variable "alert_emails" {
  description = "Recipients of the budget alerts."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "At least one alert recipient is required."
  }
}

variable "location" {
  description = "Azure region (Frankfurt)."
  type        = string
  default     = "germanywestcentral"
}
