#!/bin/sh
# Loads the seed dump into an EMPTY database, once. Runs as the Container Apps
# job "db-load" (the database has no public address). Roles come from the same
# SQL file as AWS. Passwords arrive as environment variables from Key Vault.
#   env: PGHOST PGUSER PGPASSWORD PGDATABASE APP_PASSWORD AI_PASSWORD ROLES_SQL_B64 DUMP_FILE
set -eu

if [ ! -f "$DUMP_FILE" ]; then
  echo "ERROR: $DUMP_FILE not found (run scripts/azure/upload-seed.ps1)" >&2
  exit 1
fi

# Created here, not by Terraform: vendora_admin must own the database to grant on it.
exists=$(psql -X -t -A -d postgres -c "SELECT count(*) FROM pg_database WHERE datname = '$PGDATABASE'")
if [ "$exists" = "0" ]; then
  psql -X -q -v ON_ERROR_STOP=1 -d postgres -c "CREATE DATABASE $PGDATABASE"
fi

tables=$(psql -X -t -A -c "SELECT count(*) FROM pg_tables WHERE schemaname = 'public'")
if [ "$tables" != "0" ]; then
  echo "ERROR: database is not empty ($tables tables), nothing was changed" >&2
  exit 1
fi

# Passwords go through stdin, never through the process list.
apply_roles() {
  {
    printf "\\\\set app_password '%s'\n\\\\set ai_password '%s'\n" "$APP_PASSWORD" "$AI_PASSWORD"
    echo "$ROLES_SQL_B64" | base64 -d
  } | psql -X -q -v ON_ERROR_STOP=1 -f -
}

apply_roles
pg_restore --no-owner --no-acl --exit-on-error --single-transaction --role=vendora_app -d "$PGDATABASE" "$DUMP_FILE"
apply_roles # grants need the tables

psql -X -v ON_ERROR_STOP=1 -c "
  SELECT 'products' AS tbl, count(*) FROM products
  UNION ALL SELECT 'orders', count(*) FROM orders
  UNION ALL SELECT 'users', count(*) FROM users
  UNION ALL SELECT 'refresh_tokens', count(*) FROM refresh_tokens"
echo "Seed load finished."
