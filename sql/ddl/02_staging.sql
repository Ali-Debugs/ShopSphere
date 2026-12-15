-- Typed, normalized observations. Preserve source lineage and batch history.
-- Quarantine, latest-order selection and dimensional modelling follow separately.
CREATE SCHEMA IF NOT EXISTS staging;

-- Explicit generator formats; naive timestamps and Z timestamps are UTC.
-- Return NULL for unsupported/invalid values so validation can quarantine them.
CREATE OR REPLACE FUNCTION staging.parse_source_ts(value TEXT)
RETURNS TIMESTAMP
LANGUAGE plpgsql IMMUTABLE STRICT AS $$
DECLARE
    v TEXT := btrim(value);
    iso TEXT;
BEGIN
    IF v ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}[ T][0-9]{2}:[0-9]{2}:[0-9]{2}Z?$' THEN
        iso := replace(replace(v, 'T', ' '), 'Z', '');
    ELSIF v ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
        iso := v || ' 00:00:00';
    ELSIF v ~ '^[0-9]{2}/[0-9]{2}/[0-9]{4} [0-9]{2}:[0-9]{2}$' THEN
        -- DD/MM/YYYY HH:MI, never infer US month/day ordering.
        iso := substr(v, 7, 4) || '-' || substr(v, 4, 2) || '-' ||
               substr(v, 1, 2) || ' ' || substr(v, 12, 5) || ':00';
    ELSIF v ~ '^[0-9]{2}-[0-9]{2}-[0-9]{4}$' THEN
        -- MM-DD-YYYY, as defined by the source generator.
        iso := substr(v, 7, 4) || '-' || substr(v, 1, 2) || '-' ||
               substr(v, 4, 2) || ' 00:00:00';
    ELSIF v ~ '^[0-9]{4}/[0-9]{2}/[0-9]{2}$' THEN
        iso := replace(v, '/', '-') || ' 00:00:00';
    ELSE
        RETURN NULL;
    END IF;

    RETURN iso::timestamp;
EXCEPTION
    WHEN invalid_datetime_format OR datetime_field_overflow THEN
        RETURN NULL;
END;
$$;

-- PostgreSQL 16 safe input checks avoid aborting on malformed source values.
CREATE OR REPLACE FUNCTION staging.parse_bigint(value TEXT)
RETURNS BIGINT LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE WHEN pg_input_is_valid(btrim(value), 'bigint')
                THEN btrim(value)::bigint END;
$$;

CREATE OR REPLACE FUNCTION staging.parse_numeric(value TEXT)
RETURNS NUMERIC LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE WHEN btrim(value) ~ '^[+-]?[0-9]+([.][0-9]+)?$'
                     AND pg_input_is_valid(btrim(value), 'numeric')
                THEN btrim(value)::numeric END;
$$;

CREATE OR REPLACE FUNCTION staging.parse_boolean(value TEXT)
RETURNS BOOLEAN LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE lower(btrim(value))
        WHEN 'true' THEN TRUE WHEN '1' THEN TRUE WHEN 'y' THEN TRUE
        WHEN 'false' THEN FALSE WHEN '0' THEN FALSE WHEN 'n' THEN FALSE
        ELSE NULL END;
$$;

CREATE OR REPLACE FUNCTION staging.normalize_country(value TEXT)
RETURNS TEXT LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT CASE lower(replace(btrim(value), '.', ''))
        WHEN 'pakistan' THEN 'Pakistan' WHEN 'pk' THEN 'Pakistan'
        WHEN 'united states' THEN 'United States'
        WHEN 'us' THEN 'United States' WHEN 'usa' THEN 'United States'
        WHEN 'united kingdom' THEN 'United Kingdom'
        WHEN 'uk' THEN 'United Kingdom' WHEN 'england' THEN 'United Kingdom'
        WHEN 'united arab emirates' THEN 'United Arab Emirates'
        WHEN 'uae' THEN 'United Arab Emirates'
        WHEN 'germany' THEN 'Germany' WHEN 'de' THEN 'Germany'
        ELSE NULLIF(btrim(value), '') END;
$$;

