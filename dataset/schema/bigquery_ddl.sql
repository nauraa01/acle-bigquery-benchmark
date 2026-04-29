-- ============================================================
-- BigQuery DDL — Oracle-to-BigQuery Benchmark
-- Platform: Google BigQuery Sandbox / On-Demand (asia-southeast2)
-- Replace `your_project.your_dataset` with your actual project and dataset IDs.
-- ============================================================

-- ============================================================
-- Table: tenants (dimension)
-- ============================================================
CREATE OR REPLACE TABLE `your_project.your_dataset.tenants` (
    tenant_id   INT64       NOT NULL,
    tenant_name STRING      NOT NULL,
    category    STRING
)
OPTIONS (
    description = 'Retail mall tenant dimension table'
);

-- ============================================================
-- Table: members (dimension)
-- ============================================================
CREATE OR REPLACE TABLE `your_project.your_dataset.members` (
    membership_id INT64   NOT NULL,
    member_name   STRING  NOT NULL,
    tier          STRING  NOT NULL,  -- Bronze | Silver | Gold | Platinum
    join_date     DATE    NOT NULL,
    email         STRING             -- NULL in benchmark dataset (PII excluded)
)
OPTIONS (
    description = 'Retail mall membership dimension table'
);

-- ============================================================
-- Table: transactions (fact, date-partitioned + tenant clustered)
-- ============================================================
CREATE OR REPLACE TABLE `your_project.your_dataset.transactions` (
    transaction_id   INT64       NOT NULL,
    membership_id    INT64       NOT NULL,
    tenant_id        INT64       NOT NULL,
    amount           NUMERIC     NOT NULL,
    transaction_date DATE        NOT NULL,
    status           STRING      NOT NULL,  -- COMPLETED | PENDING | CANCELLED
    payment_method   STRING      NOT NULL   -- CASH | DEBIT_CARD | CREDIT_CARD | QRIS | TRANSFER
)
PARTITION BY transaction_date
CLUSTER BY tenant_id
OPTIONS (
    description        = 'Retail mall membership transaction fact table. Partitioned by transaction_date (DATE), clustered by tenant_id.',
    require_partition_filter = FALSE
);

-- ============================================================
-- Load data (after generating synthetic dataset)
-- ============================================================
-- Option A: Load from CSV in GCS
--   bq load --source_format=CSV --skip_leading_rows=1 \
--       your_project:your_dataset.transactions \
--       gs://your-bucket/transactions.csv \
--       transaction_id:INTEGER,membership_id:INTEGER,tenant_id:INTEGER,amount:NUMERIC,transaction_date:DATE,status:STRING,payment_method:STRING

-- Option B: Load from local CSV
--   bq load --source_format=CSV --skip_leading_rows=1 \
--       your_project:your_dataset.transactions \
--       ./dataset/synthetic/transactions.csv

-- ============================================================
-- Verify load
-- ============================================================
-- SELECT COUNT(*) AS total_rows FROM `your_project.your_dataset.transactions`;
-- SELECT MIN(transaction_date), MAX(transaction_date) FROM `your_project.your_dataset.transactions`;

-- ============================================================
-- Cache configuration note
-- ============================================================
-- In all benchmark queries, useQueryCache must be set to false in the
-- BigQuery Job configuration. This is enforced in the Python automation
-- script (scripts/run_bigquery_benchmark.py) via:
--   job_config.use_query_cache = False
-- Do NOT run benchmark queries through the BigQuery Console without
-- first disabling "Use Cached Results" in Query Settings.
