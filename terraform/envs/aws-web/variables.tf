variable "region" {
  description = "AWS region of the bucket. CloudFront itself is global."
  type        = string
  default     = "eu-central-1"
}

variable "domain" {
  description = "Cloudflare zone."
  type        = string
  default     = "vendora.live"
}
