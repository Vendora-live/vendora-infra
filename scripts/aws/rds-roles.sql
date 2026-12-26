-- Vendora RDS roles. Idempotent: run BEFORE pg_restore (creates roles) and again AFTER it (grants need the tables).
-- Run as the RDS master (vendora_admin) against vendora_db, passwords supplied as psql variables:
--   \set app_password '...'   \set ai_password '...'   (db-restore.ps1 feeds them through stdin, never argv)
-- New tables are NOT granted to vendora_ai automatically: add them here on purpose (users columns, new tables).

-- roles: create if missing, always (re)sync password
SELECT 'CREATE ROLE vendora_app LOGIN'
 WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'vendora_app') \gexec
SELECT 'CREATE ROLE vendora_ai LOGIN'
 WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'vendora_ai') \gexec
SELECT format('ALTER ROLE vendora_app PASSWORD %L', :'app_password') \gexec
SELECT format('ALTER ROLE vendora_ai PASSWORD %L', :'ai_password') \gexec

-- lets the master run pg_restore --role=vendora_app (SET ROLE)
GRANT vendora_app TO vendora_admin;

-- vendora_app: owns the schema objects (Flyway creates tables as this role)
GRANT CONNECT, CREATE ON DATABASE vendora_db TO vendora_app;
GRANT USAGE, CREATE ON SCHEMA public TO vendora_app;

-- vendora_ai: read-only
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT CONNECT ON DATABASE vendora_db TO vendora_ai;
GRANT USAGE ON SCHEMA public TO vendora_ai;

DO $grants$
DECLARE
  t record;
BEGIN
  -- SELECT on every table except the sensitive ones; users is handled column by column below
  FOR t IN
    SELECT tablename FROM pg_tables
     WHERE schemaname = 'public'
       AND tablename NOT IN ('refresh_tokens', 'verification_tokens', 'recovery_codes',
                             'flyway_schema_history', 'users', 'payments',
                             'event_publication', 'payment_pages', 'notifications', 'push_devices')
  LOOP
    EXECUTE format('GRANT SELECT ON public.%I TO vendora_ai', t.tablename);
  END LOOP;

  -- make sure nothing sensitive is left over from an earlier run
  FOR t IN
    SELECT tablename FROM pg_tables
     WHERE schemaname = 'public'
       AND tablename IN ('refresh_tokens', 'verification_tokens', 'recovery_codes',
                         'flyway_schema_history', 'users', 'payments',
                         'event_publication', 'payment_pages', 'notifications', 'push_devices')
  LOOP
    EXECUTE format('REVOKE ALL ON public.%I FROM vendora_ai', t.tablename);
  END LOOP;

  -- users: everything except password_hash and totp_secret (columns from V1 + V2)
  IF to_regclass('public.users') IS NOT NULL THEN
    GRANT SELECT (id, email, first_name, last_name, role_type, provider, is_active,
                  two_factor_enabled, preferred_language, preferred_theme,
                  created_at, updated_at)
      ON public.users TO vendora_ai;
  END IF;

  -- payments: no Stripe identifiers (transaction_key, payment_intent_id) or provider error text.
  IF to_regclass('public.payments') IS NOT NULL THEN
    GRANT SELECT (id, order_id, amount, payment_method, status, created_at, updated_at)
      ON public.payments TO vendora_ai;
  END IF;
END
$grants$;
