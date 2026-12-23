# Cache and rate-limit counters only; nothing is lost when it restarts.
resource "azurerm_container_app" "redis" {
  name                         = "redis"
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app["redis"].id]
  }

  secret {
    name                = "api-redis-password"
    identity            = azurerm_user_assigned_identity.app["redis"].id
    key_vault_secret_id = local.secret_uri["api-redis-password"]
  }

  ingress {
    external_enabled = false
    transport        = "tcp"
    target_port      = 6379
    exposed_port     = 6379

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 1
    max_replicas = 1

    container {
      name    = "redis"
      image   = "docker.io/library/redis:7.4.12-alpine"
      cpu     = 0.25
      memory  = "0.5Gi"
      command = ["/bin/sh", "-c", "exec docker-entrypoint.sh redis-server --save '' --appendonly no --requirepass \"$REDIS_PASSWORD\""]

      env {
        name        = "REDIS_PASSWORD"
        secret_name = "api-redis-password"
      }
    }
  }

  tags = merge(local.tags, { Component = "redis" })

  depends_on = [time_sleep.secret_roles]
}
