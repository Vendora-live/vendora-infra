#!/usr/bin/env bash
# Compare two `pg_dump --schema-only` files (expected vs actual); exit 0 if equal, 1 if not.
#
# Usage: schema-diff.sh expected.sql actual.sql
#   expected.sql  schema the app's Flyway V1 produces (dump of a throwaway DB the app booted against)
#   actual.sql    dump of the database to check (e.g. production)
#
# Producing the production dump (the user runs this on the server, not an agent):
#   docker exec <postgres-container> pg_dump -U <user> -d <db> --schema-only --no-owner --no-privileges > prod-schema.sql
# Producing the expected dump: start a throwaway postgres container and boot the app once against it with
#   --spring.flyway.target=1   (V1 only; prod is at V1, so without the target V2/V3 always show up as differences)
# then dump it:
#   docker exec <throwaway> pg_dump -U postgres -d <db> --schema-only --no-owner --no-privileges > expected.sql
# flyway_schema_history is ignored (it only exists on one side).
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "Usage: $0 expected.sql actual.sql" >&2
  exit 2
fi

# Strip comments, SET lines, psql meta lines and blanks; one statement per line, sorted.
normalise() {
  grep -v -e '^--' -e '^SET ' -e '^SELECT pg_catalog' -e '^\\' "$1" \
    | tr '\n' ' ' | sed 's/;/;\n/g' \
    | sed 's/^[[:space:]]*//; s/[[:space:]]\+/ /g; /^$/d' \
    | { grep -v 'flyway_schema_history' || true; } \
    | sort
}

if diff -u --label expected --label actual <(normalise "$1") <(normalise "$2"); then
  echo "Schemas are equal."
  exit 0
fi
exit 1
