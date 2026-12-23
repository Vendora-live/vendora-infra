output "api_url" {
  value = "https://${local.api_host}"
}

output "web_url" {
  value = "https://${local.web_host}"
}

# Not secret: they go into the GitHub environment "staging" of vendora-frontend.
output "web_deploy_client_id" {
  value = azurerm_user_assigned_identity.web_deploy.client_id
}
