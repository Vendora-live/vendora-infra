variable "subscription_id" {
  description = "Azure subscription (az account show --query id). Goes into the git-ignored terraform.tfvars."
  type        = string
}

variable "key_vault_name" {
  description = "Output key_vault_name of azure-base."
  type        = string
}

variable "data_storage_account" {
  description = "Output data_storage_account of azure-base."
  type        = string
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

variable "deploy_apps" {
  description = "Create backend, ai and the API address. False on the first apply: the data must be loaded before Flyway sees the database."
  type        = bool
  default     = true
}

variable "location" {
  description = "Azure region (Sweden). The Free Trial refuses PostgreSQL in Frankfurt."
  type        = string
  default     = "swedencentral"
}

variable "apps_location" {
  description = "Azure region of Container Apps (Frankfurt). Sweden had no capacity on 2026-12-23."
  type        = string
  default     = "germanywestcentral"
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
