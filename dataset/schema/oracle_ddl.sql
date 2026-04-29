-- ============================================================
-- Oracle ADB DDL — Oracle-to-BigQuery Benchmark
-- Platform: Oracle Autonomous Database 19c (ap-jakarta-1)
-- ============================================================

-- Drop existing tables (order matters for FK constraints)
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE transactions PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE members PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE tenants PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- ============================================================
-- Table: tenants (dimension)
-- ============================================================
CREATE TABLE tenants (
    tenant_id   NUMBER(6)       NOT NULL,
    tenant_name VARCHAR2(100)   NOT NULL,
    category    VARCHAR2(50),
    CONSTRAINT pk_tenants PRIMARY KEY (tenant_id)
);

-- ============================================================
-- Table: members (dimension)
-- ============================================================
CREATE TABLE members (
    membership_id NUMBER(10)      NOT NULL,
    member_name   VARCHAR2(100)   NOT NULL,
    tier          VARCHAR2(10)    NOT NULL
                  CONSTRAINT chk_tier CHECK (tier IN ('Bronze','Silver','Gold','Platinum')),
    join_date     DATE            NOT NULL,
    email         VARCHAR2(200),
    CONSTRAINT pk_members PRIMARY KEY (membership_id)
);

-- ============================================================
-- Table: transactions (fact, range-partitioned by month)
-- ============================================================
CREATE TABLE transactions (
    transaction_id  NUMBER(10)      NOT NULL,
    membership_id   NUMBER(10)      NOT NULL,
    tenant_id       NUMBER(6)       NOT NULL,
    amount          NUMBER(12,2)    NOT NULL,
    transaction_date DATE           NOT NULL,
    status          VARCHAR2(20)    NOT NULL
                    CONSTRAINT chk_status CHECK (status IN ('COMPLETED','PENDING','CANCELLED')),
    payment_method  VARCHAR2(30)    NOT NULL
                    CONSTRAINT chk_payment CHECK (payment_method IN ('CASH','DEBIT_CARD','CREDIT_CARD','QRIS','TRANSFER')),
    CONSTRAINT pk_transactions PRIMARY KEY (transaction_id),
    CONSTRAINT fk_trans_member  FOREIGN KEY (membership_id) REFERENCES members(membership_id),
    CONSTRAINT fk_trans_tenant  FOREIGN KEY (tenant_id)     REFERENCES tenants(tenant_id)
)
PARTITION BY RANGE (transaction_date) INTERVAL (NUMTOYMINTERVAL(1, 'MONTH'))
(
    -- Seed partition — Oracle creates monthly interval partitions automatically beyond this
    PARTITION p_2023_01 VALUES LESS THAN (DATE '2023-02-01')
);

-- ============================================================
-- Indexes
-- ============================================================
-- Benchmark queries heavily filter on transaction_date (already handled by partition pruning)
-- and join on membership_id / tenant_id
CREATE INDEX idx_trans_member  ON transactions(membership_id)  LOCAL;
CREATE INDEX idx_trans_tenant  ON transactions(tenant_id)      LOCAL;
CREATE INDEX idx_trans_status  ON transactions(status)         LOCAL;
CREATE INDEX idx_trans_payment ON transactions(payment_method) LOCAL;

-- ============================================================
-- Gather statistics (required after bulk load)
-- ============================================================
-- Run after loading data:
-- EXEC DBMS_STATS.GATHER_TABLE_STATS('YOUR_SCHEMA', 'TRANSACTIONS', CASCADE => TRUE);
-- EXEC DBMS_STATS.GATHER_TABLE_STATS('YOUR_SCHEMA', 'MEMBERS',      CASCADE => TRUE);
-- EXEC DBMS_STATS.GATHER_TABLE_STATS('YOUR_SCHEMA', 'TENANTS',      CASCADE => TRUE);

-- ============================================================
-- Cache flush procedure (used before each benchmark trial)
-- ============================================================
-- Run before each measured trial to ensure cold-cache conditions:
-- EXEC DBMS_SHARED_POOL.PURGE('', 'C');   -- flush shared pool (requires DBA privilege on standard; ADB uses workaround below)
-- EXEC DBMS_RESULT_CACHE.FLUSH;           -- flush result cache
--
-- NOTE: On Oracle ADB Free Tier, DBMS_SHARED_POOL.PURGE may require
-- elevated privileges. Use the following sequence instead:
--   ALTER SYSTEM FLUSH SHARED_POOL;
--   ALTER SYSTEM FLUSH BUFFER_CACHE;
-- (Available on ADB via the OCI Console "Flush Cache" action if SQL commands are restricted)
