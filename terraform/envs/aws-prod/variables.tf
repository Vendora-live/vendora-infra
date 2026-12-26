variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-central-1"
}

variable "backend_image_tag" {
  description = "Tag of ghcr.io/vendora-live/vendora-backend to run (a commit sha, never latest)."
  type        = string

  validation {
    condition     = var.backend_image_tag != "latest" && var.backend_image_tag != ""
    error_message = "backend_image_tag must be a pinned tag, not latest."
  }
}

variable "ai_image_tag" {
  description = "Tag of ghcr.io/vendora-live/vendora-ai to run (a commit sha, never latest)."
  type        = string

  validation {
    condition     = var.ai_image_tag != "latest" && var.ai_image_tag != ""
    error_message = "ai_image_tag must be a pinned tag, not latest."
  }
}

variable "app_autostart" {
  description = "Start vendora.service at first boot. Set false on the first apply: restore data before Flyway runs."
  type        = bool
  default     = true
}

variable "restore_from_snapshot" {
  description = "Create the RDS instance from the latest manual snapshot (true after a destroy, never on the very first apply)."
  type        = bool
  default     = false
}

variable "domain" {
  description = "Cloudflare zone."
  type        = string
  default     = "vendora.live"
}

variable "mail_instagram_url" {
  description = "Instagram page in the footer of every mail. Empty = not shown."
  type        = string
  default     = ""
}

variable "mail_contact_address" {
  description = "Contact address in the footer of every mail. Empty = not shown."
  type        = string
  default     = ""
}
