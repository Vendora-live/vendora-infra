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

## Gotchas
- Product images live in `./uploads/` on the host, mounted at `/app/uploads` in the backend.
- Root `../docker-compose.yml` is a byte copy of this repo's compose file — edit here, the copy will be removed.
- Several images use `:latest`; pin versions before the next deploy.
