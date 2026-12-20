variable "origin_hostname" {
  description = "Hostname the Cloudflare Origin CA certificate is issued for (the API origin)."
  type        = string
  default     = "api.vendora.live"
}

variable "origin_cert_validity_days" {
  description = "Origin CA certificate validity in days (5475 = 15 years, the maximum)."
  type        = number
  default     = 5475
}
