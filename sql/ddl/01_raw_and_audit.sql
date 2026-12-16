-- Raw source values stay as text; typing and validation belong to staging.
CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS mart;
CREATE SCHEMA IF NOT EXISTS audit;

CREATE TABLE IF NOT EXISTS raw.customers (
    customer_id TEXT,
    first_name TEXT,
    last_name TEXT,
    email TEXT,
    phone TEXT,
    address_city TEXT,
    address_country TEXT,
    address_postal_code TEXT,
    segment TEXT,
    signup_date TEXT,
    marketing_opt_in TEXT,
    updated_at TEXT,
    _batch_id TEXT NOT NULL,
    _source_file TEXT NOT NULL,
    _source_row_number INTEGER NOT NULL CHECK (_source_row_number > 0),
    _loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (_batch_id, _source_file, _source_row_number)
);

CREATE TABLE IF NOT EXISTS raw.products (
    product_id TEXT,
    sku TEXT,
    product_name TEXT,
    category TEXT,
    brand TEXT,
    unit_cost TEXT,
    list_price TEXT,
    is_active TEXT,
    updated_at TEXT,
    _batch_id TEXT NOT NULL,
    _source_file TEXT NOT NULL,
    _source_row_number INTEGER NOT NULL CHECK (_source_row_number > 0),
    _loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (_batch_id, _source_file, _source_row_number)
);

CREATE TABLE IF NOT EXISTS raw.orders (
    order_id TEXT,
    customer_id TEXT,
    order_ts TEXT,
    status TEXT,
    channel TEXT,
    payment_method TEXT,
    shipping_cost TEXT,
    discount_code TEXT,
    currency TEXT,
    ingested_at TEXT,
    _batch_id TEXT NOT NULL,
    _source_file TEXT NOT NULL,
    _source_row_number INTEGER NOT NULL CHECK (_source_row_number > 0),
    _loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (_batch_id, _source_file, _source_row_number)
);

CREATE TABLE IF NOT EXISTS raw.order_items (
    order_item_id TEXT,
    order_id TEXT,
    product_id TEXT,
    quantity TEXT,
    unit_price TEXT,
    discount_pct TEXT,
    _batch_id TEXT NOT NULL,
    _source_file TEXT NOT NULL,
    _source_row_number INTEGER NOT NULL CHECK (_source_row_number > 0),
    _loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (_batch_id, _source_file, _source_row_number)
);

-- One row per pipeline invocation and step; replay has a new run_id.
CREATE TABLE IF NOT EXISTS audit.pipeline_runs (
    run_id UUID NOT NULL,
    batch_id TEXT NOT NULL,
    step TEXT NOT NULL,
    started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    finished_at TIMESTAMPTZ,
    rows_read BIGINT NOT NULL DEFAULT 0,
    rows_written BIGINT NOT NULL DEFAULT 0,
    rows_rejected BIGINT NOT NULL DEFAULT 0,
    status TEXT NOT NULL CHECK (status IN ('running', 'success', 'failed')),
    error_type TEXT,
    PRIMARY KEY (run_id, step)
);

-- Check outcomes describe the attempted build, even if publication rolled back.
CREATE TABLE IF NOT EXISTS audit.quality_results (
    run_id UUID NOT NULL,
    check_name TEXT NOT NULL,
    severity TEXT NOT NULL CHECK (severity IN ('critical', 'info')),
    observed BIGINT,
    expected BIGINT,
    outcome TEXT NOT NULL CHECK (outcome IN ('pass', 'fail', 'error', 'skipped')),
    checked_at TIMESTAMPTZ NOT NULL,
    error_type TEXT,
    PRIMARY KEY (run_id, check_name)
);
