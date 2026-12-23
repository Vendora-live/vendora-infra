-- Removes personal data from a COPY of the Vendora database (never run it on the original).
-- make-test-dump.ps1 creates the copy, sets the session settings below and runs
-- verify-sanitized.sql afterwards.
--   vendora.mail_individual / vendora.mail_corporate / vendora.mail_admin : the three test logins
--   vendora.password : one password for every account

TRUNCATE refresh_tokens, verification_tokens, recovery_codes, audit_logs,
         chat_messages, chat_histories, corporate_update_requests;

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- delivered+<label>@resend.dev is Resend's test address: accepted, delivered to nobody.
UPDATE users SET
  email = 'delivered+user' || id || '@resend.dev',
  first_name = 'Test',
  last_name = 'User' || id,
  provider = 'LOCAL',
  password_hash = h.hash,
  totp_secret = NULL,
  two_factor_enabled = false
FROM (SELECT crypt(current_setting('vendora.password'), gen_salt('bf', 10)) AS hash) AS h;

DROP EXTENSION pgcrypto; -- would otherwise be in the dump and need allow-listing on Azure

-- Test logins: the buyer with the most orders, the seller with the most products, the first admin.
DO $accounts$
DECLARE
  buyer bigint;
  seller bigint;
  admin bigint;
BEGIN
  SELECT u.id INTO buyer FROM users u LEFT JOIN orders o ON o.user_id = u.id
   WHERE u.role_type = 'INDIVIDUAL' AND u.is_active GROUP BY u.id ORDER BY count(o.id) DESC, u.id LIMIT 1;
  SELECT u.id INTO seller FROM users u JOIN stores s ON s.owner_id = u.id LEFT JOIN products p ON p.store_id = s.id
   WHERE u.role_type = 'CORPORATE' AND u.is_active AND s.status = 'ACTIVE'
   GROUP BY u.id ORDER BY count(p.id) DESC, u.id LIMIT 1;
  SELECT id INTO admin FROM users WHERE role_type = 'ADMIN' AND is_active ORDER BY id LIMIT 1;

  IF buyer IS NULL OR seller IS NULL OR admin IS NULL THEN
    RAISE EXCEPTION 'no active buyer (%), seller with an active store (%) or admin (%)', buyer, seller, admin;
  END IF;

  UPDATE users SET email = current_setting('vendora.mail_individual') WHERE id = buyer;
  UPDATE users SET email = current_setting('vendora.mail_corporate') WHERE id = seller;
  UPDATE users SET email = current_setting('vendora.mail_admin') WHERE id = admin;
END
$accounts$;

UPDATE addresses SET
  full_address = 'Test Mah. Test Sok. No:' || id,
  phone_number = '05550000000';

-- transaction_key is NOT NULL; the prefix keeps it from looking like a Stripe id (pi_ / cs_).
UPDATE payments SET
  transaction_key = 'anon-' || id,
  payment_intent_id = NULL,
  error_message = NULL;

-- Free text: replace only rows that contain an e-mail address or a phone number.
DO $texts$
DECLARE
  c record;
BEGIN
  FOR c IN
    SELECT * FROM (VALUES ('reviews', 'comment_text'), ('store_reviews', 'comment_text'),
                          ('refund_requests', 'reason'), ('refund_requests', 'rejection_reason'),
                          ('product_questions', 'question_text'), ('product_questions', 'answer_text')) AS v (t, col)
  LOOP
    EXECUTE format('UPDATE %I SET %I = %L WHERE %I ~* %L', c.t, c.col, 'Test text', c.col,
                   '[a-z0-9._%+-]+@[a-z0-9-]+\.[a-z]{2,}|([0-9][ ()./-]*){10,}');
  END LOOP;
END
$texts$;
