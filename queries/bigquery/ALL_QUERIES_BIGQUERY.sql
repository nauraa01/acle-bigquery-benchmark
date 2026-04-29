-- ============================================================
-- ALL BENCHMARK QUERIES — BigQuery Standard SQL Dialect
-- Platform: Google BigQuery On-Demand (asia-southeast2)
-- Project/Dataset: Replace `your_project.your_dataset` throughout.
-- Cache: Set useQueryCache=False in Job config (enforced by script).
-- ============================================================

-- ────────────────────────────────────────────────────────────
-- CLASS SA — Scalar Aggregation
-- ────────────────────────────────────────────────────────────

-- Q01 — Total completed transactions
SELECT COUNT(*) AS total_transactions,
       SUM(amount) AS total_revenue,
       AVG(amount) AS avg_transaction_value
FROM `your_project.your_dataset.transactions`
WHERE status = 'COMPLETED';

-- Q06 — Date Range Filter: Revenue in 6-month window
SELECT COUNT(*) AS txn_count,
       SUM(amount) AS period_revenue,
       AVG(amount) AS avg_amount
FROM `your_project.your_dataset.transactions`
WHERE transaction_date >= '2024-01-01'
  AND transaction_date <  '2024-07-01'
  AND status = 'COMPLETED';

-- Q07 — Payment Method breakdown
SELECT payment_method,
       COUNT(*)    AS txn_count,
       SUM(amount) AS total_revenue,
       AVG(amount) AS avg_amount,
       MIN(amount) AS min_amount,
       MAX(amount) AS max_amount
FROM `your_project.your_dataset.transactions`
WHERE status = 'COMPLETED'
GROUP BY payment_method
ORDER BY total_revenue DESC;

-- ────────────────────────────────────────────────────────────
-- CLASS JA — Join-Based Aggregation
-- ────────────────────────────────────────────────────────────

-- Q02 — Revenue per membership tier
SELECT m.tier,
       COUNT(t.transaction_id) AS txn_count,
       SUM(t.amount)           AS total_revenue,
       AVG(t.amount)           AS avg_revenue
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.members` m ON t.membership_id = m.membership_id
WHERE t.status = 'COMPLETED'
GROUP BY m.tier
ORDER BY total_revenue DESC;

-- Q04 — Monthly revenue by tier (2024)
SELECT FORMAT_DATE('%Y-%m', t.transaction_date) AS month,
       m.tier,
       SUM(t.amount) AS monthly_revenue,
       COUNT(*)      AS txn_count
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.members` m ON t.membership_id = m.membership_id
WHERE t.status = 'COMPLETED'
  AND t.transaction_date >= '2024-01-01'
  AND t.transaction_date <  '2025-01-01'
GROUP BY month, m.tier
ORDER BY month, monthly_revenue DESC;

-- Q05 — Top 10 tenants by revenue
SELECT tn.tenant_name,
       COUNT(t.transaction_id)     AS txn_count,
       SUM(t.amount)               AS total_revenue,
       ROUND(AVG(t.amount), 2)     AS avg_amount
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.tenants` tn ON t.tenant_id = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name
ORDER BY total_revenue DESC
LIMIT 10;

-- Q08 — Top tenant (simple single JOIN)
SELECT tn.tenant_id,
       tn.tenant_name,
       SUM(t.amount) AS total_revenue
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.tenants` tn ON t.tenant_id = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_id, tn.tenant_name
ORDER BY total_revenue DESC
LIMIT 1;

-- ────────────────────────────────────────────────────────────
-- CLASS MJ — Multi-Table Join
-- ────────────────────────────────────────────────────────────

