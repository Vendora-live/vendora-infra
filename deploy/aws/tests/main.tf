# Tiny test root: renders the server templates with mock inputs. No providers, no AWS calls.
terraform {
  required_version = ">= 1.9"
}

variable "cloudflare_ipv4_cidrs" {
  type    = list(string)
  default = ["173.245.48.0/20", "103.21.244.0/22", "198.41.128.0/17"]
}

variable "app_autostart" {
  type    = bool
  default = false
}

variable "role" {
  type    = string
  default = "api"
}

locals {
  nginx_conf = templatefile("${path.module}/../api/nginx.conf.tftpl", {
    cloudflare_ipv4_cidrs = var.cloudflare_ipv4_cidrs
  })
  bootstrap = templatefile("${path.module}/../bootstrap.sh.tftpl", {
    role          = var.role
    ops_bucket    = "vendora-ops-test"
    app_autostart = var.app_autostart
    region        = "eu-central-1"
  })
}

output "nginx_conf" {
  value = local.nginx_conf
}

output "bootstrap" {
  value = local.bootstrap
}

output "backend_environment" {
  value = yamldecode(file("${path.module}/../api/compose.yml")).services.backend.environment
}
