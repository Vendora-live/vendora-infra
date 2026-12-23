-- Invented rows for run-db-tests.sh. No real data.
INSERT INTO users (id, email, password_hash, role_type, provider, is_active, two_factor_enabled, totp_secret, first_name, last_name) VALUES
 (1, 'admin@shop.example', 'h1', 'ADMIN', 'LOCAL', true, true, 'TOTP', 'Ayse', 'Yilmaz'),
 (2, 'seller@shop.example', 'h2', 'CORPORATE', 'LOCAL', true, false, NULL, 'Ali', 'Kaya'),
 (3, 'buyer@shop.example', NULL, 'INDIVIDUAL', 'GOOGLE', true, false, NULL, 'Can', 'Demir'),
 (4, 'other@shop.example', 'h4', 'INDIVIDUAL', 'LOCAL', true, false, NULL, NULL, NULL),
 (5, 'pending@shop.example', 'h5', 'CORPORATE', 'LOCAL', true, false, NULL, 'Eda', 'Koc');
INSERT INTO recovery_codes (user_id, code_hash) VALUES (1, 'x');
INSERT INTO categories (id, name) VALUES (1, 'Phones');
INSERT INTO stores (id, owner_id, name, status) SELECT 1, 2, 'Shop', :'store_status';
INSERT INTO products (id, store_id, category_id, name, sku, stock_quantity, unit_price) VALUES (1, 1, 1, 'Phone', 'SKU1', 5, 10);
INSERT INTO addresses (id, user_id, city, district, full_address, phone_number, zip_code) VALUES (1, 3, 'Ankara', 'Cankaya', 'Real street 5', '05321234567', '06000');
INSERT INTO orders (id, user_id, address_id, order_date, status, grand_total) VALUES (1, 3, 1, now(), 'PAID', 10);
INSERT INTO payments (id, order_id, amount, payment_method, status, transaction_key, payment_intent_id) VALUES (1, 1, 10, 'CREDIT_CARD', 'SUCCESS', 'pi_real', 'pi_real');
INSERT INTO reviews (id, product_id, user_id, star_rating, comment_text) VALUES
 (1, 1, 3, 5, 'Nice phone'), (2, 1, 4, 1, 'Call me 0532 123 45 67'), (3, 1, 4, 2, 'write to a.b@mail.com');
INSERT INTO audit_logs (id, user_id, action, user_role, details) VALUES (1, 1, 'LOGIN', 'ADMIN', 'admin@shop.example');
INSERT INTO chat_histories (id, user_id, initial_query, title) VALUES (1, 3, 'q', 't');
INSERT INTO chat_messages (id, history_id, role, "timestamp", content) VALUES (1, 1, 'user', now(), 'hi');
INSERT INTO refresh_tokens (id, user_id, token, expires_at) VALUES (1, 3, 'tok', now());