-- Deduplicate exact/normalized-equivalent observations WITHIN each batch.
-- The earliest source row is the representative; raw retains every occurrence.
-- Never deduplicate merely by business ID here: history and conflicts matter.
CREATE OR REPLACE VIEW staging.customers AS
WITH normalized AS (
    SELECT
        staging.parse_bigint(customer_id) AS customer_id,
        NULLIF(initcap(btrim(first_name)), '') AS first_name,
        NULLIF(initcap(btrim(last_name)), '') AS last_name,
        NULLIF(lower(btrim(email)), '') AS email,
        NULLIF(btrim(phone), '') AS phone,
        NULLIF(btrim(address_city), '') AS address_city,
        staging.normalize_country(address_country) AS address_country,
        NULLIF(btrim(address_postal_code), '') AS address_postal_code,
        NULLIF(initcap(btrim(segment)), '') AS segment,
        staging.parse_source_ts(signup_date)::date AS signup_date,
        staging.parse_boolean(marketing_opt_in) AS marketing_opt_in,
        staging.parse_source_ts(updated_at) AS updated_at,
        _batch_id, _source_file, _source_row_number, _loaded_at
    FROM raw.customers
)
SELECT DISTINCT ON (
    _batch_id, customer_id, first_name, last_name, email, phone,
    address_city, address_country, address_postal_code, segment,
    signup_date, marketing_opt_in, updated_at
) *
FROM normalized
ORDER BY _batch_id, customer_id, first_name, last_name, email, phone,
    address_city, address_country, address_postal_code, segment,
    signup_date, marketing_opt_in, updated_at, _source_row_number;

CREATE OR REPLACE VIEW staging.products AS
WITH normalized AS (
    SELECT
        NULLIF(btrim(product_id), '') AS product_id,
        NULLIF(upper(btrim(sku)), '') AS sku,
        NULLIF(btrim(product_name), '') AS product_name,
        NULLIF(initcap(btrim(category)), '') AS category,
        NULLIF(btrim(brand), '') AS brand,
        staging.parse_numeric(unit_cost) AS unit_cost,
        staging.parse_numeric(regexp_replace(btrim(list_price), '^[$]', '')) AS list_price,
        staging.parse_boolean(is_active) AS is_active,
        staging.parse_source_ts(updated_at) AS updated_at,
        _batch_id, _source_file, _source_row_number, _loaded_at
    FROM raw.products
)
SELECT DISTINCT ON (
    _batch_id, product_id, sku, product_name, category, brand,
    unit_cost, list_price, is_active, updated_at
) *
FROM normalized
ORDER BY _batch_id, product_id, sku, product_name, category, brand,
    unit_cost, list_price, is_active, updated_at, _source_row_number;

-- Keep order updates as separate observations until latest-version selection.
CREATE OR REPLACE VIEW staging.orders AS
WITH normalized AS (
    SELECT
        NULLIF(btrim(order_id), '') AS order_id,
        staging.parse_bigint(customer_id) AS customer_id,
        staging.parse_source_ts(order_ts) AS order_ts,
        NULLIF(lower(btrim(status)), '') AS status,
        NULLIF(replace(lower(btrim(channel)), ' ', '_'), '') AS channel,
        NULLIF(lower(btrim(payment_method)), '') AS payment_method,
        staging.parse_numeric(shipping_cost) AS shipping_cost,
        NULLIF(upper(btrim(discount_code)), '') AS discount_code,
        NULLIF(upper(btrim(currency)), '') AS currency,
        staging.parse_source_ts(ingested_at) AS ingested_at,
        _batch_id, _source_file, _source_row_number, _loaded_at
    FROM raw.orders
)
SELECT DISTINCT ON (
    _batch_id, order_id, customer_id, order_ts, status, channel,
    payment_method, shipping_cost, discount_code, currency, ingested_at
) *
FROM normalized
ORDER BY _batch_id, order_id, customer_id, order_ts, status, channel,
    payment_method, shipping_cost, discount_code, currency, ingested_at,
    _source_row_number;

CREATE OR REPLACE VIEW staging.order_items AS
WITH normalized AS (
    SELECT
        staging.parse_bigint(order_item_id) AS order_item_id,
        NULLIF(btrim(order_id), '') AS order_id,
        NULLIF(btrim(product_id), '') AS product_id,
        staging.parse_bigint(quantity) AS quantity,
        staging.parse_numeric(unit_price) AS unit_price,
        staging.parse_numeric(discount_pct) AS discount_pct,
        _batch_id, _source_file, _source_row_number, _loaded_at
    FROM raw.order_items
)
SELECT DISTINCT ON (
    _batch_id, order_item_id, order_id, product_id, quantity, unit_price, discount_pct
) *
FROM normalized
ORDER BY _batch_id, order_item_id, order_id, product_id, quantity,
    unit_price, discount_pct, _source_row_number;
