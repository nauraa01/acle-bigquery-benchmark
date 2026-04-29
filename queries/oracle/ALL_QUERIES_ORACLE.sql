-- ============================================================
-- ALL BENCHMARK QUERIES — Oracle ADB Dialect
-- Platform: Oracle 19c Autonomous Database (ap-jakarta-1)
-- Total: 16 queries across 5 classes (SA, JA, MJ, SQ, WF)
-- Cache flush before each trial:
--   EXEC DBMS_RESULT_CACHE.FLUSH;
--   ALTER SYSTEM FLUSH SHARED_POOL; (if privilege available)
-- ============================================================

-- ────────────────────────────────────────────────────────────
-- CLASS SA — Scalar Aggregation
-- ────────────────────────────────────────────────────────────

-- Q01 — Total completed transactions
SELECT COUNT(*) AS total_transactions,
       SUM(amount) AS total_revenue,
       AVG(amount) AS avg_transaction_value
FROM transactions
WHERE status = 'COMPLETED';

-- Q06 — Date Range Filter: Revenue in 6-month window
SELECT COUNT(*) AS txn_count,
       SUM(amount) AS period_revenue,
       AVG(amount) AS avg_amount
FROM transactions
WHERE transaction_date >= DATE '2024-01-01'
  AND transaction_date <  DATE '2024-07-01'
  AND status = 'COMPLETED';

-- Q07 — Payment Method breakdown
SELECT payment_method,
       COUNT(*)        AS txn_count,
       SUM(amount)     AS total_revenue,
       AVG(amount)     AS avg_amount,
       MIN(amount)     AS min_amount,
       MAX(amount)     AS max_amount
FROM transactions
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
FROM transactions t
JOIN members m ON t.membership_id = m.membership_id
WHERE t.status = 'COMPLETED'
GROUP BY m.tier
ORDER BY total_revenue DESC;

-- Q04 — Monthly revenue by tier (2024)
SELECT TO_CHAR(t.transaction_date, 'YYYY-MM') AS month,
       m.tier,
       SUM(t.amount)  AS monthly_revenue,
       COUNT(*)       AS txn_count
FROM transactions t
JOIN members m ON t.membership_id = m.membership_id
WHERE t.status = 'COMPLETED'
  AND t.transaction_date >= DATE '2024-01-01'
  AND t.transaction_date <  DATE '2025-01-01'
GROUP BY TO_CHAR(t.transaction_date, 'YYYY-MM'), m.tier
ORDER BY month, total_revenue DESC;

-- Q05 — Top 10 tenants by revenue
SELECT tn.tenant_name,
       COUNT(t.transaction_id) AS txn_count,
       SUM(t.amount)           AS total_revenue,
       ROUND(AVG(t.amount), 2) AS avg_amount
FROM transactions t
JOIN tenants tn ON t.tenant_id = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name
ORDER BY total_revenue DESC
FETCH FIRST 10 ROWS ONLY;

-- Q08 — Top tenant (simple single JOIN)
SELECT tn.tenant_id,
       tn.tenant_name,
       SUM(t.amount) AS total_revenue
FROM transactions t
JOIN tenants tn ON t.tenant_id = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_id, tn.tenant_name
ORDER BY total_revenue DESC
FETCH FIRST 1 ROW ONLY;

-- ────────────────────────────────────────────────────────────
-- CLASS MJ — Multi-Table Join
-- ────────────────────────────────────────────────────────────

-- Q03 — Revenue by tenant and membership tier
SELECT tn.tenant_name,
       m.tier,
       SUM(t.amount)  AS total_revenue,
       COUNT(*)       AS txn_count
FROM transactions t
JOIN members m  ON t.membership_id = m.membership_id
JOIN tenants tn ON t.tenant_id     = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name, m.tier
ORDER BY total_revenue DESC;

-- Q09 — Monthly revenue by tier and tenant (2024, top 5 tenants)
SELECT TO_CHAR(t.transaction_date, 'YYYY-MM') AS month,
       m.tier,
       tn.tenant_name,
       SUM(t.amount)  AS monthly_revenue
FROM transactions t
JOIN members m  ON t.membership_id = m.membership_id
JOIN tenants tn ON t.tenant_id     = tn.tenant_id
WHERE t.status = 'COMPLETED'
  AND t.transaction_date >= DATE '2024-01-01'
  AND t.transaction_date <  DATE '2025-01-01'
  AND tn.tenant_id IN (
      SELECT tenant_id FROM (
          SELECT tenant_id, SUM(amount) AS rev
          FROM transactions WHERE status = 'COMPLETED'
          GROUP BY tenant_id ORDER BY rev DESC
      ) WHERE ROWNUM <= 5
  )
GROUP BY TO_CHAR(t.transaction_date, 'YYYY-MM'), m.tier, tn.tenant_name
ORDER BY month, monthly_revenue DESC;

-- Q10 — Top member per tenant (highest cumulative spend)
SELECT tn.tenant_name,
       m.membership_id,
       SUM(t.amount) AS member_spend
FROM transactions t
JOIN members m  ON t.membership_id = m.membership_id
JOIN tenants tn ON t.tenant_id     = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name, m.membership_id
ORDER BY tn.tenant_name, member_spend DESC;

-- ────────────────────────────────────────────────────────────
-- CLASS SQ — Subquery
-- ────────────────────────────────────────────────────────────

-- Q11 — Transactions above average amount
SELECT transaction_id, membership_id, tenant_id, amount, transaction_date
FROM transactions
WHERE status = 'COMPLETED'
  AND amount > (
      SELECT AVG(amount) FROM transactions WHERE status = 'COMPLETED'
  )
ORDER BY amount DESC;

-- Q12 — Tenants that have at least one Gold-tier member transaction
SELECT DISTINCT tn.tenant_id, tn.tenant_name
FROM tenants tn
WHERE tn.tenant_id IN (
    SELECT DISTINCT t.tenant_id
    FROM transactions t
    JOIN members m ON t.membership_id = m.membership_id
    WHERE m.tier = 'Gold'
      AND t.status = 'COMPLETED'
)
ORDER BY tn.tenant_name;

-- Q13 — Members with no transactions in Jan 2025
SELECT membership_id, member_name, tier
FROM members
WHERE membership_id NOT IN (
    SELECT DISTINCT membership_id
    FROM transactions
    WHERE transaction_date >= DATE '2025-01-01'
      AND transaction_date <  DATE '2025-02-01'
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
FROM transactions t
JOIN tenants tn ON t.tenant_id = tn.tenant_id
WHERE t.status = 'COMPLETED'
GROUP BY tn.tenant_name
ORDER BY revenue_rank;

-- Q15 — Running total of revenue by transaction date
SELECT transaction_date,
       SUM(amount) AS daily_revenue,
       SUM(SUM(amount)) OVER (ORDER BY transaction_date
                              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_total
FROM transactions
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
FROM transactions
WHERE status = 'COMPLETED'
GROUP BY payment_method
ORDER BY method_revenue DESC;
