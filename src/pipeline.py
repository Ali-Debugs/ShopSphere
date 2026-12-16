import argparse
import logging
import os
import uuid
from datetime import datetime, timezone
from pathlib import Path

import psycopg2
from dotenv import load_dotenv

from src.ingestion.load_raw import SOURCES, ingest_batch
from src.quality.run_checks import load_checks, run_checks, save_results


ROOT = Path(__file__).resolve().parents[1]
DDL = ROOT / "sql/ddl"


def check_batches(cur, run_id, batch):
    # A previous failed invocation may have committed only some files.
    # Require one complete successful file set per loaded batch, including
    # the current invocation for the requested batch.
    cur.execute("""
        SELECT batch_id, run_id, step, rows_read
        FROM audit.pipeline_runs WHERE status = 'success' AND step LIKE 'ingest:%'
    """)
    runs = {}
    for batch_id, previous_run, step, rows in cur.fetchall():
        runs.setdefault((batch_id, str(previous_run)), {})[step] = rows

    counts = {batch: {}, "batch_01": {}}
    for filename, table in SOURCES.items():
        # Table names come exclusively from the loader's constant mapping.
        cur.execute(f"SELECT _batch_id, count(*) FROM raw.{table} GROUP BY _batch_id")
        for batch_id, rows in cur.fetchall():
            counts.setdefault(batch_id, {})[f"ingest:{filename}"] = rows
    for batch_id, files in counts.items():
        if len(files) != len(SOURCES) or not any(
            source_batch == batch_id and (batch_id != batch or previous_run == run_id)
            and recorded == files
            for (source_batch, previous_run), recorded in runs.items()
        ):
            raise ValueError("Incomplete raw batch")
    return sum(sum(files.values()) for files in counts.values())


def execute_pipeline(conn, run_id, batch, raw_dir):
    checks = load_checks()
    results = {}
    steps = {}
    with conn, conn.cursor() as cur:
        cur.execute("""
            INSERT INTO audit.pipeline_runs (run_id, batch_id, step, status)
            VALUES (%s, %s, 'pipeline', 'running')
        """, (run_id, batch))

    def start(name, rows_read=0):
        steps[name] = [datetime.now(timezone.utc), None, rows_read, 0, 0]

    def finish(name, written=0, rejected=0):
        steps[name][1] = datetime.now(timezone.utc)
        steps[name][3:] = [written, rejected]

    def audit(cur, error=None):
        status = "failed" if error else "success"
        for name, (started, ended, read, written, rejected) in steps.items():
            # Completed work is rolled back too when publication fails.
            reason = "RolledBack" if error and ended else error
            cur.execute("""
                INSERT INTO audit.pipeline_runs
                    (run_id, batch_id, step, started_at, finished_at, rows_read,
                     rows_written, rows_rejected, status, error_type)
                VALUES (%s, %s, %s, %s, COALESCE(%s, clock_timestamp()), %s, %s, %s, %s, %s)
            """, (run_id, batch, name, started, ended, read,
                  0 if error else written, rejected, status, reason))
        save_results(cur, run_id, checks, results)
        cur.execute("""
            UPDATE audit.pipeline_runs SET finished_at = clock_timestamp(), status = %s,
                error_type = %s, rows_read = %s, rows_written = %s, rows_rejected = %s
            WHERE run_id = %s AND step = 'pipeline'
        """, (status, error, steps.get("staging", [0, 0, 0])[2],
              0 if error else steps["facts"][3], steps.get("validation", [0] * 5)[4], run_id))

    try:
        ingest_batch(conn, run_id, batch, raw_dir)
        with conn, conn.cursor() as cur:
            cur.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ")
            start("completeness")
            raw_count = check_batches(cur, run_id, batch)
            finish("completeness")

            start("staging", raw_count)
            cur.execute((DDL / "02_staging.sql").read_text(encoding="utf-8"))
            staged = 0
            for table in SOURCES.values():
                cur.execute(f"SELECT count(*) FROM staging.{table}")
                staged += cur.fetchone()[0]
            finish("staging")

            start("validation", staged)
            cur.execute((DDL / "03_validation.sql").read_text(encoding="utf-8"))
            quarantine = cur.rowcount
            cur.execute("SELECT count(*) FROM staging.quarantine WHERE validation_scope = 'current'")
            finish("validation", quarantine, cur.fetchone()[0])

            start("dimensions")
            cur.execute("""
                SELECT (SELECT count(*) FROM staging.valid_customers)
                     + (SELECT count(*) FROM staging.valid_products)
                     + (SELECT count(*) FROM staging.valid_orders)
            """)
            steps["dimensions"][2] = cur.fetchone()[0]
            cur.execute((DDL / "04_dimensions.sql").read_text(encoding="utf-8"))
            cur.execute("""
                SELECT (SELECT count(*) FROM mart.dim_customer)
                     + (SELECT count(*) FROM mart.dim_product)
                     + (SELECT count(*) FROM mart.dim_date)
            """)
            finish("dimensions", cur.fetchone()[0])

            start("facts")
            cur.execute((DDL / "05_fact_order_items.sql").read_text(encoding="utf-8"))
            finish("facts", cur.rowcount)

            start("quality")
            run_checks(cur, checks, results)
            cur.execute("SELECT count(*) FROM dq_lines")
            steps["facts"][2] = cur.fetchone()[0]
            finish("quality", len(results))
            audit(cur)
    except Exception as exc:
        # psycopg2 has rolled back the build. Persist evidence separately.
        with conn, conn.cursor() as cur:
            audit(cur, type(exc).__name__)
        raise


def main():
    parser = argparse.ArgumentParser(
        description="ShopSphere batch pipeline"
    )
    parser.add_argument(
        "--batch",
        required=True,
        choices=["batch_01", "batch_02"]
    )
    args = parser.parse_args()

    load_dotenv(ROOT / ".env")

    logging.basicConfig(
        level=os.getenv("LOG_LEVEL", "INFO"),
        format="%(asctime)s | %(levelname)s | %(message)s"
    )

    conn = None

    try:
        conn = psycopg2.connect(
            host=os.environ["DB_HOST"],
            port=os.environ["DB_PORT"],
            dbname=os.environ["DB_NAME"],
            user=os.environ["DB_USER"],
            password=os.environ["DB_PASSWORD"],
            connect_timeout=5
        )

        # Initialize database schemas and tables
        ddl = DDL / "01_raw_and_audit.sql"

        with conn, conn.cursor() as cur:
            cur.execute(ddl.read_text(encoding="utf-8"))

        run_id = str(uuid.uuid4())
        raw_dir = ROOT / os.getenv("RAW_DATA_DIR", "data/raw")

        logging.info("Starting batch: %s", args.batch)

        execute_pipeline(conn, run_id, args.batch, raw_dir)

        logging.info("Pipeline completed: %s", run_id)
        return 0

    except Exception as exc:
        logging.error(
            "Pipeline failed: %s | SQLSTATE: %s",
            type(exc).__name__,
            getattr(exc, "pgcode", None)
        )
        return 1

    finally:
        if conn is not None:
            conn.close()


if __name__ == "__main__":
    raise SystemExit(main())
