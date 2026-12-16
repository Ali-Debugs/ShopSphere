import os
import uuid
from pathlib import Path

import psycopg2
import pytest
from dotenv import load_dotenv

from src.quality.run_checks import QualityFailure, load_checks, run_checks, save_results


ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture(scope="module")
def db():
    # Require explicit opt-in before loading application connection settings.
    target = os.environ.get("SHOPSPHERE_TEST_DB")
    if target != "shopsphere_test":
        pytest.fail("Set SHOPSPHERE_TEST_DB to the isolated shopsphere_test database")
    load_dotenv(ROOT / ".env")
    host = os.environ["DB_HOST"]
    if target == os.environ["DB_NAME"] or host not in ("localhost", "127.0.0.1", "::1"):
        pytest.fail("A separate local test database is required")
    conn = psycopg2.connect(
        host=host, port=os.environ["DB_PORT"], dbname=target,
        user=os.environ["DB_USER"], password=os.environ["DB_PASSWORD"], connect_timeout=5
    )
    try:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT current_database(), count(*) FROM pg_namespace
                WHERE nspname IN ('raw', 'staging', 'mart', 'audit')
            """)
            if cur.fetchone() != (target, 0):
                pytest.fail("Expected an empty isolated test database")

            def execute(filename):
                cur.execute((ROOT / "sql/ddl" / filename).read_text(encoding="utf-8"))

            execute("01_raw_and_audit.sql")
            cur.execute("""
                INSERT INTO raw.customers
                    (customer_id, address_country, address_city, segment, signup_date,
                     updated_at, _batch_id, _source_file, _source_row_number)
                VALUES
                    ('1','PK',NULL,'Consumer','2024-02-01','2024-02-01','batch_01','c',1),
                    ('1','Pakistan',NULL,'Consumer','2024-02-01','2024-03-01','batch_01','c',2),
                    ('1','PK','Test','Corporate','2024-02-01','2024-04-01','batch_02','c',1),
                    ('1','PK',NULL,'Corporate','2024-02-01','2024-05-01','batch_02','c',2);

                INSERT INTO raw.products
                    (product_id, category, unit_cost, list_price, is_active,
                     updated_at, _batch_id, _source_file, _source_row_number)
                VALUES ('p','Books','3','10','true','2024-01-01','batch_01','p',1),
                       ('p','Books','3','15','true','2024-04-01','batch_02','p',1);

                INSERT INTO raw.orders
                    (order_id, customer_id, order_ts, status, channel, currency,
                     ingested_at, _batch_id, _source_file, _source_row_number)
                VALUES
                    ('a','1','2024-03-31 23:59:59','pending','web','USD','2024-04-01','batch_01','o',1),
                    ('a','1','2024-03-31 23:59:59','delivered','web','USD','2024-05-02','batch_02','o',1),
                    ('b','1','2024-04-01','returned','web','USD','2024-05-02','batch_02','o',2),
                    ('c','1','2024-05-01','cancelled','web','USD','2024-05-02','batch_02','o',3),
                    ('d','1','2024-05-01','shipped','web','USD','2024-05-02','batch_02','o',4),
                    ('e','1','2024-05-01','pending','web','USD','2024-05-02','batch_02','o',5);

                INSERT INTO raw.order_items
                    (order_item_id, order_id, product_id, quantity, unit_price, discount_pct,
                     _batch_id, _source_file, _source_row_number)
                VALUES ('1','a','p','2','10','25','batch_01','i',1),
                       ('1','a','p','2','10','25','batch_01','i',2),
                       ('2','b','p','2','10','25','batch_02','i',1),
                       ('3','c','p','2','10','25','batch_02','i',2),
                       ('4','d','p','-1','10','25','batch_02','i',3);
            """)
            execute("02_staging.sql")
            execute("03_validation.sql")
            execute("04_dimensions.sql")
            execute("05_fact_order_items.sql")
            yield cur
    finally:
        conn.rollback()
        conn.close()


def test_day_first(db):
    db.execute("SELECT staging.parse_source_ts('03/04/2025 12:30') = TIMESTAMP '2025-04-03 12:30'")
    assert db.fetchone() == (True,)


def test_invalid_date(db):
    db.execute("SELECT staging.parse_source_ts('2025-02-30') IS NULL")
    assert db.fetchone() == (True,)


def test_country(db):
    db.execute("SELECT staging.normalize_country(' u.s.a. ') = 'United States'")
    assert db.fetchone() == (True,)


def test_deduplication(db):
    db.execute("SELECT count(*) FROM staging.order_items WHERE order_item_id = 1")
    assert db.fetchone() == (1,)


def test_null_changes(db):
    db.execute("""
        SELECT count(*), count(*) FILTER (WHERE address_city IS NULL),
               count(*) FILTER (WHERE is_current AND valid_from = DATE '2024-05-01')
        FROM mart.dim_customer
    """)
    assert db.fetchone() == (3, 2, 1)


def test_change_boundary(db):
    db.execute("""
        SELECT count(*) FROM mart.fact_order_items JOIN mart.dim_customer USING (customer_key)
        WHERE (order_id = 'a' AND segment = 'Consumer')
           OR (order_id = 'b' AND segment = 'Corporate')
    """)
    assert db.fetchone() == (2,)


def test_latest_header_keeps_original_line(db):
    db.execute("""
        SELECT count(*) FROM mart.fact_order_items
        WHERE order_id = 'a' AND status = 'delivered'
          AND order_batch_id = 'batch_02' AND line_batch_id = 'batch_01'
    """)
    assert db.fetchone() == (1,)


def test_recognition(db):
    db.execute("""
        SELECT sum(net_line_value), sum(recognized_revenue), sum(recognized_margin),
               sum(returned_value), sum(discount_amount), sum(total_cost)
        FROM mart.fact_order_items
    """)
    assert db.fetchone() == (45, 15, 9, 15, 15, 18)


def test_missing_header_evidence(db):
    results = {}
    db.execute("SAVEPOINT evidence")
    run_checks(db, load_checks(), results)
    db.execute("ROLLBACK TO SAVEPOINT evidence")
    assert results["headers_without_facts"][0] == 2
    assert results["headers_all_lines_rejected"][0] == 1
    assert results["headers_without_source_lines"][0] == 1


def test_critical_failure_keeps_evidence(db):
    checks = {
        "recognition": load_checks()["recognition"],
        "not_reached": ("critical", "SELECT 0"),
    }
    results = {}
    db.execute("SAVEPOINT attempted_build")
    db.execute("UPDATE mart.fact_order_items SET recognized_revenue = 1 WHERE status = 'cancelled'")
    with pytest.raises(QualityFailure, match="recognition"):
        run_checks(db, checks, results)
    db.execute("ROLLBACK TO SAVEPOINT attempted_build")
    run_id = str(uuid.uuid4())
    save_results(db, run_id, checks, results)
    db.execute("""
        SELECT count(*) FILTER (WHERE outcome = 'fail' AND observed = 1),
               count(*) FILTER (WHERE outcome = 'skipped'),
               (SELECT sum(recognized_revenue) FROM mart.fact_order_items WHERE status = 'cancelled')
        FROM audit.quality_results WHERE run_id = %s
    """, (run_id,))
    assert db.fetchone() == (1, 1, 0)
