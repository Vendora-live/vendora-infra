# tflint config for terraform/envs/azure-*. azurerm has no default_tags, so
# every resource must carry all five project tags itself.
plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# Staging is disposable by design; only the state account sets prevent_destroy.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}

rule "azurerm_resource_missing_tags" {
  enabled = true
  tags    = ["Project", "Env", "Component", "ManagedBy", "Repo"]
}
