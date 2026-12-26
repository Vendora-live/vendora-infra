resource "azurerm_container_app" "backend" {
  count = var.deploy_apps ? 1 : 0

  name                         = "backend"
  resource_group_name          = azurerm_resource_group.main.name
  container_app_environment_id = azurerm_container_app_environment.main.id
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app["api"].id]
  }

  dynamic "secret" {
    for_each = toset(local.identity_secrets["api"])

    content {
      name                = secret.value
      identity            = azurerm_user_assigned_identity.app["api"].id
      key_vault_secret_id = local.secret_uri[secret.value]
    }
  }

  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    transport                  = "http"
    target_port                = 8081 # nginx sidecar, never the backend directly

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    # Exactly one: SSE connections live in memory, scheduled jobs have no lock.
    min_replicas = 1
    max_replicas = 1

    container {
      name   = "backend"
      image  = "ghcr.io/vendora-live/vendora-backend:${var.backend_image_tag}"
      cpu    = 1
      memory = "2Gi"

      dynamic "env" {
        for_each = {
          DB_URL                   = "jdbc:postgresql://${azurerm_postgresql_flexible_server.main.fqdn}:5432/vendora_db?sslmode=require"
          DB_USERNAME              = "vendora_app"
          REDIS_HOST               = azurerm_container_app.redis.name
          REDIS_PORT               = "6379"
          AI_AGENT_URL             = "http://ai/chat"
          APP_CORS_ALLOWED_ORIGINS = "https://${local.web_host}"
          APP_FRONTEND_URL         = "https://${local.web_host}"
          APP_BACKEND_URL          = "https://${local.api_host}"
          COOKIE_DOMAIN            = local.web_host
          JAVA_TOOL_OPTIONS        = "-Xmx1g"
        }

        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = { for k, v in {
          MAIL_INSTAGRAM_URL   = var.mail_instagram_url
          MAIL_CONTACT_ADDRESS = var.mail_contact_address
        } : k => v if v != "" }

        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = {
          DB_PASS                   = "api-db-pass"
          REDIS_PASSWORD            = "api-redis-password"
          JWT_SECRET                = "api-jwt-secret"
          MAIL_API_KEY              = "api-mail-api-key"
          STRIPE_SECRET_KEY         = "api-stripe-secret-key"
          STRIPE_WEBHOOK_SECRET_KEY = "api-stripe-webhook-secret-key"
          GOOGLE_CLIENT_ID          = "api-google-client-id"
          GOOGLE_CLIENT_SECRET      = "api-google-client-secret"
          IYZICO_API_KEY            = "api-iyzico-api-key"
          IYZICO_SECRET_KEY         = "api-iyzico-secret-key"
          FIREBASE_CREDENTIALS      = "api-firebase-credentials"
        }

        content {
          name        = env.key
          secret_name = env.value
        }
      }

      volume_mounts {
        name = "uploads"
        path = "/app/uploads"
      }

      # Spring Boot + Flyway: up to 5 minutes.
      startup_probe {
        transport               = "TCP"
        port                    = 8080
        interval_seconds        = 10
        failure_count_threshold = 30
      }

      readiness_probe {
        transport        = "HTTP"
        port             = 8080
        path             = "/api/categories?pageNumber=0&pageSize=1"
        interval_seconds = 30
        timeout          = 10
      }
    }

    container {
      name    = "nginx"
      image   = "docker.io/library/nginx:1.30.9-alpine"
      cpu     = 0.25
      memory  = "0.5Gi"
      command = ["/bin/sh", "-c", "echo \"$NGINX_CONF_B64\" | base64 -d > /etc/nginx/conf.d/default.conf && exec nginx -g 'daemon off;'"]

      env {
        name  = "NGINX_CONF_B64"
        value = base64encode(replace(file("${path.module}/../../../deploy/azure/nginx.conf"), "\r\n", "\n"))
      }
    }

    volume {
      name          = "uploads"
      storage_type  = "AzureFile"
      storage_name  = azurerm_container_app_environment_storage.uploads.name
      mount_options = "uid=10001,gid=10001,dir_mode=0750,file_mode=0640"
    }
  }

  tags = merge(local.tags, { Component = "api" })

  depends_on = [time_sleep.secret_roles]
}
