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
- Layout: `terraform/bootstrap` (state bucket), `terraform/modules/{network,budget,security_baseline,ops_bucket,app_secrets,cloudflare_zone,app_host,database}`, `terraform/envs/aws-account` (account level: budget, security baseline, resource group; rarely destroyed), `terraform/envs/aws-prod` (network, RDS, EC2 hosts, DNS; destroyed on idle days, RDS leaves a final snapshot). Tags/rules: `.tflint.hcl`, CI job `terraform`.
- Apply order: `bootstrap` -> `aws-account` -> `aws-prod`. First `aws-account` apply: copy `envs/aws-account/first-run/imports.tf.example` to `imports.tf` (adopts the trail, its bucket and the analyzer a 2026-12-20 test run created), delete it after the apply. Never destroy `aws-account` casually: it holds the budget alarms and the CloudTrail audit log.
- `aws-account` also holds `modules/{ops_bucket,app_secrets,cloudflare_zone}`: Terraform-generated passwords/JWT key/origin cert go to SSM `/vendora/prod/{api,ai,admin}/*` (user-entered keys are never in state); Cloudflare token needs Zone Settings:Edit, Zone:Read and SSL and Certificates:Edit.
- Authenticated Origin Pulls: we use the global mode (zone setting `tls_client_auth`, Cloudflare's shared client cert). The zone-level API (`cloudflare_authenticated_origin_pulls_settings`) needs an uploaded cert and sends nothing without one (nginx: 400 "No required SSL certificate was sent"). nginx must verify against Cloudflare's origin-pull CA, not the Origin CA cert.
- AWS hosts (`deploy/aws/`): files in `/opt/vendora` (compose.yml, release.env, `.env` rendered from SSM at each start), `vendora.service` (render-env + `docker compose up -d`), api also `vendora-uploads-backup.timer` (uploads -> `s3://vendora-ops-<acct>/uploads/` every 15 min, no delete). Shell: `aws ssm start-session --target <instance-id>` (no SSH). Before `aws-prod destroy`: run the backup service once (`systemctl start vendora-uploads-backup`) via SSM, with the user's approval.
- First `aws-prod` apply uses `app_autostart = false`: restore data (`scripts/aws/db-restore.ps1`, runs `rds-roles.sql` before and after) before Flyway ever runs, then start `vendora.service`. AI DB user `vendora_ai` gets column-level SELECT; new tables are not granted automatically.
- Web (`https://vendora.live`): own root `envs/aws-web` (S3 + CloudFront + certificate + GitHub OIDC role), stays up when `aws-prod` is destroyed. Files come from the `Deploy — Production` workflow of vendora-frontend, never from Terraform. App routes and the `www` redirect: `deploy/aws/web/viewer-request.js` (`node --test deploy/aws/web/viewer-request.test.js`). Plan: `../plans/phase-6/aws-3-web.md`.
- `terraform apply` / `destroy` are user-only; agents run only `init -backend=false`, `validate`, `test`, `fmt` (no `plan`).
- Bootstrap first run: copy `terraform/bootstrap/first-run/backend_override.tf.example` to `backend_override.tf`, `init` + `apply`, delete the override, fill `backend.hcl`, then `init -backend-config=backend.hcl -migrate-state`, then rename local `terraform.tfstate` to `terraform.tfstate.pre-migration` (kept as a frozen copy, never read).
- `envs/aws-prod` plan/apply need `CLOUDFLARE_API_TOKEN` in the environment (Windows user env var; never in files).
- Tests, per directory: `terraform init -backend=false && terraform test`. Run them with no AWS credentials in the environment (test runs must use mock providers on every provider alias, `providers = { aws = aws, aws.us_east_1 = aws.us_east_1 }`, otherwise the real provider is used).

## Terraform (Azure staging, until 2027-01-07)
- Plan and runbook: `../plans/phase-6/azure-5-test.md`. `envs/azure-base` (state, Key Vault, file shares, budget; survives) -> `envs/azure-test` (everything charged by the hour). Base and Container Apps in Frankfurt, database in `swedencentral` (peered networks), web in `eastus2`: the Free Trial refuses PostgreSQL in Frankfurt, Sweden had no Container Apps capacity, and only ONE Container Apps environment is allowed (delete a failed one before retrying); `rg-vendora-base`, `rg-vendora-test`, `rg-vendora-test-aca-infra` (Azure's own, goes with the test stack).
- Fresh `azure-test`: `deploy_apps = false` -> apply -> `az containerapp job start -n db-load -g rg-vendora-test` -> check its log -> `deploy_apps = true` -> apply -> bind the certificate once (`az containerapp hostname bind ... --certificate <managed certificate id>`). Before a destroy: `az containerapp hostname delete ... --hostname api.test.vendora.live`. New version: change the image tag in `terraform.tfvars`, plan, apply. The database is not kept over a destroy.
- Seed: `scripts/azure/make-test-dump.ps1` (local copy without personal data, refuses to write a dump if any is left) -> `upload-seed.ps1`. Secrets: `put-user-secrets.ps1`; a key listed in `identities.tf` must exist in Key Vault BEFORE the apply, or the backend does not start. Never upload a raw dump.
- Staging uses its OWN Stripe sandbox: the webhook finds an order by number only, so a shared account would mark the production order with the same number as paid.
- Tests: `terraform test` as above; `deploy/azure/tests/run-db-tests.sh <backend migrations dir>` (throwaway PostgreSQL 18, needs initdb) and `run-nginx-test.sh` (Docker).
- Container Apps mounts ALL secrets of an app when a Secret volume is used, and rewrites `$$` / `$(X)` in plain env values: config files travel as base64 env values.

## Gotchas
- AWS free plan: RDS `backup_retention_period` above 1 is rejected (`FreeTierRestrictionError`). A local `envs/aws-prod/terraform.tfvars` overrides defaults and makes the `restore_off_by_default` test fail locally; CI has no tfvars.
- Windows PowerShell splits unquoted `-backend-config=backend.hcl` at the dot ("No positional arguments are expected"): always quote it, `terraform init "-backend-config=backend.hcl"`. After deleting `backend_override.tf`, `terraform output` fails until the next `init` (backend changed).
- Product images live in `./uploads/` on the host, mounted at `/app/uploads` in the backend.
- Root `../docker-compose.yml` is a byte copy of this repo's compose file — edit here, the copy will be removed.
- Several images use `:latest`; pin versions before the next deploy.
