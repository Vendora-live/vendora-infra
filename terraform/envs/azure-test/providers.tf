# Sign-in comes from `az login`; resource providers are registered by azure-base.
provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"

  features {
    # Without this a destroyed workspace stays recoverable for 14 days and keeps its name.
    log_analytics_workspace {
      permanently_delete_on_destroy = true
    }
  }
}

# The provider reads CLOUDFLARE_API_TOKEN from the environment. Never put it in a file.
provider "cloudflare" {}
