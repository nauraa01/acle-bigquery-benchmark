"""
run_bigquery_benchmark.py
=========================
Executes all 16 benchmark queries against Google BigQuery,
30 independent trials each, with useQueryCache=False enforced.

Execution time is captured from the BigQuery Jobs API
(job.ended - job.started), NOT client-side wall clock,
to match the measurement approach described in the paper.

Output: logs/bigquery_raw_results.csv

Usage:
    python run_bigquery_benchmark.py \
        --config scripts/config_bigquery_local.yaml \
        --output logs/

Requirements:
    pip install google-cloud-bigquery pyyaml pandas tqdm
    gcloud auth application-default login   (or set GOOGLE_APPLICATION_CREDENTIALS)
"""

import argparse
import time
import os
import json
import yaml
import datetime
import pandas as pd
from tqdm import tqdm
from google.cloud import bigquery

# ── CLI ──────────────────────────────────────────────────────────────────────
parser = argparse.ArgumentParser()
parser.add_argument("--config",  default="scripts/config_bigquery_local.yaml")
parser.add_argument("--output",  default="logs/")
parser.add_argument("--trials",  type=int, default=30)
parser.add_argument("--cooldown",type=int, default=5, help="Seconds between trials")
parser.add_argument("--queries", default="queries/bigquery/")
args = parser.parse_args()

os.makedirs(args.output, exist_ok=True)

# ── Load config ───────────────────────────────────────────────────────────────
with open(args.config) as f:
    cfg = yaml.safe_load(f)

PROJECT   = cfg["project"]
DATASET   = cfg["dataset"]
LOCATION  = cfg.get("location", "asia-southeast2")

# ── Load queries ──────────────────────────────────────────────────────────────
query_files = sorted([
    f for f in os.listdir(args.queries)
    if f.startswith("Q") and f.endswith(".sql")
])

if len(query_files) < 16:
    print("Individual query files not found. Please create Q01_*.sql ... Q16_*.sql")
    exit(1)

queries = {}
for qf in query_files:
    qid = qf.split("_")[0]
    with open(os.path.join(args.queries, qf)) as f:
        sql = f.read().strip()
        # Replace placeholder project/dataset
        sql = sql.replace("your_project", PROJECT).replace("your_dataset", DATASET)
        # Remove comment-only lines
        sql_lines = [l for l in sql.split("\n") if not l.strip().startswith("--")]
        queries[qid] = " ".join(sql_lines).strip()

print(f"Loaded {len(queries)} queries.")

# ── Metadata ──────────────────────────────────────────────────────────────────
metadata = {
    "platform": "Google BigQuery",
    "project": PROJECT,
    "dataset": DATASET,
    "location": LOCATION,
    "billing_model": "On-Demand (no slot reservation)",
    "use_query_cache": False,
    "trials": args.trials,
    "cooldown_seconds": args.cooldown,
    "run_timestamp": datetime.datetime.utcnow().isoformat() + "Z",
    "queries": list(queries.keys()),
    "timing_source": "BigQuery Jobs API (job.ended - job.started)",
}

# ── BigQuery client ───────────────────────────────────────────────────────────
client = bigquery.Client(project=PROJECT, location=LOCATION)
print(f"BigQuery client initialized. Project={PROJECT}, Location={LOCATION}")

# ── Job config: disable cache ──────────────────────────────────────────────────
job_config = bigquery.QueryJobConfig(
    use_query_cache=False,          # CRITICAL: disables server-side result cache
    use_legacy_sql=False,           # Standard SQL
)

# ── Benchmark ─────────────────────────────────────────────────────────────────
results = []

for qid, sql in queries.items():
    print(f"\n{'='*60}")
    print(f"Query {qid} — {args.trials} trials (+1 warm-up)")

    # Warm-up (not measured) — eliminates first-call compilation overhead
    warmup_job = client.query(sql, job_config=job_config)
    list(warmup_job.result())  # wait for completion
    print(f"  Warm-up job: {warmup_job.job_id}")

    # Measured trials
    for trial in tqdm(range(1, args.trials + 1), desc=f"  {qid}"):
        job = client.query(sql, job_config=job_config)
        rows = list(job.result())   # blocks until complete

        # Use BigQuery Jobs API timestamps for elapsed time
        # This matches the measurement approach in the paper (server-side only)
        job.reload()  # refresh to get final statistics
        started = job.started   # datetime
        ended   = job.ended     # datetime

        if started and ended:
            elapsed_s = (ended - started).total_seconds()
            timing_source = "jobs_api"
        else:
            # Fallback: should not normally occur
            elapsed_s = float("nan")
            timing_source = "unavailable"

        results.append({
            "query_id":       qid,
            "trial":          trial,
            "elapsed_s":      round(elapsed_s, 3),
            "elapsed_ms":     round(elapsed_s * 1000, 1),
            "bytes_processed":job.total_bytes_processed,
            "bytes_billed":   job.total_bytes_billed,
            "job_id":         job.job_id,
            "row_count":      len(rows),
            "timing_source":  timing_source,
            "timestamp":      datetime.datetime.utcnow().isoformat() + "Z",
        })

        if trial < args.trials:
            time.sleep(args.cooldown)

# ── Save results ──────────────────────────────────────────────────────────────
output_csv = os.path.join(args.output, "bigquery_raw_results.csv")
df = pd.DataFrame(results)
df.to_csv(output_csv, index=False)
print(f"\n✓ Results saved: {output_csv} ({len(df)} rows)")

output_meta = os.path.join(args.output, "bigquery_metadata.json")
with open(output_meta, "w") as f:
    json.dump(metadata, f, indent=2)
print(f"✓ Metadata saved: {output_meta}")

# ── Quick summary ──────────────────────────────────────────────────────────────
print("\n── Per-query summary (elapsed_s) ────────────────────────────────────────")
summary = df.groupby("query_id")["elapsed_s"].agg(["mean", "std", "min", "max"])
summary.columns = ["mean_s", "std_s", "min_s", "max_s"]
summary = summary.round(3)
print(summary.to_string())

avg_gb = df["bytes_processed"].mean() / 1e9
print(f"\nAvg bytes processed per query: {avg_gb:.2f} GB")

print("\nDone.")
