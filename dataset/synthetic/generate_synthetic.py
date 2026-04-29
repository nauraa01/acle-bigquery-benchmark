"""
generate_synthetic.py
=====================
Generates a synthetic dataset that statistically mirrors the real
Jakarta retail mall membership transaction dataset used in the benchmark.

Statistical properties preserved:
  - Transaction volume per tenant: log-normal (skewed, top 10 = ~40% volume)
  - Amount distribution: log-normal (IDR, right-skewed)
  - Tier ratios: Bronze 50%, Silver 30%, Gold 15%, Platinum 5%
  - Status ratios: COMPLETED 85%, PENDING 10%, CANCELLED 5%
  - Payment method ratios: QRIS 35%, DEBIT_CARD 25%, CREDIT_CARD 20%, CASH 15%, TRANSFER 5%
  - Date range: 2023-01-01 to 2025-06-30

Usage:
    python generate_synthetic.py --records 275000 --seed 42 --output ./synthetic/

Output files:
    transactions.csv   (~275K rows)
    members.csv        (~18K rows)
    tenants.csv        (~250 rows)
"""

import argparse
import os
import numpy as np
import pandas as pd
from datetime import date, timedelta

# ── CLI arguments ────────────────────────────────────────────────────────────
parser = argparse.ArgumentParser(description="Generate synthetic benchmark dataset")
parser.add_argument("--records", type=int,   default=275_000, help="Target transaction count")
parser.add_argument("--seed",    type=int,   default=42,      help="Random seed for reproducibility")
parser.add_argument("--output",  type=str,   default="./dataset/synthetic/", help="Output directory")
args = parser.parse_args()

rng = np.random.default_rng(args.seed)
os.makedirs(args.output, exist_ok=True)

print(f"Generating synthetic dataset: {args.records:,} transactions | seed={args.seed}")

# ── Constants ────────────────────────────────────────────────────────────────
N_TENANTS       = 250
N_MEMBERS       = 18_000
DATE_START      = date(2023, 1, 1)
DATE_END        = date(2025, 6, 30)
DATE_RANGE_DAYS = (DATE_END - DATE_START).days

TIER_CHOICES    = ["Bronze", "Silver", "Gold", "Platinum"]
TIER_PROBS      = [0.50,     0.30,    0.15,   0.05]

STATUS_CHOICES  = ["COMPLETED", "PENDING", "CANCELLED"]
STATUS_PROBS    = [0.85,        0.10,      0.05]

PAYMENT_CHOICES = ["QRIS",  "DEBIT_CARD", "CREDIT_CARD", "CASH",  "TRANSFER"]
PAYMENT_PROBS   = [0.35,    0.25,         0.20,           0.15,    0.05]

CATEGORIES      = ["FOOD_BEVERAGE", "FASHION", "ELECTRONICS", "BEAUTY", "SERVICES",
                   "SPORTS", "TOYS", "BOOKS", "HOME", "OTHER"]

# ── Tenants ───────────────────────────────────────────────────────────────────
tenant_ids   = list(range(1, N_TENANTS + 1))
tenant_names = [f"Tenant_{i:03d}" for i in tenant_ids]
tenant_cats  = rng.choice(CATEGORIES, size=N_TENANTS).tolist()

tenants_df = pd.DataFrame({
    "tenant_id":   tenant_ids,
    "tenant_name": tenant_names,
    "category":    tenant_cats,
})
tenants_path = os.path.join(args.output, "tenants.csv")
tenants_df.to_csv(tenants_path, index=False)
print(f"  ✓ tenants.csv ({len(tenants_df):,} rows) → {tenants_path}")

# ── Members ───────────────────────────────────────────────────────────────────
member_ids   = list(range(1, N_MEMBERS + 1))
member_tiers = rng.choice(TIER_CHOICES, size=N_MEMBERS, p=TIER_PROBS).tolist()

join_days    = rng.integers(0, (date(2025, 6, 1) - date(2020, 1, 1)).days, size=N_MEMBERS)
join_dates   = [(date(2020, 1, 1) + timedelta(days=int(d))).isoformat() for d in join_days]

