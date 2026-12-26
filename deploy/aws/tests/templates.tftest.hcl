# Run: terraform init -backend=false && terraform test   (no credentials needed)

run "nginx_origin_lockdown" {
  command = plan

  assert {
    condition     = strcontains(output.nginx_conf, "ssl_verify_client on;")
    error_message = "nginx must require a client certificate (Authenticated Origin Pulls)."
  }
  assert {
    condition     = strcontains(output.nginx_conf, "ssl_client_certificate /etc/nginx/certs/cloudflare-origin-pull-ca.pem;")
    error_message = "Cloudflare origin-pull CA is not configured."
  }
  assert {
    condition     = alltrue([for c in var.cloudflare_ipv4_cidrs : strcontains(output.nginx_conf, "set_real_ip_from ${c};")])
    error_message = "Every Cloudflare range needs a set_real_ip_from line."
  }
  assert {
    condition     = strcontains(output.nginx_conf, "real_ip_header CF-Connecting-IP;")
    error_message = "real_ip_header must be CF-Connecting-IP."
  }
  assert {
    condition     = !can(regex("listen\\s+80", output.nginx_conf))
    error_message = "nginx must not listen on port 80."
  }
  assert {
    condition     = strcontains(output.nginx_conf, "location = /robots.txt")
    error_message = "robots.txt block missing."
  }
  assert {
    condition     = strcontains(output.nginx_conf, "server_tokens off;") && strcontains(output.nginx_conf, "client_max_body_size 20m;")
    error_message = "server_tokens / client_max_body_size missing."
  }
  assert {
    condition     = strcontains(output.nginx_conf, "proxy_buffering off;")
    error_message = "SSE block must disable buffering."
  }
}

run "bootstrap_autostart_false" {
  command = plan
  variables {
    app_autostart = false
  }

  assert {
    condition     = strcontains(output.bootstrap, "sha256sum -c")
    error_message = "docker compose plugin download must be sha256-verified."
  }
  assert {
    condition     = !strcontains(output.bootstrap, "enable --now vendora.service")
    error_message = "app_autostart=false must not start the app."
  }
  assert {
    condition     = strcontains(output.bootstrap, "systemctl enable vendora.service")
    error_message = "Service must still be enabled."
  }
  assert {
    condition     = strcontains(output.bootstrap, "s3://vendora-ops-test/config/api/")
    error_message = "Config must be copied from the ops bucket by role."
  }
  assert {
    condition     = strcontains(output.bootstrap, "chown 10001:10001 /opt/vendora/uploads")
    error_message = "uploads must be owned by uid 10001."
  }
}

run "bootstrap_autostart_true" {
  command = plan
  variables {
    app_autostart = true
  }

  assert {
    condition     = strcontains(output.bootstrap, "systemctl enable --now vendora.service")
    error_message = "app_autostart=true must start the app."
  }
}

run "bootstrap_ai_role" {
  command = plan
  variables {
    role = "ai"
  }

  assert {
    condition     = strcontains(output.bootstrap, "s3://vendora-ops-test/config/ai/") && !strcontains(output.bootstrap, "vendora-uploads-backup")
    error_message = "ai role must not set up uploads sync."
  }
  assert {
    condition     = strcontains(output.bootstrap, "/vendora/prod/ai/")
    error_message = "ai role must read only its own SSM path."
  }
}

# Without a key the backend simply does not offer the feature, so a missing
# parameter must not stop the stack (":-", not ":?").
run "optional_backend_keys" {
  command = plan

  assert {
    condition = {
      for k, v in output.backend_environment : k => v
      if contains(["IYZICO_API_KEY", "IYZICO_SECRET_KEY", "FIREBASE_CREDENTIALS", "MAIL_INSTAGRAM_URL", "MAIL_CONTACT_ADDRESS"], k)
      } == {
      IYZICO_API_KEY       = "$${IYZICO_API_KEY:-}"
      IYZICO_SECRET_KEY    = "$${IYZICO_SECRET_KEY:-}"
      FIREBASE_CREDENTIALS = "$${FIREBASE_CREDENTIALS:-}"
      MAIL_INSTAGRAM_URL   = "$${MAIL_INSTAGRAM_URL:-}"
      MAIL_CONTACT_ADDRESS = "$${MAIL_CONTACT_ADDRESS:-}"
    }
    error_message = "iyzico and Firebase keys and the mail footer are passed on and stay optional"
  }
}
