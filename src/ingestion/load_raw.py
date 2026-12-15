import csv
import json
from pathlib import Path

import logging

from psycopg2 import sql
from psycopg2.extras import execute_values


def raw_text(value):
    """Convert JSON scalar values to text while preserving nulls."""
    if value is None:
        return None

    if isinstance(value, bool):
        return "true" if value else "false"

    return str(value)


def read_source(path: Path):
    """Read source records without applying cleaning rules."""

    with path.open(encoding="utf-8", newline="") as file:

        if path.suffix == ".json":
            records = json.load(file)["records"]
            rows = []

            for record in records:
                flat = dict(record)
                address = flat.pop("address") or {}

                for field in ("city", "country", "postal_code"):
                    flat[f"address_{field}"] = address.get(field)

                rows.append({
                    key: raw_text(value)
                    for key, value in flat.items()
                })

            return rows

        if path.suffix == ".csv":
            return list(csv.DictReader(file))

        raise ValueError("Unsupported source format")
    
    
logger = logging.getLogger(__name__)

SOURCES = {
    "customers.json": "customers",
    "products.csv": "products",
    "orders.csv": "orders",
    "order_items.csv": "order_items",
}


def load_file(conn, run_id, batch, path, table):
    step = f"ingest:{path.name}"

    # Record the start of execution
    with conn, conn.cursor() as cur:
        cur.execute("""
            INSERT INTO audit.pipeline_runs
                (run_id, batch_id, step, status)
            VALUES (%s, %s, %s, 'running')
        """, (run_id, batch, step))

    rows_read = 0

    try:
        records = read_source(path)
        rows_read = len(records)
        rows_written = 0

        with conn, conn.cursor() as cur:
            if records:
                columns = list(records[0])

                if any(set(row) != set(columns) for row in records):
                    raise ValueError("Inconsistent source columns")

                insert_columns = columns + [
                    "_batch_id",
                    "_source_file",
                    "_source_row_number",
                ]

                values = [
                    tuple(record[col] for col in columns)
                    + (batch, path.name, number)
                    for number, record in enumerate(records, start=1)
                ]

                query = sql.SQL("""
                    INSERT INTO raw.{} ({})
                    VALUES %s
                    ON CONFLICT (
                        _batch_id,
                        _source_file,
                        _source_row_number
                    )
                    DO NOTHING
                    RETURNING 1
                """).format(
                    sql.Identifier(table),
                    sql.SQL(", ").join(
                        map(sql.Identifier, insert_columns)
                    )
                )

                inserted = execute_values(
                    cur,
                    query.as_string(conn),
                    values,
                    page_size=1000,
                    fetch=True
                )

                rows_written = len(inserted)

            cur.execute("""
                UPDATE audit.pipeline_runs
                SET finished_at = clock_timestamp(),
                    rows_read = %s,
                    rows_written = %s,
                    status = 'success'
                WHERE run_id = %s AND step = %s
            """, (rows_read, rows_written, run_id, step))

        logger.info(
            "%s | %s | Read: %d | Written: %d | Skipped: %d",
            batch, path.name, rows_read, rows_written,
            rows_read - rows_written
        )

    except Exception as exc:
        with conn, conn.cursor() as cur:
            cur.execute("""
                UPDATE audit.pipeline_runs
                SET finished_at = clock_timestamp(),
                    rows_read = %s,
                    status = 'failed',
                    error_type = %s
                WHERE run_id = %s AND step = %s
            """, (rows_read, type(exc).__name__, run_id, step))

        raise


def ingest_batch(conn, run_id, batch, raw_dir):
    for filename, table in SOURCES.items():
        path = raw_dir / batch / filename
        load_file(conn, run_id, batch, path, table)