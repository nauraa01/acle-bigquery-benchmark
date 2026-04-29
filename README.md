# Oracle-to-BigQuery Migration Benchmark
## A Controlled Benchmark on Latency, Cost-Efficiency, and Architectural Thresholds for Retail Mall Membership Systems in Jakarta

[![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.XXXXXXX.svg)](https://doi.org/10.5281/zenodo.XXXXXXX)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

> **Paper:** Oracle-to-BigQuery Migration Decision Framework: A Controlled Benchmark on Latency, Cost-Efficiency, and Architectural Thresholds for Retail Mall Membership Systems in Jakarta  
> **Venue:** IEEE [Conference/Journal Name]  
> **Status:** Under Review / Published

---

## Repository Structure

```
oracle-bigquery-benchmark/
├── README.md                    ← This file
├── dataset/
│   ├── schema/
│   │   ├── oracle_ddl.sql       ← Oracle ADB table definitions + partitioning
│   │   ├── bigquery_ddl.sql     ← BigQuery table definitions + clustering
│   │   └── data_dictionary.md   ← Column-level documentation + ERD description
│   └── synthetic/
│       ├── generate_synthetic.py  ← Script to reproduce synthetic dataset
│       └── synthetic_sample.csv   ← 1,000-row sample (full 300K via script)
├── queries/
│   ├── oracle/                  ← Oracle SQL dialect (Q1–Q16)
│   │   ├── Q01_simple_aggregate.sql
│   │   ├── Q02_revenue_per_tier.sql
│   │   └── ... (all 16 queries)
│   └── bigquery/                ← BigQuery Standard SQL dialect (Q1–Q16)
│       ├── Q01_simple_aggregate.sql
│       ├── Q02_revenue_per_tier.sql
│       └── ... (all 16 queries)
├── scripts/
│   ├── run_oracle_benchmark.py  ← Automated 30-trial Oracle execution
│   ├── run_bigquery_benchmark.py← Automated 30-trial BigQuery execution
│   ├── config_oracle.yaml       ← Oracle connection config (no credentials)
│   └── config_bigquery.yaml     ← BigQuery project/dataset config
├── logs/
│   ├── oracle_raw_results.csv   ← 480 raw execution times (16 queries × 30 trials)
│   ├── bigquery_raw_results.csv ← 480 raw execution times (16 queries × 30 trials)
│   └── execution_metadata.json  ← Timestamps, region, engine version
└── analysis/
    ├── statistical_analysis.ipynb  ← Welch t-test, Holm-Bonferroni, Cohen's d
    ├── nhat_model.ipynb            ← N-hat threshold model + sensitivity analysis
    └── figures/                    ← All paper figures (high-res PNG + source)
```

---

## Experimental Setup

| Parameter | Oracle ADB | Google BigQuery |
|---|---|---|
| Version | Oracle 19c (Autonomous) | On-Demand Serverless |
| Region | ap-jakarta-1 (Jakarta) | asia-southeast2 (Jakarta) |
| Compute | 1 OCPU, 20 GB storage | Platform-managed (elastic) |
| Cache Handling | `DBMS_SHARED_POOL.PURGE` + `DBMS_RESULT_CACHE.FLUSH` | `useQueryCache: false` |
| Trials per Query | 30 independent trials | 30 independent trials |
| Warm-up | 1 unmeasured warm-up run | 1 unmeasured warm-up run |
| Cooldown | 10 seconds between trials | 5 seconds between trials |

**Total executions:** 960 (16 queries × 30 trials × 2 platforms)

---

## How to Reproduce

### 1. Prerequisites

```bash
pip install oracledb google-cloud-bigquery pandas scipy matplotlib seaborn jupyter
```

### 2. Configure Credentials

```bash
# Copy config templates and fill in your credentials
cp scripts/config_oracle.yaml scripts/config_oracle_local.yaml
cp scripts/config_bigquery.yaml scripts/config_bigquery_local.yaml
# Edit the _local.yaml files — these are gitignored
```

### 3. Generate Synthetic Dataset

```bash
python dataset/synthetic/generate_synthetic.py --records 300000 --seed 42
```

### 4. Load Data

```bash
# Oracle: run DDL then load
sqlplus user/pass@host < dataset/schema/oracle_ddl.sql

# BigQuery: run DDL then load
bq query < dataset/schema/bigquery_ddl.sql
bq load --source_format=CSV your_dataset.transactions dataset/synthetic/transactions.csv
```

### 5. Run Benchmark

```bash
# Oracle (takes ~15 min for 480 trials)
python scripts/run_oracle_benchmark.py --config scripts/config_oracle_local.yaml --output logs/

# BigQuery (takes ~4-6 hours for 480 trials due to 25-37s per query)
python scripts/run_bigquery_benchmark.py --config scripts/config_bigquery_local.yaml --output logs/
```

### 6. Reproduce Statistical Analysis

```bash
jupyter notebook analysis/statistical_analysis.ipynb
```

---

## Dataset

The original dataset is from a retail mall membership management system in Jakarta and is not publicly available due to confidentiality. A **synthetic dataset** with statistically equivalent properties (same schema, skewed tenant distribution, tier ratios, and transaction volume) is provided via the generation script.

**Schema overview:**
- `transactions`: ~300,000 rows — transaction_id, membership_id, tenant_id, amount, transaction_date, status, payment_method
- `members`: tier classification (Bronze/Silver/Gold/Platinum)
- `tenants`: tenant_id, tenant_name

See [`dataset/data_dictionary.md`](dataset/schema/data_dictionary.md) for full column documentation.

---

## Query Taxonomy

| Class | Queries | Description |
|---|---|---|
| SA — Scalar Aggregation | Q1, Q6, Q7 | Single-table aggregations, date filters |
| JA — Join-Based Aggregation | Q2, Q4, Q5, Q8 | Multi-table joins with GROUP BY |
| MJ — Multi-Table Join | Q3, Q9, Q10 | Three-way joins across all tables |
| SQ — Subquery | Q11, Q12, Q13 | Correlated and non-correlated subqueries |
| WF — Window Function | Q14, Q15, Q16 | RANK(), running totals, percentage partitions |

---

## Key Results

Oracle delivered 244×–1,255× lower mean latency across all 16 scenarios (all p < 0.001 after Holm-Bonferroni correction, Cohen's d: 3.12–12.80). The dominant driver is BigQuery's Dremel control-plane initialization overhead (α = 16–25 s), not data-processing throughput. The estimated N-hat crossover threshold is 10^7–10^8 records.

See the paper for full results and the decision framework (Table VI).

---

## Citation

```bibtex
@inproceedings{authorname2025oracle,
  title     = {Oracle-to-BigQuery Migration Decision Framework: A Controlled Benchmark on Latency, Cost-Efficiency, and Architectural Thresholds for Retail Mall Membership Systems in Jakarta},
  author    = {[Author Name(s)]},
  booktitle = {[Conference/Journal Name]},
  year      = {2025},
  doi       = {10.XXXX/XXXXX}
}
```

---

## License

Code and scripts: [MIT License](LICENSE)  
Dataset (synthetic): [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)  
Original dataset: Confidential — not included
