-- ============================================================
-- Q01 — Simple Aggregate (SA): Total completed transactions
-- Class: SA | Platform: Oracle ADB 19c
-- ============================================================
SELECT COUNT(*) AS total_transactions,
       SUM(amount) AS total_revenue,
       AVG(amount) AS avg_transaction_value
FROM transactions
WHERE status = 'COMPLETED';
