from datetime import datetime, timezone
from pathlib import Path


CHECKS = Path(__file__).resolve().parents[2] / "sql/quality/01_checks.sql"


class QualityFailure(Exception):
    pass


def load_checks():
    checks = {}
    for block in CHECKS.read_text(encoding="utf-8").split("-- check: ")[1:]:
        header, query = block.split("\n", 1)
        name, *options = header.split()
        if name in checks or options not in ([], ["info"]):
            raise ValueError("Invalid check definition")
        checks[name] = ("info" if options else "critical", query)
    if sum(level == "critical" for level, _ in checks.values()) < 8:
        raise ValueError("Incomplete quality suite")
    return checks


def run_checks(cur, checks, results):
    # Reuse expensive validated views within this transaction only.
    cur.execute("CREATE TEMP TABLE dq_orders ON COMMIT DROP AS SELECT * FROM staging.valid_orders")
    cur.execute("CREATE TEMP TABLE dq_lines ON COMMIT DROP AS SELECT * FROM staging.valid_order_items")
    cur.execute("""
        CREATE TEMP TABLE dq_missing_orders ON COMMIT DROP AS
        SELECT o.order_id, count(i._source_row_number) AS lines,
               count(q._source_row_number) AS rejected
        FROM dq_orders o
        LEFT JOIN staging.order_items i ON i.order_id = o.order_id
        LEFT JOIN staging.quarantine q ON q.validation_scope = 'current'
            AND q.source_table = 'order_items' AND cardinality(q.reasons) > 0
            AND (q._batch_id, q._source_file, q._source_row_number) =
                (i._batch_id, i._source_file, i._source_row_number)
        WHERE NOT EXISTS (SELECT 1 FROM mart.fact_order_items f WHERE f.order_id = o.order_id)
        GROUP BY o.order_id
    """)
    for name, (severity, query) in checks.items():
        try:
            cur.execute(query)
            observed = cur.fetchone()[0]
            if not isinstance(observed, int):
                raise ValueError("Expected an integer quality count")
        except Exception as exc:
            results[name] = (None, "error", datetime.now(timezone.utc), type(exc).__name__)
            raise
        failed = severity == "critical" and observed != 0
        results[name] = (observed, "fail" if failed else "pass", datetime.now(timezone.utc), None)
        if failed:
            raise QualityFailure(name)


def save_results(cur, run_id, checks, results):
    skipped = (None, "skipped", datetime.now(timezone.utc), None)
    for name, (severity, _) in checks.items():
        observed, outcome, checked_at, error = results.get(name, skipped)
        cur.execute("""
            INSERT INTO audit.quality_results
                (run_id, check_name, severity, observed, expected, outcome, checked_at, error_type)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
        """, (run_id, name, severity, observed, 0 if severity == "critical" else None,
              outcome, checked_at, error))
