# Sign-in comes from `az login`; resource providers are registered by azure-base.
provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"

  features {}
}

# The provider reads CLOUDFLARE_API_TOKEN from the environment. Never put it in a file.
provider "cloudflare" {}