-- Q03 — Revenue by tenant and membership tier
SELECT tn.tenant_name,
       m.tier,
       SUM(t.amount) AS total_revenue,
       COUNT(*)      AS txn_count
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.members` m  ON t.membership_id = m.membership_id
JOIN `your_project.your_dataset.tenants` tn ON t.tenant_id     = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name, m.tier
ORDER BY total_revenue DESC;

-- Q09 — Monthly revenue by tier and tenant (2024, top 5 tenants)
WITH top5_tenants AS (
    SELECT tenant_id
    FROM `your_project.your_dataset.transactions`
    WHERE status = 'COMPLETED'
    GROUP BY tenant_id
    ORDER BY SUM(amount) DESC
    LIMIT 5
)
SELECT FORMAT_DATE('%Y-%m', t.transaction_date) AS month,
       m.tier,
       tn.tenant_name,
       SUM(t.amount) AS monthly_revenue
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.members` m  ON t.membership_id = m.membership_id
JOIN `your_project.your_dataset.tenants` tn ON t.tenant_id     = tn.tenant_id
WHERE t.status = 'COMPLETED'
  AND t.transaction_date >= '2024-01-01'
  AND t.transaction_date <  '2025-01-01'
  AND t.tenant_id IN (SELECT tenant_id FROM top5_tenants)
GROUP BY month, m.tier, tn.tenant_name
ORDER BY month, monthly_revenue DESC;

-- Q10 — Top member per tenant (highest cumulative spend)
SELECT tn.tenant_name,
       m.membership_id,
       SUM(t.amount) AS member_spend
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.members` m  ON t.membership_id = m.membership_id
JOIN `your_project.your_dataset.tenants` tn ON t.tenant_id     = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name, m.membership_id
ORDER BY tn.tenant_name, member_spend DESC;

-- ────────────────────────────────────────────────────────────
-- CLASS SQ — Subquery
-- ────────────────────────────────────────────────────────────

-- Q11 — Transactions above average amount
SELECT transaction_id, membership_id, tenant_id, amount, transaction_date
FROM `your_project.your_dataset.transactions`
WHERE status = 'COMPLETED'
  AND amount > (
      SELECT AVG(amount)
      FROM `your_project.your_dataset.transactions`
      WHERE status = 'COMPLETED'
  )
ORDER BY amount DESC;

-- Q12 — Tenants that have at least one Gold-tier member transaction
SELECT DISTINCT tn.tenant_id, tn.tenant_name
FROM `your_project.your_dataset.tenants` tn
WHERE tn.tenant_id IN (
    SELECT DISTINCT t.tenant_id
    FROM `your_project.your_dataset.transactions` t
    JOIN `your_project.your_dataset.members` m ON t.membership_id = m.membership_id
    WHERE m.tier = 'Gold'
      AND t.status = 'COMPLETED'
)
ORDER BY tn.tenant_name;

-- Q13 — Members with no transactions in Jan 2025
-- NOTE: BigQuery rewrites NOT IN as anti-join internally. Q13 is among
-- the slowest BigQuery queries (mean 36.4 s) due to this anti-join overhead.
SELECT membership_id, member_name, tier
FROM `your_project.your_dataset.members`
WHERE membership_id NOT IN (
    SELECT DISTINCT membership_id
    FROM `your_project.your_dataset.transactions`
    WHERE transaction_date >= '2025-01-01'
      AND transaction_date <  '2025-02-01'
      AND status = 'COMPLETED'
)
ORDER BY membership_id;

-- ────────────────────────────────────────────────────────────
-- CLASS WF — Window Function
-- ────────────────────────────────────────────────────────────

-- Q14 — Revenue RANK per tenant
SELECT tn.tenant_name,
       SUM(t.amount) AS total_revenue,
       RANK() OVER (ORDER BY SUM(t.amount) DESC) AS revenue_rank
FROM `your_project.your_dataset.transactions` t
JOIN `your_project.your_dataset.tenants` tn ON t.tenant_id = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name
ORDER BY revenue_rank;

-- Q15 — Running total of revenue by transaction date
SELECT transaction_date,
       SUM(amount) AS daily_revenue,
       SUM(SUM(amount)) OVER (
           ORDER BY transaction_date
           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS running_total
FROM `your_project.your_dataset.transactions`
WHERE status = 'COMPLETED'
GROUP BY transaction_date
ORDER BY transaction_date;

-- Q16 — Payment method percentage of total revenue (window)
SELECT payment_method,
       SUM(amount) AS method_revenue,
       ROUND(
           SUM(amount) / SUM(SUM(amount)) OVER () * 100,
           2
       ) AS pct_of_total
FROM `your_project.your_dataset.transactions`
WHERE status = 'COMPLETED'
GROUP BY payment_method
ORDER BY method_revenue DESC;
