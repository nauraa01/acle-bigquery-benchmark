"""
run_oracle_benchmark.py
=======================
Executes all 16 benchmark queries against Oracle ADB,
30 independent trials each, with cache flushing between trials.

Output: logs/oracle_raw_results.csv

Usage:
    python run_oracle_benchmark.py \
        --config scripts/config_oracle_local.yaml \
        --output logs/

Requirements:
    pip install oracledb pyyaml pandas tqdm
"""

import argparse
import time
import csv
import os
import json
import yaml
import datetime
import oracledb
import pandas as pd
from tqdm import tqdm

# ── CLI ──────────────────────────────────────────────────────────────────────
parser = argparse.ArgumentParser()
parser.add_argument("--config",  default="scripts/config_oracle_local.yaml")
parser.add_argument("--output",  default="logs/")
parser.add_argument("--trials",  type=int, default=30)
parser.add_argument("--cooldown",type=int, default=10, help="Seconds between trials")
parser.add_argument("--queries", default="queries/oracle/")
args = parser.parse_args()

os.makedirs(args.output, exist_ok=True)

# ── Load config ───────────────────────────────────────────────────────────────
with open(args.config) as f:
    cfg = yaml.safe_load(f)

# ── Load queries ──────────────────────────────────────────────────────────────
query_files = sorted([
    f for f in os.listdir(args.queries)
    if f.startswith("Q") and f.endswith(".sql")
])

# If individual files exist, use them; otherwise fall back to ALL_QUERIES file
if len(query_files) >= 16:
    queries = {}
    for qf in query_files:
        qid = qf.split("_")[0]  # e.g., "Q01"
        with open(os.path.join(args.queries, qf)) as f:
            sql = f.read().strip()
            # Remove comment header lines
            sql_lines = [l for l in sql.split("\n") if not l.strip().startswith("--")]
            queries[qid] = " ".join(sql_lines).strip()
    print(f"Loaded {len(queries)} queries from individual files.")
else:
    print("Individual query files not found. Please create Q01_*.sql ... Q16_*.sql")
    print("Or run with --queries pointing to a folder with individual query files.")
    exit(1)

# ── Metadata ──────────────────────────────────────────────────────────────────
metadata = {
    "platform": "Oracle ADB",
    "region": cfg.get("region", "ap-jakarta-1"),
    "version": cfg.get("version", "Oracle 19c Autonomous"),
    "trials": args.trials,
    "cooldown_seconds": args.cooldown,
    "run_timestamp": datetime.datetime.utcnow().isoformat() + "Z",
    "queries": list(queries.keys()),
}

# ── Connect ───────────────────────────────────────────────────────────────────
print(f"Connecting to Oracle ADB at {cfg['host']}...")
connection = oracledb.connect(
    user=cfg["user"],
    password=cfg["password"],   # load from environment or vault in production
    dsn=cfg["dsn"],
)
print("Connected.")

# ── Benchmark ─────────────────────────────────────────────────────────────────
results = []

for qid, sql in queries.items():
    print(f"\n{'='*60}")
    print(f"Query {qid} — {args.trials} trials (+1 warm-up)")

    # Warm-up trial (not measured)
    cursor = connection.cursor()
    cursor.execute(sql)
    cursor.fetchall()
    cursor.close()
    print(f"  Warm-up complete.")

    # Measured trials
    for trial in tqdm(range(1, args.trials + 1), desc=f"  {qid}"):
        # Cache flush
        try:
            flush_cursor = connection.cursor()
            flush_cursor.execute("BEGIN DBMS_RESULT_CACHE.FLUSH; END;")
            flush_cursor.close()
        except Exception as e:
            print(f"  WARNING: Cache flush failed (may need DBA priv): {e}")

        # Execute and time
        t_start = time.perf_counter()
        cursor = connection.cursor()
        cursor.execute(sql)
        rows = cursor.fetchall()
        t_end = time.perf_counter()
        cursor.close()

        elapsed_s = t_end - t_start
        results.append({
            "query_id":    qid,
            "trial":       trial,
            "elapsed_s":   round(elapsed_s, 6),
            "elapsed_ms":  round(elapsed_s * 1000, 3),
            "row_count":   len(rows),
            "timestamp":   datetime.datetime.utcnow().isoformat() + "Z",
        })

        # Cooldown
        if trial < args.trials:
            time.sleep(args.cooldown)

# ── Save results ──────────────────────────────────────────────────────────────
output_csv = os.path.join(args.output, "oracle_raw_results.csv")
df = pd.DataFrame(results)
df.to_csv(output_csv, index=False)
print(f"\n✓ Results saved: {output_csv} ({len(df)} rows)")

output_meta = os.path.join(args.output, "oracle_metadata.json")
with open(output_meta, "w") as f:
    json.dump(metadata, f, indent=2)
print(f"✓ Metadata saved: {output_meta}")

# ── Quick summary ──────────────────────────────────────────────────────────────
print("\n── Per-query summary (elapsed_ms) ──────────────────────────────────────")
summary = df.groupby("query_id")["elapsed_ms"].agg(["mean", "std", "min", "max"])
summary.columns = ["mean_ms", "std_ms", "min_ms", "max_ms"]
summary = summary.round(3)
print(summary.to_string())

connection.close()
print("\nDone.")
