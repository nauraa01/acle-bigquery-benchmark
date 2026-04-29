# Data Dictionary — Oracle-to-BigQuery Benchmark Dataset

## Entity-Relationship Overview

```
members (1) ──────< transactions (N) >────── tenants (1)
```

All foreign keys are non-null. The `transactions` table is the fact table; `members` and `tenants` are dimension tables.

---

## Table: `transactions`

Primary fact table. ~250,000–300,000 rows in the benchmark dataset.

| Column | Type (Oracle) | Type (BigQuery) | Nullable | Description |
|---|---|---|---|---|
| `transaction_id` | `NUMBER(10)` | `INT64` | No | Surrogate primary key. Sequential integer. |
| `membership_id` | `NUMBER(10)` | `INT64` | No | FK → `members.membership_id`. |
| `tenant_id` | `NUMBER(6)` | `INT64` | No | FK → `tenants.tenant_id`. |
| `amount` | `NUMBER(12,2)` | `NUMERIC(12,2)` | No | Transaction value in IDR. Range: 5,000–50,000,000. Skewed right (most transactions < 500,000). |
| `transaction_date` | `DATE` | `DATE` | No | Date of transaction. Range: 2023-01-01 to 2025-12-31. |
| `status` | `VARCHAR2(20)` | `STRING` | No | One of: `COMPLETED`, `PENDING`, `CANCELLED`. ~85% COMPLETED. |
| `payment_method` | `VARCHAR2(30)` | `STRING` | No | One of: `CASH`, `DEBIT_CARD`, `CREDIT_CARD`, `QRIS`, `TRANSFER`. |

**Oracle partitioning:** RANGE on `transaction_date` by month (36 partitions for 2023–2025).  
**BigQuery partitioning:** DATE partition on `transaction_date`; CLUSTER BY `tenant_id`.

---

## Table: `members`

Dimension table. ~15,000–20,000 rows.

| Column | Type (Oracle) | Type (BigQuery) | Nullable | Description |
|---|---|---|---|---|
| `membership_id` | `NUMBER(10)` | `INT64` | No | PK. Matches FK in `transactions`. |
| `member_name` | `VARCHAR2(100)` | `STRING` | No | **Synthetic only** — anonymized in all outputs. |
| `tier` | `VARCHAR2(10)` | `STRING` | No | One of: `Bronze`, `Silver`, `Gold`, `Platinum`. Distribution: ~50% Bronze, ~30% Silver, ~15% Gold, ~5% Platinum. |
| `join_date` | `DATE` | `DATE` | No | Membership start date. Range: 2020-01-01 to 2025-06-01. |
| `email` | `VARCHAR2(200)` | `STRING` | Yes | **Not included in benchmark dataset** (PII). NULL in synthetic data. |

---

## Table: `tenants`

Dimension table. ~200–300 rows.

| Column | Type (Oracle) | Type (BigQuery) | Nullable | Description |
|---|---|---|---|---|
| `tenant_id` | `NUMBER(6)` | `INT64` | No | PK. |
| `tenant_name` | `VARCHAR2(100)` | `STRING` | No | Retail store name. Synthetic data uses `Tenant_001` ... `Tenant_NNN` format. |
| `category` | `VARCHAR2(50)` | `STRING` | Yes | Store category (e.g., `FOOD_BEVERAGE`, `FASHION`, `ELECTRONICS`). Not used in benchmark queries but present in schema. |

---

## Statistical Properties of Synthetic Dataset

The synthetic dataset is generated to match these empirically observed distributions from the real dataset:

| Property | Value |
|---|---|
| Total transaction rows | 275,000 (midpoint of 250K–300K range) |
| Transaction date range | 2023-01-01 to 2025-06-30 |
| Tenant count | 250 |
| Member count | 18,000 |
| Transaction volume per tenant | Log-normal (μ=6.5, σ=1.2) — skewed, top 10 tenants account for ~40% of volume |
| Amount distribution | Log-normal (μ=12.5, σ=1.5) in IDR |
| Tier ratio | Bronze:Silver:Gold:Platinum = 50:30:15:5 |
| Status ratio | COMPLETED:PENDING:CANCELLED = 85:10:5 |
| Payment method ratio | QRIS:DEBIT_CARD:CREDIT_CARD:CASH:TRANSFER = 35:25:20:15:5 |

---

## Notes on PII and Confidentiality

The original dataset is from a real Jakarta retail mall membership system. **No original data is included in this repository.** The synthetic dataset was generated using statistical parameters derived from the original, with all personally identifiable fields (member names, emails, phone numbers) excluded or replaced with synthetic values. The `tenant_name` values in the synthetic dataset do not correspond to real mall tenants.
