resource "azurerm_container_app" "ai" {
  count = var.deploy_apps ? 1 : 0

  name                         = "ai"
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app["ai"].id]
  }

  dynamic "secret" {
    for_each = toset(local.identity_secrets["ai"])

    content {
      name                = secret.value
      identity            = azurerm_user_assigned_identity.app["ai"].id
      key_vault_secret_id = local.secret_uri[secret.value]
    }
  }

  # Inside the environment only: http://ai/chat
  ingress {
    external_enabled           = false
    allow_insecure_connections = true
    transport                  = "http"
    target_port                = 8000

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0
    max_replicas = 1

    container {
      name   = "ai-agent"
      image  = "ghcr.io/vendora-live/vendora-ai:${var.ai_image_tag}"
      cpu    = 0.5
      memory = "1Gi"

      dynamic "env" {
        for_each = {
          DB_HOST    = azurerm_postgresql_flexible_server.main.fqdn
          DB_PORT    = "5432"
          DB_NAME    = "vendora_db"
          DB_USER    = "vendora_ai"
          DB_SSLMODE = "require"
        }

        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = {
          DB_PASSWORD    = "ai-db-password"
          OPENAI_API_KEY = "ai-openai-api-key"
        }

        content {
          name        = env.key
          secret_name = env.value
        }
      }

      startup_probe {
        transport               = "HTTP"
        port                    = 8000
        path                    = "/health"
        interval_seconds        = 5
        failure_count_threshold = 30
      }
    }
  }

  tags = merge(local.tags, { Component = "ai" })

  depends_on = [time_sleep.secret_roles]
}
