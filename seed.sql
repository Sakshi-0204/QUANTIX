-- =========================================================
-- SEED DATA -- run AFTER schema.sql
-- Includes the exact demo scenario:
-- "Normal UPI transaction -> unusual ATM withdrawal -> new device
--  -> new location -> HIGH/CRITICAL risk"
-- Plus other customers for variety in the dashboard.
-- =========================================================

INSERT INTO customers (id, full_name, email, phone) VALUES
 (1, 'Aarav Sharma', 'aarav@example.com', '9000000001'),
 (2, 'Priya Nair', 'priya@example.com', '9000000002'),
 (3, 'Rahul Verma', 'rahul@example.com', '9000000003'),
 (4, 'Sneha Iyer', 'sneha@example.com', '9000000004');

INSERT INTO devices (customer_id, device_id) VALUES
 (1, 'dev-A1'),
 (2, 'dev-B1'),
 (3, 'dev-C1'),
 (4, 'dev-D1');

-- ---- Aarav: THE DEMO CUSTOMER ----
-- Normal UPI habit in Pune on known device, then a sudden large ATM
-- withdrawal in Mumbai on a brand-new device = the headline demo scenario.
INSERT INTO transactions (customer_id, amount, channel, location, device_id, beneficiary, transaction_time) VALUES
 (1, 450, 'UPI', 'Pune', 'dev-A1', 'Zomato', NOW() - INTERVAL 10 DAY),
 (1, 600, 'UPI', 'Pune', 'dev-A1', 'Zomato', NOW() - INTERVAL 8 DAY),
 (1, 500, 'UPI', 'Pune', 'dev-A1', 'BigBasket', NOW() - INTERVAL 6 DAY),
 (1, 700, 'UPI', 'Pune', 'dev-A1', 'Zomato', NOW() - INTERVAL 3 DAY),
 (1, 18000, 'ATM', 'Mumbai', 'dev-X9', 'ATM Cash Withdrawal', NOW() - INTERVAL 15 MINUTE);

-- ---- Priya: rapid-fire card charges (velocity + cross-channel burst demo) ----
INSERT INTO transactions (customer_id, amount, channel, location, device_id, beneficiary, transaction_time) VALUES
 (2, 1200, 'CARD', 'Mumbai', 'dev-B1', 'Amazon', NOW() - INTERVAL 9 DAY),
 (2, 900, 'CARD', 'Mumbai', 'dev-B1', 'Flipkart', NOW() - INTERVAL 5 DAY),
 (2, 15000, 'CARD', 'Mumbai', 'dev-Y1', 'Electronics Store', NOW() - INTERVAL 9 MINUTE),
 (2, 14500, 'UPI', 'Mumbai', 'dev-Y1', 'Electronics Store', NOW() - INTERVAL 7 MINUTE),
 (2, 16000, 'NETBANKING', 'Mumbai', 'dev-Y1', 'Electronics Store', NOW() - INTERVAL 5 MINUTE);

-- ---- Rahul: control customer, always normal, nothing should flag ----
INSERT INTO transactions (customer_id, amount, channel, location, device_id, beneficiary, transaction_time) VALUES
 (3, 2000, 'NETBANKING', 'Chennai', 'dev-C1', 'Rent Payment', NOW() - INTERVAL 12 DAY),
 (3, 1800, 'UPI', 'Chennai', 'dev-C1', 'Grocery Store', NOW() - INTERVAL 6 DAY),
 (3, 2100, 'NETBANKING', 'Chennai', 'dev-C1', 'Rent Payment', NOW() - INTERVAL 2 DAY);

-- ---- Sneha: normal spender, one moderate anomaly (for MEDIUM risk example) ----
INSERT INTO transactions (customer_id, amount, channel, location, device_id, beneficiary, transaction_time) VALUES
 (4, 1000, 'UPI', 'Hyderabad', 'dev-D1', 'Swiggy', NOW() - INTERVAL 7 DAY),
 (4, 1100, 'UPI', 'Hyderabad', 'dev-D1', 'Swiggy', NOW() - INTERVAL 4 DAY),
 (4, 4500, 'CARD', 'Hyderabad', 'dev-D1', 'Electronics Store', NOW() - INTERVAL 1 DAY);

-- ---------------------------------------------------------
-- Populate customer_baseline from each customer's normal history
-- (excludes the last ~1 hour of transactions, i.e. the "anomaly" ones)
-- ---------------------------------------------------------
INSERT INTO customer_baseline (customer_id, avg_amount, stddev_amount, common_channel, common_location, txn_count_30d)
SELECT
    customer_id,
    ROUND(AVG(amount), 2),
    ROUND(COALESCE(STDDEV(amount), 0), 2),
    (SELECT channel FROM transactions t2
       WHERE t2.customer_id = t1.customer_id AND t2.transaction_time < NOW() - INTERVAL 1 HOUR
       GROUP BY channel ORDER BY COUNT(*) DESC LIMIT 1),
    (SELECT location FROM transactions t3
       WHERE t3.customer_id = t1.customer_id AND t3.transaction_time < NOW() - INTERVAL 1 HOUR
       GROUP BY location ORDER BY COUNT(*) DESC LIMIT 1),
    COUNT(*)
FROM transactions t1
WHERE transaction_time < NOW() - INTERVAL 1 HOUR
GROUP BY customer_id;

