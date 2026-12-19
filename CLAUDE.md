# vendora-infra — Guide

Production deployment: `docker-compose.yml`, `nginx/conf`, `grafana/provisioning` (Loki datasource, alerts), `.github/workflows/deploy.yml` (SCP + SSH redeploy).
Workspace rules: `../CLAUDE.md`. **Never run anything on the server or create server folders without the user's explicit approval.**

## Services
postgres:16-alpine · redis:7-alpine (AOF) · ai-agent (`ghcr.io/vendora-live/vendora-ai`) · backend (`ghcr.io/vendora-live/vendora-backend`) · nginx (TLS via certbot) · loki:2.9.0 (127.0.0.1:3100) · grafana (`https://grafana.vendora.live`, admin / `GRAFANA_ADMIN_PASSWORD`).

## Deploy
1. Push to GitHub → CI builds images to `ghcr.io/vendora-live/`.
2. Server: `docker compose pull && docker compose up -d --remove-orphans`.
3. After a backend redeploy, if nginx shows upstream errors (containers on different networks): `docker compose up -d --force-recreate nginx`.
4. First install: start `loki grafana` before `nginx` (nginx config resolves the `grafana` hostname).

## Logs (LogQL)
`{service="vendora-backend-1"} |= "ERROR"` · `{service="vendora-backend-1"} |= "[Security]"` · `{service="vendora_nginx"}`

## Terraform (AWS)
- Layout: `terraform/bootstrap` (state bucket), `terraform/modules/{network,budget,security_baseline}`, `terraform/envs/aws-account` (account level: budget, security baseline, resource group; rarely destroyed), `terraform/envs/aws-prod` (Cloudflare ranges + network; destroyed on idle days). Tags/rules: `.tflint.hcl`, CI job `terraform`.
- Apply order: `bootstrap` -> `aws-account` -> `aws-prod`. First `aws-account` apply: copy `envs/aws-account/first-run/imports.tf.example` to `imports.tf` (adopts the trail, its bucket and the analyzer a 2026-12-20 test run created), delete it after the apply. Never destroy `aws-account` casually: it holds the budget alarms and the CloudTrail audit log.
- `terraform apply` / `destroy` are user-only; agents run only `init -backend=false`, `validate`, `test`, `fmt` (no `plan`).
- Bootstrap first run: copy `terraform/bootstrap/first-run/backend_override.tf.example` to `backend_override.tf`, `init` + `apply`, delete the override, fill `backend.hcl`, then `init -backend-config=backend.hcl -migrate-state`, then rename local `terraform.tfstate` to `terraform.tfstate.pre-migration` (kept as a frozen copy, never read).
- `envs/aws-prod` plan/apply need `CLOUDFLARE_API_TOKEN` in the environment (Windows user env var; never in files).
- Tests, per directory: `terraform init -backend=false && terraform test`. Run them with no AWS credentials in the environment (test runs must use mock providers on every provider alias, `providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }`, otherwise the real provider is used).

## Gotchas
- Windows PowerShell splits unquoted `-backend-config=backend.hcl` at the dot ("No positional arguments are expected"): always quote it, `terraform init "-backend-config=backend.hcl"`. After deleting `backend_override.tf`, `terraform output` fails until the next `init` (backend changed).
- Product images live in `./uploads/` on the host, mounted at `/app/uploads` in the backend.
- Root `../docker-compose.yml` is a byte copy of this repo's compose file — edit here, the copy will be removed.
- Several images use `:latest`; pin versions before the next deploy.
