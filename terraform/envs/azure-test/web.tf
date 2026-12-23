resource "azurerm_static_web_app" "web" {
  name                         = "stapp-vendora-test"
  resource_group_name          = azurerm_resource_group.main.name
  location                     = "eastus2" # West Europe refuses the Free Trial; files are served from the edge anyway
  sku_tier                     = "Free"
  sku_size                     = "Free"
  preview_environments_enabled = false
  tags                         = merge(local.tags, { Component = "web" })

  lifecycle {
    ignore_changes = [repository_url, repository_branch] # set by the deploy action
  }
}

resource "azurerm_static_web_app_custom_domain" "web" {
  static_web_app_id = azurerm_static_web_app.web.id
  domain_name       = local.web_host
  validation_type   = "cname-delegation"

  depends_on = [time_sleep.web_dns]
}

# Azure looks the name up at once and refuses it if DNS is not there yet.
resource "time_sleep" "web_dns" {
  create_duration = "90s"
  triggers        = { target = cloudflare_dns_record.web.content }
}

# GitHub Actions signs in with a short-lived token (OIDC); no key is stored.
resource "azurerm_user_assigned_identity" "web_deploy" {
  name                = "id-vendora-test-web-deploy"
  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location
  tags                = merge(local.tags, { Component = "web" })
}

resource "azurerm_federated_identity_credential" "web_deploy" {
  name                      = "github-vendora-frontend-staging"
  user_assigned_identity_id = azurerm_user_assigned_identity.web_deploy.id
  issuer                    = "https://token.actions.githubusercontent.com"
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "repo:Vendora-live/vendora-frontend:environment:staging"
}

resource "azurerm_role_definition" "web_deploy" {
  name              = "Vendora test web deploy"
  scope             = azurerm_resource_group.main.id
  assignable_scopes = [azurerm_resource_group.main.id]
  description       = "Read the staging static web app and its deployment token."

  permissions {
    actions = [
      "Microsoft.Web/staticSites/read",
      "Microsoft.Web/staticSites/listSecrets/action",
    ]
  }
}

resource "azurerm_role_assignment" "web_deploy" {
  scope              = azurerm_static_web_app.web.id
  role_definition_id = azurerm_role_definition.web_deploy.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.web_deploy.principal_id
  principal_type     = "ServicePrincipal"
}
