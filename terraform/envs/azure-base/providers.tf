# Sign-in comes from `az login`; no client secret anywhere.
provider "azurerm" {
  subscription_id = var.subscription_id

  # New subscription: only these providers are switched on (azure-test relies on them too).
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.App",
    "Microsoft.Consumption",
    "Microsoft.DBforPostgreSQL",
    "Microsoft.KeyVault",
    "Microsoft.ManagedIdentity",
    "Microsoft.Network",
    "Microsoft.OperationalInsights",
    "Microsoft.Storage",
    "Microsoft.Web",
  ]

  storage_use_azuread = true

  features {}
}
