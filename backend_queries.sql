-- =========================================================
-- QUERIES FOR THE JAVA BACKEND TEAM
-- Give this whole file to whoever writes the Spring Boot risk
-- engine and the dashboard controller. Each query is labelled
-- with exactly which rule or dashboard widget it feeds.
-- =========================================================

-- ---------------------------------------------------------
-- A) SCORING ENGINE QUERIES
-- Java calls these (as JPA native queries or JDBC) for EVERY
-- transaction it scores, including "What-If Simulator" runs
-- (in that case, just don't insert into transactions -- run
-- these against the chosen customer_id with the hypothetical
-- amount/channel/location/device/beneficiary values instead).
-- ---------------------------------------------------------

-- A1. Get the customer's baseline (for "Amount deviation" +30 and "Channel deviation" +7)
SELECT avg_amount, stddev_amount, common_channel, common_location
FROM customer_baseline
WHERE customer_id = ?;

-- A2. Is this device known for this customer? (for "New device" +15)
SELECT COUNT(*) AS known_device_count
FROM devices
WHERE customer_id = ? AND device_id = ?;
-- if known_device_count = 0 -> NEW DEVICE -> add 15 points

-- A3. Has this beneficiary been paid before by this customer? (for "New beneficiary" +10)
SELECT COUNT(*) AS known_beneficiary_count
FROM transactions
WHERE customer_id = ? AND beneficiary = ?;
-- if known_beneficiary_count = 0 -> NEW BENEFICIARY -> add 10 points

-- A4. Is this location new/unusual for this customer? (part of "New location" +15)
-- compare the incoming location string against common_location from A1 in Java code
-- (no extra query needed beyond A1)

-- A5. Rapid transactions -- how many transactions in the last 15 minutes? (for "Rapid transactions" +15)
SELECT COUNT(*) AS recent_txn_count
FROM transactions
WHERE customer_id = ?
  AND transaction_time BETWEEN (NOW() - INTERVAL 15 MINUTE) AND NOW();
-- if recent_txn_count >= 3 -> add 15 points

-- A6. Cross-channel burst -- how many DIFFERENT channels used in the last 30 minutes? (for "Cross-channel burst" +15)
SELECT COUNT(DISTINCT channel) AS distinct_channels_used
FROM transactions
WHERE customer_id = ?
  AND transaction_time BETWEEN (NOW() - INTERVAL 30 MINUTE) AND NOW();
-- if distinct_channels_used >= 2 -> add 15 points

-- ---------------------------------------------------------
-- B) SAVING RESULTS (Java calls these after it calculates the score)
-- ---------------------------------------------------------

-- B1. Insert the real transaction (only for REAL transactions, not What-If simulations)
INSERT INTO transactions (customer_id, amount, channel, location, device_id, beneficiary)
VALUES (?, ?, ?, ?, ?, ?);
-- use the auto-generated id (transaction_id) for the next insert

-- B2. Save the risk score result
INSERT INTO risk_scores (transaction_id, customer_id, score, risk_level, reasons, ai_explanation, recommended_action)
VALUES (?, ?, ?, ?, ?, ?, ?);
-- reasons is a JSON array, e.g. '["Amount 6x higher than usual","New device","New location"]'

-- ---------------------------------------------------------
-- C) DASHBOARD QUERIES ("Fraud Dashboard" screen)
-- ---------------------------------------------------------

-- C1. Total transactions
SELECT COUNT(*) AS total_transactions FROM transactions;

-- C2. Suspicious transactions (Medium + High + Critical)
SELECT COUNT(*) AS suspicious_transactions
FROM risk_scores
WHERE risk_level IN ('MEDIUM','HIGH','CRITICAL');

-- C3. Critical transactions
SELECT COUNT(*) AS critical_transactions
FROM risk_scores
WHERE risk_level = 'CRITICAL';

-- C4. Average risk score
SELECT ROUND(AVG(score), 1) AS average_risk_score FROM risk_scores;

-- C5. Transaction feed (latest first, with risk info) -- powers the main table/feed
SELECT
    t.id AS transaction_id,
    c.full_name AS customer_name,
    t.amount,
    t.channel,
    t.location,
    t.device_id,
    t.beneficiary,
    t.transaction_time,
    r.score,
    r.risk_level,
    r.reasons,
    r.ai_explanation,
    r.recommended_action
FROM transactions t
JOIN customers c ON c.id = t.customer_id
LEFT JOIN risk_scores r ON r.transaction_id = t.id
ORDER BY t.transaction_time DESC
LIMIT 50;

-- C6. Risk level breakdown (for a pie/bar chart of Low/Medium/High/Critical)
SELECT risk_level, COUNT(*) AS count
FROM risk_scores
GROUP BY risk_level;

-- C7. Customer risk profiles (for the "customer risk profile" panel)
SELECT
    c.id AS customer_id,
    c.full_name,
    COUNT(r.id) AS total_scored_txns,
    ROUND(AVG(r.score), 1) AS avg_risk_score,
    SUM(CASE WHEN r.risk_level IN ('HIGH','CRITICAL') THEN 1 ELSE 0 END) AS high_risk_count,
    MAX(r.created_at) AS last_scored_at
FROM customers c
LEFT JOIN risk_scores r ON r.customer_id = c.id
GROUP BY c.id, c.full_name
ORDER BY avg_risk_score DESC;

-- ---------------------------------------------------------
-- D) BASELINE REFRESH (run this periodically, e.g. every time
-- new transactions are added in bulk, so "normal behavior"
-- stays up to date)
-- ---------------------------------------------------------
INSERT INTO customer_baseline (customer_id, avg_amount, stddev_amount, common_channel, common_location, txn_count_30d)
SELECT
    customer_id,
    ROUND(AVG(amount), 2),
    ROUND(COALESCE(STDDEV(amount), 0), 2),
    (SELECT channel FROM transactions t2
       WHERE t2.customer_id = t1.customer_id
       GROUP BY channel ORDER BY COUNT(*) DESC LIMIT 1),
    (SELECT location FROM transactions t3
       WHERE t3.customer_id = t1.customer_id
       GROUP BY location ORDER BY COUNT(*) DESC LIMIT 1),
    COUNT(*)
FROM transactions t1
GROUP BY customer_id
ON DUPLICATE KEY UPDATE
    avg_amount = VALUES(avg_amount),
    stddev_amount = VALUES(stddev_amount),
    common_channel = VALUES(common_channel),
    common_location = VALUES(common_location),
    txn_count_30d = VALUES(txn_count_30d);
