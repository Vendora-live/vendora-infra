output "state_storage_account" {
  value = azurerm_storage_account.state.name
}

output "key_vault_name" {
  value = azurerm_key_vault.main.name
}

output "data_storage_account" {
  value = azurerm_storage_account.data.name
}
