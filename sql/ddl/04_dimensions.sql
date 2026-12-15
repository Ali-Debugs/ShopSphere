-- Run 04 then 05 after validation in ONE caller-owned transaction.
-- Running 04 alone would leave the fact table empty.
CREATE TABLE IF NOT EXISTS mart.dim_customer (
    customer_key UUID PRIMARY KEY,
    customer_id BIGINT NOT NULL,
    address_city TEXT,
    address_country TEXT NOT NULL,
    address_postal_code TEXT,
    segment TEXT NOT NULL,
    signup_date DATE NOT NULL,
    source_updated_at TIMESTAMP NOT NULL,
    valid_from TIMESTAMP NOT NULL,
    valid_to TIMESTAMP,
    is_current BOOLEAN NOT NULL,
    source_batch_id TEXT NOT NULL,
    UNIQUE (customer_id, valid_from),
    CHECK (valid_to IS NULL OR valid_to > valid_from),
    CHECK (is_current = (valid_to IS NULL))
);

CREATE UNIQUE INDEX IF NOT EXISTS dim_customer_one_current
    ON mart.dim_customer (customer_id) WHERE is_current;

CREATE TABLE IF NOT EXISTS mart.dim_product (
    product_key UUID PRIMARY KEY,
    product_id TEXT NOT NULL UNIQUE,
    sku TEXT,
    product_name TEXT,
    category TEXT NOT NULL,
    brand TEXT,
    unit_cost NUMERIC NOT NULL CHECK (unit_cost >= 0),
    list_price NUMERIC NOT NULL CHECK (list_price >= 0),
    is_active BOOLEAN NOT NULL,
    source_updated_at TIMESTAMP NOT NULL,
    source_batch_id TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS mart.dim_date (
    date_key INTEGER PRIMARY KEY,
    full_date DATE NOT NULL UNIQUE,
    calendar_year INTEGER NOT NULL,
    calendar_quarter INTEGER NOT NULL,
    month_number INTEGER NOT NULL,
    month_name TEXT NOT NULL,
    month_start DATE NOT NULL,
    year_month TEXT NOT NULL,
    iso_year INTEGER NOT NULL,
    iso_week INTEGER NOT NULL,
    day_of_month INTEGER NOT NULL,
    iso_day_of_week INTEGER NOT NULL,
    day_name TEXT NOT NULL,
    is_weekend BOOLEAN NOT NULL
);

CREATE TABLE IF NOT EXISTS mart.fact_order_items (
    order_item_id BIGINT PRIMARY KEY,
    order_id TEXT NOT NULL,
    customer_key UUID NOT NULL REFERENCES mart.dim_customer (customer_key),
    product_key UUID NOT NULL REFERENCES mart.dim_product (product_key),
    date_key INTEGER NOT NULL REFERENCES mart.dim_date (date_key),
    order_ts TIMESTAMP NOT NULL,
    status TEXT NOT NULL,
    channel TEXT NOT NULL,
    payment_method TEXT,
    discount_code TEXT,
    currency TEXT NOT NULL,
    quantity BIGINT NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC NOT NULL CHECK (unit_price >= 0),
    discount_pct NUMERIC NOT NULL CHECK (discount_pct BETWEEN 0 AND 100),
    unit_cost NUMERIC NOT NULL CHECK (unit_cost >= 0),
    gross_line_value NUMERIC NOT NULL,
    discount_amount NUMERIC NOT NULL,
    net_line_value NUMERIC NOT NULL,
    total_cost NUMERIC NOT NULL,
    gross_margin NUMERIC NOT NULL,
    recognized_revenue NUMERIC NOT NULL,
    recognized_margin NUMERIC NOT NULL,
    returned_value NUMERIC NOT NULL,
    order_ingested_at TIMESTAMP NOT NULL,
    order_batch_id TEXT NOT NULL,
    order_source_file TEXT NOT NULL,
    order_source_row_number INTEGER NOT NULL,
    line_batch_id TEXT NOT NULL,
    line_source_file TEXT NOT NULL,
    line_source_row_number INTEGER NOT NULL
);

-- Refresh referencing and referenced tables together.
TRUNCATE TABLE mart.fact_order_items, mart.dim_customer, mart.dim_product, mart.dim_date;

-- SCD2: compare adjacent normalized observations, including NULL transitions.
-- Validation already resolves ties to one observation per customer/timestamp.
-- Signup and provenance describe the opening observation of each version.
INSERT INTO mart.dim_customer (
    customer_key, customer_id, address_city, address_country, address_postal_code,
    segment, signup_date, source_updated_at, valid_from, valid_to, is_current,
    source_batch_id
)
WITH observed AS (
    SELECT c.customer_id, c.address_city, c.address_country, c.address_postal_code,
           c.segment, c.signup_date, c.updated_at, c._batch_id,
           b.first_valid_date, row_number() OVER history AS observation_number,
           lag(c.address_city) OVER history AS previous_city,
           lag(c.address_country) OVER history AS previous_country,
           lag(c.address_postal_code) OVER history AS previous_postal_code,
           lag(c.segment) OVER history AS previous_segment
    FROM staging.valid_customers c
    JOIN staging.customer_bounds b USING (customer_id)
    WINDOW history AS (PARTITION BY c.customer_id ORDER BY c.updated_at)
), changes AS (
    SELECT observed.*,
           CASE WHEN observation_number = 1 THEN first_valid_date::timestamp
                ELSE updated_at END AS valid_from
    FROM observed
    WHERE observation_number = 1
       OR address_city IS DISTINCT FROM previous_city
       OR address_country IS DISTINCT FROM previous_country
       OR address_postal_code IS DISTINCT FROM previous_postal_code
       OR segment IS DISTINCT FROM previous_segment
), versions AS (
    -- Close [valid_from, valid_to) only at a real change.
    SELECT changes.*,
           lead(valid_from) OVER (PARTITION BY customer_id ORDER BY updated_at) AS valid_to
    FROM changes
)
SELECT md5('customer|' || customer_id::text || '|' ||
           to_char(valid_from, 'YYYY-MM-DD"T"HH24:MI:SS.US'))::uuid,
       customer_id, address_city, address_country, address_postal_code,
       segment, signup_date, updated_at, valid_from, valid_to, valid_to IS NULL,
       _batch_id
FROM versions;

-- SCD1: validation selects the latest accepted catalogue state, including
-- inactive products. Mutable attributes never participate in the key.
INSERT INTO mart.dim_product (
    product_key, product_id, sku, product_name, category, brand, unit_cost,
    list_price, is_active, source_updated_at, source_batch_id
)
SELECT md5('product|' || product_id)::uuid, product_id, sku, product_name,
       category, brand, unit_cost, list_price, is_active, updated_at, _batch_id
FROM staging.valid_products;

-- Generate complete months for accepted orders across all statuses.
INSERT INTO mart.dim_date (
    date_key, full_date, calendar_year, calendar_quarter, month_number,
    month_name, month_start, year_month, iso_year, iso_week, day_of_month,
    iso_day_of_week, day_name, is_weekend
)
WITH bounds AS (
    SELECT date_trunc('month', min(order_ts)) AS first_day,
           date_trunc('month', max(order_ts)) + interval '1 month - 1 day' AS last_day
    FROM staging.valid_orders
)
SELECT to_char(d, 'YYYYMMDD')::integer, d::date,
       extract(year FROM d)::integer, extract(quarter FROM d)::integer,
       extract(month FROM d)::integer, to_char(d, 'FMMonth'),
       date_trunc('month', d)::date, to_char(d, 'YYYY-MM'),
       extract(isoyear FROM d)::integer, extract(week FROM d)::integer,
       extract(day FROM d)::integer, extract(isodow FROM d)::integer,
       to_char(d, 'FMDay'), extract(isodow FROM d) IN (6, 7)
FROM bounds
CROSS JOIN LATERAL generate_series(first_day, last_day, interval '1 day') AS days(d);
