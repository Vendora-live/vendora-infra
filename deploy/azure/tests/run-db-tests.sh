#!/bin/bash
# Tests sanitize.sql, verify-sanitized.sql and db-load.sh against a throwaway
# PostgreSQL 18 cluster on port 55499 (own data directory, deleted afterwards).
# Needs initdb/pg_ctl/psql 18 on PATH. Usage: run-db-tests.sh <dir with Flyway migrations>
set -u
cd "$(dirname "$0")/../../.." || exit 1
mig=$1
work=$(mktemp -d)
export PGHOST=localhost PGPORT=55499 PGUSER=vendora_admin PGCLIENTENCODING=UTF8
fails=0
stop() { pg_ctl -D "$work/db" -m immediate stop >/dev/null 2>&1; rm -rf "$work"; }
trap stop EXIT
ok() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$2], got [$3]"; fails=$((fails + 1)); fi; }
q() { psql -X -t -A -d "$1" -c "$2" | tr -d '\r'; }

initdb -D "$work/db" -U postgres -A trust -E UTF8 --no-locale >/dev/null || exit 1
pg_ctl -D "$work/db" -o "-p $PGPORT -c listen_addresses=localhost" -l "$work/log" -w start >/dev/null || exit 1
# Same power as a managed-database admin: no superuser.
psql -X -q -U postgres -d postgres -c "CREATE ROLE vendora_admin LOGIN CREATEDB CREATEROLE"

new_db() { # name store_status
  psql -X -q -d postgres -c "CREATE DATABASE $1"
  for f in $(ls "$mig"/V*.sql | sort -V); do psql -X -q -v ON_ERROR_STOP=1 -d "$1" -f "$f" >/dev/null || return 1; done
  psql -X -q -v ON_ERROR_STOP=1 -v store_status="$2" -d "$1" -c "SET search_path = public" -f deploy/azure/tests/fixture.sql || return 1
}
mails="SET vendora.mail_individual = 'i@t.test'; SET vendora.mail_corporate = 'c@t.test'; SET vendora.mail_admin = 'a@t.test'; SET vendora.password = 'Test-Pass-1';"
verify() { psql -X -q -v ON_ERROR_STOP=1 -d "$1" -c "$mails" -f scripts/azure/verify-sanitized.sql >"$work/out" 2>&1; echo $?; }
sanitize() { psql -X -q -v ON_ERROR_STOP=1 --single-transaction -d "$1" -c "$mails" -f scripts/azure/sanitize.sql >"$work/out" 2>&1; echo $?; }

new_db anon ACTIVE || { echo "FAIL fixture"; exit 1; }
ok "verify rejects raw data" 3 "$(verify anon)"
ok "sanitize runs" 0 "$(sanitize anon)"; cat "$work/out"
ok "verify accepts sanitized data" 0 "$(verify anon)"; cat "$work/out"
ok "test accounts" "1 a@t.test|2 c@t.test|3 i@t.test" "$(q anon "SELECT string_agg(id || ' ' || email, '|' ORDER BY id) FROM users WHERE email LIKE '%@t.test'")"
ok "old account can log in" "t" "$(q anon "SELECT bool_and(is_active AND provider = 'LOCAL' AND password_hash LIKE '\$2a\$10\$%') FROM users")"
ok "harmless review stays" "Nice phone" "$(q anon "SELECT comment_text FROM reviews WHERE id = 1")"
ok "city stays" "Ankara" "$(q anon "SELECT city FROM addresses")"
ok "row counts stay" "1 1 5" "$(q anon "SELECT (SELECT count(*) FROM products) || ' ' || (SELECT count(*) FROM orders) || ' ' || (SELECT count(*) FROM users)")"
ok "no extension in the dump" "0" "$(q anon "SELECT count(*) FROM pg_extension WHERE extname = 'pgcrypto'")"

# Each leak on its own must stop the dump.
leak() { psql -X -q -d anon -c "$2" >/dev/null; ok "verify catches $1" 3 "$(verify anon)"; psql -X -q -d anon -c "$3" >/dev/null; }
leak "a Stripe id" "UPDATE payments SET payment_intent_id = 'pi_x'" "UPDATE payments SET payment_intent_id = NULL"
leak "an e-mail in a product text" "UPDATE products SET description = 'mail x@y.com'" "UPDATE products SET description = NULL"
leak "a phone in a review" "UPDATE reviews SET comment_text = '+90 532 123 45 67' WHERE id = 1" "UPDATE reviews SET comment_text = 'Nice phone' WHERE id = 1"
leak "a 2FA secret" "UPDATE users SET totp_secret = 'S' WHERE id = 4" "UPDATE users SET totp_secret = NULL"
ok "clean again" 0 "$(verify anon)"

new_db nostore PENDING
ok "sanitize refuses without an active store" 3 "$(sanitize nostore)"

# db-load.sh against the same server
pg_dump -Fc --no-owner --no-acl -d anon -f "$work/seed.dump"
export PGDATABASE=vendora_db APP_PASSWORD=app AI_PASSWORD=ai DUMP_FILE="$work/seed.dump" PGPASSWORD=x
ROLES_SQL_B64=$(base64 -w0 scripts/aws/rds-roles.sql); export ROLES_SQL_B64
load() { sh deploy/azure/db-load.sh >"$work/out" 2>&1; echo $?; }
ok "load without a dump fails" 1 "$(DUMP_FILE=/nope load)"
ok "first load works" 0 "$(load)"; tail -12 "$work/out"
ok "tables belong to the app role" "vendora_app" "$(q vendora_db "SELECT DISTINCT tableowner FROM pg_tables WHERE schemaname = 'public'")"
ok "ai role cannot read password hashes" "f t" "$(q vendora_db "SELECT CASE WHEN has_column_privilege('vendora_ai','users','password_hash','SELECT') THEN 't' ELSE 'f' END || ' ' || CASE WHEN has_table_privilege('vendora_ai','products','SELECT') THEN 't' ELSE 'f' END")"
ok "ai role cannot read events, payment pages, notifications or phones" "0" "$(q vendora_db "SELECT count(*) FROM pg_tables WHERE tablename IN ('event_publication', 'payment_pages', 'notifications', 'push_devices') AND has_table_privilege('vendora_ai', 'public.' || tablename, 'SELECT')")"
ok "second load refuses" 1 "$(load)"; tail -1 "$work/out"
ok "data untouched" "5" "$(q vendora_db "SELECT count(*) FROM users")"

echo "failures: $fails"; exit "$fails"
