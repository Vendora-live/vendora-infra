# Started by hand, once per fresh database:
#   az containerapp job start -n db-load -g rg-vendora-test
# replace(): git on Windows checks files out with CRLF, sh needs LF.
# base64: Container Apps would rewrite "$$" and "$(...)" in plain values.
resource "azurerm_container_app_job" "db_load" {
  name                         = "db-load"
  resource_group_name          = azurerm_resource_group.main.name
  location                     = azurerm_resource_group.main.location
  container_app_environment_id = azurerm_container_app_environment.main.id
  workload_profile_name        = "Consumption"
  replica_timeout_in_seconds   = 1800
  replica_retry_limit          = 0

  manual_trigger_config {
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app["db-load"].id]
  }

  dynamic "secret" {
    for_each = toset(local.identity_secrets["db-load"])

    content {
      name                = secret.value
      identity            = azurerm_user_assigned_identity.app["db-load"].id
      key_vault_secret_id = local.secret_uri[secret.value]
    }
  }

  template {
    container {
      name    = "db-load"
      image   = "docker.io/library/postgres:18.7-alpine"
      cpu     = 0.5
      memory  = "1Gi"
      command = ["/bin/sh", "-c", "echo \"$LOAD_SCRIPT_B64\" | base64 -d > /tmp/db-load.sh && exec sh /tmp/db-load.sh"]

      dynamic "env" {
        for_each = {
          LOAD_SCRIPT_B64 = base64encode(replace(file("${path.module}/../../../deploy/azure/db-load.sh"), "\r\n", "\n"))
          ROLES_SQL_B64   = base64encode(replace(file("${path.module}/../../../scripts/aws/rds-roles.sql"), "\r\n", "\n"))
          PGHOST          = azurerm_postgresql_flexible_server.main.fqdn
          PGUSER          = "vendora_admin"
          PGDATABASE      = "vendora_db"
          PGSSLMODE       = "require"
          DUMP_FILE       = "/seed/vendora_test.dump"
        }

        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = {
          PGPASSWORD   = "db-admin-password"
          APP_PASSWORD = "api-db-pass"
          AI_PASSWORD  = "ai-db-password"
        }

        content {
          name        = env.key
          secret_name = env.value
        }
      }

      volume_mounts {
        name = "seed"
        path = "/seed"
      }
    }

    volume {
      name         = "seed"
      storage_type = "AzureFile"
      storage_name = azurerm_container_app_environment_storage.seed.name
    }
  }

  tags = merge(local.tags, { Component = "db-load" })

  depends_on = [time_sleep.secret_roles]
}
