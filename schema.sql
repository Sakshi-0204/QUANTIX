-- =========================================================
-- CROSS-CHANNEL FRAUD DETECTION -- MySQL SCHEMA
-- Matches: Java Spring Boot backend + MySQL database
-- Run this in MySQL Workbench (or `mysql -u root -p < schema.sql`)
-- =========================================================

DROP TABLE IF EXISTS risk_scores;
DROP TABLE IF EXISTS transactions;
DROP TABLE IF EXISTS customer_baseline;
DROP TABLE IF EXISTS devices;
DROP TABLE IF EXISTS customers;

-- ---------------------------------------------------------
-- CUSTOMERS
-- ---------------------------------------------------------
CREATE TABLE customers (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE,
    phone VARCHAR(20),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------
-- DEVICES known/seen for each customer (for "new device" check)
-- ---------------------------------------------------------
CREATE TABLE devices (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    customer_id BIGINT NOT NULL,
    device_id VARCHAR(100) NOT NULL,
    first_seen TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_customer_device (customer_id, device_id),
    FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
);

-- ---------------------------------------------------------
-- TRANSACTIONS -- every payment event, any channel
-- ---------------------------------------------------------
CREATE TABLE transactions (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    customer_id BIGINT NOT NULL,
    amount DECIMAL(14,2) NOT NULL,
    channel ENUM('UPI','ATM','CARD','NETBANKING') NOT NULL,
    location VARCHAR(100),
    device_id VARCHAR(100),
    beneficiary VARCHAR(150),
    transaction_time DATETIME DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) DEFAULT 'COMPLETED',
    FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE,
    INDEX idx_customer_time (customer_id, transaction_time)
);

-- ---------------------------------------------------------
-- CUSTOMER_BASELINE -- "normal behavior" profile, used to detect deviation
-- ---------------------------------------------------------
CREATE TABLE customer_baseline (
    customer_id BIGINT PRIMARY KEY,
    avg_amount DECIMAL(14,2),
    stddev_amount DECIMAL(14,2),
    common_channel VARCHAR(20),
    common_location VARCHAR(100),
    txn_count_30d INT,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
);

-- ---------------------------------------------------------
-- RISK_SCORES -- output of the Java scoring engine, one row per transaction
-- ---------------------------------------------------------
CREATE TABLE risk_scores (
    id BIGINT AUTO_INCREMENT PRIMARY KEY,
    transaction_id BIGINT NOT NULL UNIQUE,
    customer_id BIGINT NOT NULL,
    score INT NOT NULL,
    risk_level ENUM('LOW','MEDIUM','HIGH','CRITICAL') NOT NULL,
    reasons JSON,                                    -- Java saves List<String> as JSON array
    ai_explanation TEXT,                              -- Gemini's human-readable explanation goes here
    recommended_action ENUM('ALLOW','MONITOR','MANUAL_REVIEW') NOT NULL,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE,
    FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE
);
