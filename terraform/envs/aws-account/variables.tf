variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-central-1"
}

variable "alert_emails" {
  description = "Email addresses subscribed to every budget notification and to the security alerts topic."
  type        = list(string)
}
