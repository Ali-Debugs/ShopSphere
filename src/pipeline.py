import argparse
import logging
import os
import uuid
from pathlib import Path

import psycopg2
from dotenv import load_dotenv

from src.ingestion.load_raw import ingest_batch


ROOT = Path(__file__).resolve().parents[1]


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
        ddl = ROOT / "sql/ddl/01_raw_and_audit.sql"

        with conn, conn.cursor() as cur:
            cur.execute(ddl.read_text(encoding="utf-8"))

        run_id = str(uuid.uuid4())
        raw_dir = ROOT / os.getenv("RAW_DATA_DIR", "data/raw")

        logging.info("Starting batch: %s", args.batch)

        ingest_batch(conn, run_id, args.batch, raw_dir)

        logging.info("Raw ingestion completed successfully")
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