members_df = pd.DataFrame({
    "membership_id": member_ids,
    "member_name":   [f"Member_{i:05d}" for i in member_ids],  # anonymized
    "tier":          member_tiers,
    "join_date":     join_dates,
    "email":         [""] * N_MEMBERS,  # PII excluded
})
members_path = os.path.join(args.output, "members.csv")
members_df.to_csv(members_path, index=False)
print(f"  ✓ members.csv ({len(members_df):,} rows) → {members_path}")

# ── Transaction volume per tenant (log-normal, skewed) ───────────────────────
raw_weights = rng.lognormal(mean=6.5, sigma=1.2, size=N_TENANTS)
tenant_probs = raw_weights / raw_weights.sum()

# ── Transactions ──────────────────────────────────────────────────────────────
n = args.records

# Assign transactions to tenants (skewed distribution)
t_tenant_ids = rng.choice(tenant_ids, size=n, p=tenant_probs).tolist()

# Assign to members (uniform — real membership access is roughly uniform)
t_member_ids = rng.choice(member_ids, size=n).tolist()

# Amount: log-normal in IDR (mean ~30,000 IDR after exp)
raw_amounts  = np.exp(rng.normal(loc=10.3, scale=1.5, size=n))
raw_amounts  = np.clip(raw_amounts, 5_000, 50_000_000)
t_amounts    = np.round(raw_amounts, 2).tolist()

# Date: uniform across range (seasonality not modelled — conservative for benchmark)
t_days       = rng.integers(0, DATE_RANGE_DAYS, size=n)
t_dates      = [(DATE_START + timedelta(days=int(d))).isoformat() for d in t_days]

# Status and payment
t_statuses   = rng.choice(STATUS_CHOICES,  size=n, p=STATUS_PROBS).tolist()
t_payments   = rng.choice(PAYMENT_CHOICES, size=n, p=PAYMENT_PROBS).tolist()

transactions_df = pd.DataFrame({
    "transaction_id":   range(1, n + 1),
    "membership_id":    t_member_ids,
    "tenant_id":        t_tenant_ids,
    "amount":           t_amounts,
    "transaction_date": t_dates,
    "status":           t_statuses,
    "payment_method":   t_payments,
})

# Sort by date (matches Oracle partition order; improves BigQuery load efficiency)
transactions_df.sort_values("transaction_date", inplace=True)
transactions_df.reset_index(drop=True, inplace=True)
transactions_df["transaction_id"] = range(1, n + 1)  # reassign sequential IDs after sort

transactions_path = os.path.join(args.output, "transactions.csv")
transactions_df.to_csv(transactions_path, index=False)
print(f"  ✓ transactions.csv ({len(transactions_df):,} rows) → {transactions_path}")

# ── Validation summary ────────────────────────────────────────────────────────
print("\n── Validation ──────────────────────────────────────────────────────────")
print(f"  Rows:          {len(transactions_df):,}")
print(f"  Date range:    {transactions_df.transaction_date.min()} → {transactions_df.transaction_date.max()}")
print(f"  Amount range:  {transactions_df.amount.min():,.2f} – {transactions_df.amount.max():,.2f} IDR")
print(f"  Amount median: {transactions_df.amount.median():,.2f} IDR")
print(f"\n  Tier distribution:")
print(members_df.tier.value_counts(normalize=True).mul(100).round(1).to_string())
print(f"\n  Status distribution:")
print(transactions_df.status.value_counts(normalize=True).mul(100).round(1).to_string())
print(f"\n  Payment method distribution:")
print(transactions_df.payment_method.value_counts(normalize=True).mul(100).round(1).to_string())
top10_vol = (transactions_df.groupby("tenant_id").size()
             .sort_values(ascending=False)
             .head(10).sum() / n * 100)
print(f"\n  Top-10 tenant volume share: {top10_vol:.1f}% (target: ~40%)")
print("\nDone. Load transactions.csv, members.csv, tenants.csv into Oracle and BigQuery.")
