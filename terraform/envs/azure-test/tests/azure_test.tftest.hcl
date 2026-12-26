# Run with no cloud credentials in the environment; every provider is mocked.
mock_provider "azurerm" {
  mock_data "azurerm_key_vault" {
    defaults = {
      id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-base/providers/Microsoft.KeyVault/vaults/kv-vendora"
      vault_uri = "https://kv-vendora.vault.azure.net/"
    }
  }
  mock_data "azurerm_key_vault_secret" {
    defaults = { value = "mock-password" }
  }
  mock_data "azurerm_storage_account" {
    defaults = { primary_access_key = "bW9jaw==" }
  }
  mock_resource "azurerm_resource_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test" }
  }
  mock_resource "azurerm_virtual_network" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.Network/virtualNetworks/vnet" }
  }
  mock_resource "azurerm_subnet" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet" }
  }
  mock_resource "azurerm_network_security_group" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.Network/networkSecurityGroups/nsg" }
  }
  mock_resource "azurerm_private_dns_zone" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.Network/privateDnsZones/x.private.postgres.database.azure.com" }
  }
  mock_resource "azurerm_log_analytics_workspace" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.OperationalInsights/workspaces/log" }
  }
  mock_resource "azurerm_postgresql_flexible_server" {
    defaults = {
      id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.DBforPostgreSQL/flexibleServers/psql"
      fqdn = "psql.example.postgres.database.azure.com"
    }
  }
  mock_resource "azurerm_container_app_environment" {
    defaults = { id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.App/managedEnvironments/cae" }
  }
  mock_resource "azurerm_container_app" {
    defaults = {
      id                            = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.App/containerApps/app"
      custom_domain_verification_id = "VERIFYID"
    }
  }
  mock_resource "azurerm_static_web_app" {
    defaults = {
      id                = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.Web/staticSites/stapp"
      default_host_name = "stapp.example.azurestaticapps.net"
    }
  }
  mock_resource "azurerm_role_definition" {
    defaults = { role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/roleDefinitions/33333333-3333-3333-3333-333333333333" }
  }
  mock_resource "azurerm_user_assigned_identity" {
    defaults = {
      id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-vendora-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/id"
      principal_id = "44444444-4444-4444-4444-444444444444"
    }
  }
}
mock_provider "cloudflare" {
  mock_data "cloudflare_zone" {
    defaults = { zone_id = "0123456789abcdef0123456789abcdef" }
  }
}
mock_provider "time" {}

variables {
  subscription_id      = "00000000-0000-0000-0000-000000000000"
  key_vault_name       = "kv-vendora"
  data_storage_account = "stvendoradata"
  backend_image_tag    = "sha-backend"
  ai_image_tag         = "sha-ai"
  deploy_apps          = true
}

run "latest_tag_rejected" {
  command = plan
  variables {
    backend_image_tag = "latest"
    ai_image_tag      = "latest"
  }
  expect_failures = [var.backend_image_tag, var.ai_image_tag]
}

run "database_is_private" {
  assert {
    condition     = azurerm_postgresql_flexible_server.main.public_network_access_enabled == false && azurerm_postgresql_flexible_server.main.delegated_subnet_id == azurerm_subnet.db.id
    error_message = "The database must only exist inside the VNet"
  }
  assert {
    condition     = one([for r in azurerm_network_security_group.db.security_rule : r if r.access == "Allow"]).destination_port_range == "5432"
    error_message = "Only port 5432 may be opened on the database subnet"
  }
  assert {
    condition     = one([for r in azurerm_network_security_group.db.security_rule : r if r.access == "Allow"]).source_address_prefix == one(azurerm_subnet.apps.address_prefixes)
    error_message = "Only the apps subnet may reach the database"
  }
  assert {
    condition     = anytrue([for r in azurerm_network_security_group.db.security_rule : r.access == "Deny" && r.source_address_prefix == "VirtualNetwork" && r.direction == "Inbound"])
    error_message = "Azure allows the whole VNet by default; that must be denied"
  }
}

run "database_free_tier_shape" {
  assert {
    condition     = azurerm_postgresql_flexible_server.main.sku_name == "B_Standard_B1ms" && azurerm_postgresql_flexible_server.main.storage_mb == 32768 && azurerm_postgresql_flexible_server.main.version == "18"
    error_message = "PostgreSQL 18 on B1ms with 32 GB (free for 12 months)"
  }
  assert {
    condition     = azurerm_postgresql_flexible_server.main.auto_grow_enabled == false && length(azurerm_postgresql_flexible_server.main.high_availability) == 0
    error_message = "No auto-grow and no standby: both cost money"
  }
}

run "log_cap" {
  assert {
    condition     = azurerm_log_analytics_workspace.main.daily_quota_gb == 0.5
    error_message = "Logs are capped at 0.5 GB a day"
  }
}

run "redis_is_internal" {
  assert {
    condition     = azurerm_container_app.redis.ingress[0].external_enabled == false && azurerm_container_app.redis.ingress[0].transport == "tcp"
    error_message = "Redis: TCP inside the environment only"
  }
  assert {
    condition     = strcontains(join(" ", azurerm_container_app.redis.template[0].container[0].command), "--requirepass")
    error_message = "Redis must require a password"
  }
}

run "secrets_per_identity" {
  assert {
    condition     = toset(local.identity_secrets["ai"]) == toset(["ai-db-password", "ai-openai-api-key"])
    error_message = "The AI service reads its own two secrets and nothing else"
  }
  assert {
    condition     = [for k, v in local.identity_secrets : k if contains(v, "db-admin-password")] == ["db-load"]
    error_message = "Only the load job may read the database admin password"
  }
  assert {
    condition = alltrue([
      for a in azurerm_role_assignment.secret_reader :
      a.role_definition_name == "Key Vault Secrets User" && can(regex("/vaults/kv-vendora/secrets/[a-z-]+$", a.scope))
    ])
    error_message = "Roles are scoped to single secrets, never to the whole vault"
  }
  assert {
    condition     = length(azurerm_role_assignment.secret_reader) == sum([for v in local.identity_secrets : length(v)])
    error_message = "One role assignment per identity and secret"
  }
}

run "backend_offers_iyzico" {
  assert {
    condition = {
      for e in azurerm_container_app.backend[0].template[0].container[0].env : e.name => e.secret_name
      if startswith(e.name, "IYZICO_")
      } == {
      IYZICO_API_KEY    = "api-iyzico-api-key"
      IYZICO_SECRET_KEY = "api-iyzico-secret-key"
    }
    error_message = "iyzico keys come from Key Vault; IYZICO_BASE_URL stays unset so staging only knows the sandbox"
  }
  assert {
    condition     = length(setsubtract(["api-iyzico-api-key", "api-iyzico-secret-key"], local.identity_secrets["api"])) == 0
    error_message = "The backend identity must be able to read the iyzico keys"
  }
}

run "backend_sends_push" {
  assert {
    condition = one([
      for e in azurerm_container_app.backend[0].template[0].container[0].env : e.secret_name if e.name == "FIREBASE_CREDENTIALS"
    ]) == "api-firebase-credentials" && contains(local.identity_secrets["api"], "api-firebase-credentials")
    error_message = "The Firebase service account comes from Key Vault"
  }
}

run "mail_footer_is_optional" {
  assert {
    condition = length([
      for e in azurerm_container_app.backend[0].template[0].container[0].env : e.name if contains(["MAIL_INSTAGRAM_URL", "MAIL_CONTACT_ADDRESS"], e.name)
    ]) == 0
    error_message = "Without a value the footer lines are not set at all"
  }
}

run "mail_footer_is_passed_on" {
  variables {
    mail_instagram_url   = "https://www.instagram.com/example"
    mail_contact_address = "help@example.com"
  }

  assert {
    condition = {
      for e in azurerm_container_app.backend[0].template[0].container[0].env : e.name => e.value
      if contains(["MAIL_INSTAGRAM_URL", "MAIL_CONTACT_ADDRESS"], e.name)
      } == {
      MAIL_INSTAGRAM_URL   = "https://www.instagram.com/example"
      MAIL_CONTACT_ADDRESS = "help@example.com"
    }
    error_message = "The mail footer values must reach the backend"
  }
}

run "load_job_is_careful" {
  assert {
    condition     = azurerm_container_app_job.db_load.replica_retry_limit == 0 && length(azurerm_container_app_job.db_load.manual_trigger_config) == 1
    error_message = "The load job runs by hand and never retries"
  }
  assert {
    condition     = azurerm_container_app_environment_storage.seed.access_mode == "ReadOnly"
    error_message = "The job may only read the dump"
  }
}

run "backend_single_replica" {
  assert {
    condition     = azurerm_container_app.backend[0].template[0].min_replicas == 1 && azurerm_container_app.backend[0].template[0].max_replicas == 1
    error_message = "SSE connections live in memory and scheduled jobs have no lock: exactly one replica"
  }
  assert {
    condition     = azurerm_container_app.backend[0].ingress[0].target_port == 8081 && azurerm_container_app.backend[0].ingress[0].allow_insecure_connections == false
    error_message = "Traffic must enter through the nginx sidecar, HTTPS only"
  }
}

run "ai_scales_to_zero_and_is_internal" {
  assert {
    condition     = azurerm_container_app.ai[0].template[0].min_replicas == 0 && azurerm_container_app.ai[0].ingress[0].external_enabled == false
    error_message = "AI: internal and scaled to zero when idle"
  }
}

run "staging_urls" {
  assert {
    condition = alltrue([
      for e in azurerm_container_app.backend[0].template[0].container[0].env :
      !strcontains(coalesce(e.value, "-"), "//api.vendora.live") && !strcontains(coalesce(e.value, "-"), "//vendora.live")
    ])
    error_message = "Staging must never point at production"
  }
  assert {
    condition = {
      for e in azurerm_container_app.backend[0].template[0].container[0].env : e.name => e.value
      if contains(["COOKIE_DOMAIN", "APP_BACKEND_URL", "APP_FRONTEND_URL", "APP_CORS_ALLOWED_ORIGINS", "DB_URL"], e.name)
      } == {
      COOKIE_DOMAIN            = "test.vendora.live"
      APP_BACKEND_URL          = "https://api.test.vendora.live"
      APP_FRONTEND_URL         = "https://test.vendora.live"
      APP_CORS_ALLOWED_ORIGINS = "https://test.vendora.live"
      DB_URL                   = "jdbc:postgresql://psql.example.postgres.database.azure.com:5432/vendora_db?sslmode=require"
    }
    error_message = "Backend addresses must be the staging ones"
  }
}

run "dns_not_proxied" {
  assert {
    condition     = alltrue([for r in [cloudflare_dns_record.api[0], cloudflare_dns_record.api_verify[0], cloudflare_dns_record.web] : r.proxied == false])
    error_message = "Azure's managed certificates are not issued behind the Cloudflare proxy"
  }
  assert {
    condition     = cloudflare_dns_record.api[0].name == "api.test.vendora.live" && cloudflare_dns_record.web.name == "test.vendora.live" && cloudflare_dns_record.api_verify[0].name == "asuid.api.test.vendora.live"
    error_message = "Staging record names"
  }
}

run "github_identity_scoped" {
  assert {
    condition     = azurerm_federated_identity_credential.web_deploy.subject == "repo:Vendora-live/vendora-frontend:environment:staging"
    error_message = "Only the frontend repo's staging environment may sign in"
  }
  assert {
    condition     = azurerm_role_assignment.web_deploy.scope == azurerm_static_web_app.web.id
    error_message = "The deploy identity may only touch the static web app"
  }
  assert {
    condition     = toset(azurerm_role_definition.web_deploy.permissions[0].actions) == toset(["Microsoft.Web/staticSites/read", "Microsoft.Web/staticSites/listSecrets/action"])
    error_message = "Read the app and its deployment token, nothing else"
  }
}

run "all_tagged" {
  assert {
    condition = alltrue([
      for t in [
        azurerm_resource_group.main.tags,
        azurerm_virtual_network.main.tags,
        azurerm_virtual_network.apps.tags,
        azurerm_network_security_group.db.tags,
        azurerm_postgresql_flexible_server.main.tags,
        azurerm_log_analytics_workspace.main.tags,
        azurerm_container_app_environment.main.tags,
        azurerm_container_app.backend[0].tags,
        azurerm_container_app.ai[0].tags,
        azurerm_container_app.redis.tags,
        azurerm_container_app_job.db_load.tags,
        azurerm_static_web_app.web.tags,
        azurerm_user_assigned_identity.app["api"].tags,
      ] : length(setsubtract(["Project", "Env", "Component", "ManagedBy", "Repo"], keys(t))) == 0
    ])
    error_message = "Every taggable resource carries the five project tags"
  }
}

run "apps_off_until_data_loaded" {
  variables {
    deploy_apps = false
  }
  assert {
    condition = (
      length(azurerm_container_app.backend) + length(azurerm_container_app.ai) +
      length(azurerm_container_app_custom_domain.api) + length(azurerm_container_app_environment_managed_certificate.api) +
      length(cloudflare_dns_record.api) + length(cloudflare_dns_record.api_verify)
    ) == 0
    error_message = "Without data there must be no backend: Flyway would fill the empty database"
  }
  assert {
    condition     = azurerm_container_app_job.db_load.name == "db-load"
    error_message = "The load job must exist before the apps do"
  }
}

# git on Windows checks these files out with CRLF; sh and nginx in the container need LF.
run "container_files_have_unix_line_ends" {
  assert {
    condition = alltrue([
      for e in concat(
        tolist(azurerm_container_app.backend[0].template[0].container[1].env),
        tolist(azurerm_container_app_job.db_load.template[0].container[0].env),
      ) : !endswith(e.name, "_B64") || !strcontains(base64decode(coalesce(e.value, "")), "\r")
    ])
    error_message = "Files passed to containers must not contain carriage returns"
  }
}

# The Free Trial refuses PostgreSQL in Frankfurt and Static Web Apps in West Europe (2026-12-23).
run "regions_open_to_the_free_trial" {
  assert {
    condition = alltrue([
      azurerm_resource_group.main.location == "swedencentral",
      azurerm_postgresql_flexible_server.main.location == "swedencentral",
      azurerm_static_web_app.web.location == "eastus2",
    ])
    error_message = "Use regions that accept this subscription"
  }
  assert {
    condition = alltrue([
      azurerm_container_app_environment.main.location == "germanywestcentral",
      azurerm_container_app_job.db_load.location == "germanywestcentral",
      azurerm_virtual_network.apps.location == "germanywestcentral",
    ])
    error_message = "Apps run in Frankfurt: Sweden had no Container Apps capacity"
  }
}

# Apps and database live in two regions: private peering, never the internet.
run "apps_reach_the_database_privately" {
  assert {
    condition     = azurerm_subnet.apps.virtual_network_name == azurerm_virtual_network.apps.name && azurerm_subnet.db.virtual_network_name == azurerm_virtual_network.main.name
    error_message = "Each subnet belongs to the network of its region"
  }
  assert {
    condition = (
      azurerm_virtual_network_peering.apps_to_db.virtual_network_name == azurerm_virtual_network.apps.name &&
      azurerm_virtual_network_peering.db_to_apps.virtual_network_name == azurerm_virtual_network.main.name
    )
    error_message = "Peering must exist in both directions"
  }
  assert {
    condition     = one(azurerm_virtual_network.apps.address_space) == "10.21.0.0/16" && one(azurerm_virtual_network.main.address_space) == "10.20.0.0/16"
    error_message = "Peered networks must not overlap"
  }
  assert {
    condition     = azurerm_private_dns_zone_virtual_network_link.apps.name == "vnet-vendora-test-apps"
    error_message = "The apps network must resolve the private database name"
  }
}

# Azure looks the name up at once; without a pause the first apply fails.
run "domains_wait_for_dns" {
  assert {
    condition     = time_sleep.web_dns.create_duration == "90s" && time_sleep.api_dns[0].create_duration == "90s"
    error_message = "Wait for DNS before binding a custom domain"
  }
}
