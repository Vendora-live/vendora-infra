-- Gate between sanitize.sql and pg_dump: any personal data left = error, no dump.
-- Session settings vendora.mail_individual / _corporate / _admin hold the three test addresses.
DO $check$
DECLARE
  allowed text[] := ARRAY[lower(current_setting('vendora.mail_individual')),
                          lower(current_setting('vendora.mail_corporate')),
                          lower(current_setting('vendora.mail_admin'))];
  c record;
  n bigint;
BEGIN
  SELECT count(*) INTO n FROM users
   WHERE lower(email) <> ALL (allowed) AND email !~ '^delivered\+user[0-9]+@resend\.dev$';
  IF n > 0 THEN RAISE EXCEPTION 'sanitize check: % users still have a real e-mail', n; END IF;

  SELECT count(*) INTO n FROM users WHERE lower(email) = ANY (allowed);
  IF n <> 3 THEN RAISE EXCEPTION 'sanitize check: expected 3 test accounts, found %', n; END IF;

  SELECT count(*) INTO n FROM users
   WHERE totp_secret IS NOT NULL OR two_factor_enabled OR first_name <> 'Test' OR last_name <> 'User' || id;
  IF n > 0 THEN RAISE EXCEPTION 'sanitize check: % users keep a name or a 2FA secret', n; END IF;

  SELECT count(DISTINCT password_hash) INTO n FROM users;
  IF n <> 1 OR EXISTS (SELECT FROM users WHERE password_hash IS NULL) THEN
    RAISE EXCEPTION 'sanitize check: an original password hash is left';
  END IF;

  SELECT count(*) INTO n FROM addresses WHERE phone_number <> '05550000000' OR full_address !~ '^Test Mah\. Test Sok\. No:[0-9]+$';
  IF n > 0 THEN RAISE EXCEPTION 'sanitize check: % real addresses left', n; END IF;

  -- Real Stripe ids would let staging query or cancel production payments.
  SELECT count(*) INTO n FROM payments
   WHERE payment_intent_id IS NOT NULL OR error_message IS NOT NULL OR transaction_key <> 'anon-' || id;
  IF n > 0 THEN RAISE EXCEPTION 'sanitize check: % payments keep Stripe data', n; END IF;

  FOR c IN SELECT unnest(ARRAY['refresh_tokens', 'verification_tokens', 'recovery_codes', 'audit_logs',
                               'chat_messages', 'chat_histories', 'corporate_update_requests']) AS t LOOP
    EXECUTE format('SELECT count(*) FROM %I', c.t) INTO n;
    IF n > 0 THEN RAISE EXCEPTION 'sanitize check: table % is not empty', c.t; END IF;
  END LOOP;

  -- Safety net: an e-mail address in ANY text column, including columns added later.
  FOR c IN
    SELECT table_name AS t, column_name AS col FROM information_schema.columns
     WHERE table_schema = 'public' AND data_type IN ('text', 'character varying')
       AND NOT (table_name = 'users' AND column_name = 'email')
  LOOP
    EXECUTE format('SELECT count(*) FROM %I WHERE %I ~* %L', c.t, c.col, '[a-z0-9._%+-]+@[a-z0-9-]+\.[a-z]{2,}') INTO n;
    IF n > 0 THEN RAISE EXCEPTION 'sanitize check: %.% contains % e-mail addresses', c.t, c.col, n; END IF;
  END LOOP;

  -- Phone numbers in free text (10+ digits, separators allowed).
  FOR c IN
    SELECT * FROM (VALUES ('reviews', 'comment_text'), ('store_reviews', 'comment_text'),
                          ('refund_requests', 'reason'), ('refund_requests', 'rejection_reason'),
                          ('product_questions', 'question_text'), ('product_questions', 'answer_text')) AS v (t, col)
  LOOP
    EXECUTE format('SELECT count(*) FROM %I WHERE %I ~ %L', c.t, c.col, '([0-9][ ()./-]*){10,}') INTO n;
    IF n > 0 THEN RAISE EXCEPTION 'sanitize check: %.% contains % phone numbers', c.t, c.col, n; END IF;
  END LOOP;
END
$check$;
SELECT 'sanitize checks passed' AS result;
