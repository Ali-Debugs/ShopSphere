-- Cumulative validation of all loaded immutable batches.
-- Current rejection and historical arrival evidence are separate scopes.
-- Run this file in one transaction after 02_staging.sql.

CREATE OR REPLACE VIEW staging.customer_checks AS
WITH conflicts AS (
    SELECT customer_id, updated_at
    FROM staging.customers c
    GROUP BY customer_id, updated_at
    HAVING count(DISTINCT (to_jsonb(c) - ARRAY[
        '_batch_id', '_source_file', '_source_row_number', '_loaded_at'
    ])) > 1
), checked AS (
SELECT c.*, array_remove(ARRAY[
    CASE WHEN c.customer_id IS NULL THEN 'missing_customer_id' END,
    CASE WHEN c.signup_date IS NULL OR c.updated_at IS NULL
         THEN 'invalid_customer_dates' END,
    CASE WHEN c.segment IS NULL OR c.segment NOT IN
         ('Consumer', 'Corporate', 'Small Business') THEN 'invalid_segment' END,
    CASE WHEN c.address_country IS NULL OR c.address_country NOT IN
         ('Pakistan', 'United States', 'United Kingdom', 'United Arab Emirates', 'Germany')
         THEN 'invalid_country' END,
    CASE WHEN x.customer_id IS NOT NULL THEN 'conflicting_customer_version' END
], NULL) AS reasons
FROM staging.customers c
LEFT JOIN conflicts x ON x.customer_id = c.customer_id
    AND x.updated_at IS NOT DISTINCT FROM c.updated_at
), blocked AS (
    SELECT DISTINCT customer_id FROM checked
    WHERE customer_id IS NOT NULL AND cardinality(reasons) > 0
)
SELECT c.customer_id, c.first_name, c.last_name, c.email, c.phone,
       c.address_city, c.address_country, c.address_postal_code, c.segment,
       c.signup_date, c.marketing_opt_in, c.updated_at,
       c._batch_id, c._source_file, c._source_row_number, c._loaded_at,
       CASE WHEN b.customer_id IS NOT NULL AND cardinality(c.reasons) = 0
            THEN ARRAY['unresolved_customer_history'] ELSE c.reasons END AS reasons
FROM checked c LEFT JOIN blocked b USING (customer_id);

-- Keep every valid customer version, not just the latest. Do not use a
-- customer with an unresolved version conflict for point-in-time reporting.
CREATE OR REPLACE VIEW staging.valid_customers AS
SELECT DISTINCT ON (c.customer_id, c.updated_at) c.*
FROM staging.customer_checks c
WHERE cardinality(c.reasons) = 0
ORDER BY c.customer_id, c.updated_at, c._batch_id, c._source_row_number;

CREATE OR REPLACE VIEW staging.customer_bounds AS
SELECT customer_id,
       CASE WHEN bool_or(_batch_id = 'batch_01') THEN DATE '2024-01-01'
            ELSE min(signup_date) END AS first_valid_date
FROM staging.valid_customers
GROUP BY customer_id;

-- Products are SCD1. Null timestamps cannot safely be ordered; a null
-- timestamp or a conflicting latest version is rejected instead of guessed.
CREATE OR REPLACE VIEW staging.product_checks AS
WITH ranked AS (
    SELECT p.*, dense_rank() OVER (
        PARTITION BY product_id ORDER BY updated_at DESC NULLS FIRST
    ) AS version_rank
    FROM staging.products p
), latest AS (
    SELECT * FROM ranked WHERE version_rank = 1 OR product_id IS NULL
), conflicts AS (
    SELECT product_id FROM latest p GROUP BY product_id
    HAVING count(DISTINCT (to_jsonb(p) - ARRAY[
        '_batch_id', '_source_file', '_source_row_number', '_loaded_at'
    ])) > 1
)
SELECT p.*, array_remove(ARRAY[
    CASE WHEN p.product_id IS NULL THEN 'missing_product_id' END,
    CASE WHEN p.updated_at IS NULL THEN 'invalid_product_timestamp' END,
    CASE WHEN p.unit_cost IS NULL OR p.unit_cost < 0 THEN 'invalid_unit_cost' END,
    CASE WHEN p.list_price IS NULL OR p.list_price < 0 THEN 'invalid_list_price' END,
    CASE WHEN p.is_active IS NULL THEN 'invalid_active_flag' END,
    CASE WHEN p.category IS NULL OR p.category NOT IN
         ('Electronics', 'Home & Kitchen', 'Fashion', 'Beauty', 'Sports', 'Books')
         THEN 'invalid_category' END,
    CASE WHEN x.product_id IS NOT NULL THEN 'conflicting_latest_product' END
], NULL) AS reasons
FROM latest p LEFT JOIN conflicts x USING (product_id);

CREATE OR REPLACE VIEW staging.valid_products AS
SELECT DISTINCT ON (product_id) *
FROM staging.product_checks WHERE cardinality(reasons) = 0
ORDER BY product_id, _batch_id DESC, _source_row_number;

-- Resolve the latest source observation BEFORE validating business rules.
-- A rejected latest status must not resurrect an older valid order.
CREATE OR REPLACE VIEW staging.order_checks AS
WITH ranked AS (
    SELECT o.*, dense_rank() OVER (
        PARTITION BY order_id ORDER BY ingested_at DESC NULLS FIRST
    ) AS version_rank
    FROM staging.orders o
), latest AS (
    SELECT * FROM ranked WHERE version_rank = 1 OR order_id IS NULL
), conflicts AS (
    SELECT order_id FROM latest o GROUP BY order_id
    HAVING count(DISTINCT (to_jsonb(o) - ARRAY[
        '_batch_id', '_source_file', '_source_row_number', '_loaded_at'
    ])) > 1
)
SELECT o.*, array_remove(ARRAY[
    CASE WHEN o.order_id IS NULL THEN 'missing_order_id' END,
    CASE WHEN o.order_ts IS NULL OR o.ingested_at IS NULL THEN 'invalid_order_timestamp' END,
    CASE WHEN o.order_ts > o.ingested_at THEN 'future_order' END,
    CASE WHEN o.customer_id IS NULL OR c.customer_id IS NULL THEN 'unknown_or_invalid_customer' END,
    CASE WHEN o.order_ts::date < c.first_valid_date THEN 'before_customer_validity' END,
    CASE WHEN o.status IS NULL OR o.status NOT IN
        ('delivered', 'shipped', 'pending', 'returned', 'cancelled') THEN 'invalid_status' END,
    CASE WHEN o.channel IS NULL OR o.channel NOT IN
        ('web', 'mobile_app', 'marketplace') THEN 'invalid_channel' END,
    CASE WHEN o.currency IS DISTINCT FROM 'USD' THEN 'invalid_currency' END,
    CASE WHEN x.order_id IS NOT NULL THEN 'conflicting_latest_order' END
], NULL) AS reasons
FROM latest o
LEFT JOIN staging.customer_bounds c USING (customer_id)
LEFT JOIN conflicts x USING (order_id);

CREATE OR REPLACE VIEW staging.valid_orders AS
SELECT DISTINCT ON (order_id) *
FROM staging.order_checks WHERE cardinality(reasons) = 0
ORDER BY order_id, _batch_id DESC, _source_row_number;

-- Identical line observations across batches can share one representative;
-- conflicting payloads for the same line ID cannot be safely resolved.
CREATE OR REPLACE VIEW staging.order_item_checks AS
WITH conflicts AS (
    SELECT order_item_id FROM staging.order_items i GROUP BY order_item_id
    HAVING count(DISTINCT (to_jsonb(i) - ARRAY[
        '_batch_id', '_source_file', '_source_row_number', '_loaded_at'
    ])) > 1
), known_orders AS (
    SELECT DISTINCT order_id FROM staging.orders WHERE order_id IS NOT NULL
)
SELECT i.*, array_remove(ARRAY[
    CASE WHEN i.order_item_id IS NULL THEN 'missing_order_item_id' END,
    CASE WHEN i.quantity IS NULL OR i.quantity <= 0 THEN 'invalid_quantity' END,
    CASE WHEN i.unit_price IS NULL OR i.unit_price < 0 THEN 'invalid_unit_price' END,
    CASE WHEN i.discount_pct IS NULL OR i.discount_pct NOT BETWEEN 0 AND 100
         THEN 'invalid_discount' END,
    CASE WHEN p.product_id IS NULL THEN 'unknown_or_invalid_product' END,
    CASE WHEN k.order_id IS NULL THEN 'unknown_order'
         WHEN o.order_id IS NULL THEN 'quarantined_order' END,
    CASE WHEN x.order_item_id IS NOT NULL THEN 'conflicting_order_item' END
], NULL) AS reasons
FROM staging.order_items i
LEFT JOIN staging.valid_products p USING (product_id)
LEFT JOIN known_orders k ON k.order_id = i.order_id
LEFT JOIN staging.valid_orders o ON o.order_id = i.order_id
LEFT JOIN conflicts x USING (order_item_id);

CREATE OR REPLACE VIEW staging.valid_order_items AS
SELECT DISTINCT ON (order_item_id) *
FROM staging.order_item_checks WHERE cardinality(reasons) = 0
ORDER BY order_item_id, _batch_id DESC, _source_row_number;

-- Arrival-time orphan evidence is reconstructed deterministically from raw
-- history. Batch IDs have a known chronological order in this assessment.
CREATE OR REPLACE VIEW staging.arrival_orphan_orders AS
SELECT o.* FROM staging.orders o
WHERE o.customer_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM staging.customers c
    WHERE c.customer_id = o.customer_id AND c._batch_id <= o._batch_id
);

CREATE TABLE IF NOT EXISTS staging.quarantine (
    validation_scope TEXT NOT NULL CHECK (validation_scope IN ('current', 'arrival')),
    source_table TEXT NOT NULL,
    _batch_id TEXT NOT NULL,
    _source_file TEXT NOT NULL,
    _source_row_number INTEGER NOT NULL,
    business_key TEXT,
    reasons TEXT[] NOT NULL CHECK (cardinality(reasons) > 0),
    PRIMARY KEY (validation_scope, source_table, _batch_id, _source_file, _source_row_number)
);

-- Rebuild the small quarantine table; raw lineage stays intact on replay.
TRUNCATE staging.quarantine;
INSERT INTO staging.quarantine
    (validation_scope, source_table, _batch_id, _source_file, _source_row_number, business_key, reasons)
SELECT 'current', 'customers', _batch_id, _source_file, _source_row_number, customer_id::text, reasons
FROM staging.customer_checks WHERE cardinality(reasons) > 0
UNION ALL
SELECT 'current', 'products', _batch_id, _source_file, _source_row_number, product_id, reasons
FROM staging.product_checks WHERE cardinality(reasons) > 0
UNION ALL
SELECT 'current', 'orders', _batch_id, _source_file, _source_row_number, order_id, reasons
FROM staging.order_checks WHERE cardinality(reasons) > 0
UNION ALL
SELECT 'current', 'order_items', _batch_id, _source_file, _source_row_number, order_item_id::text, reasons
FROM staging.order_item_checks WHERE cardinality(reasons) > 0
UNION ALL
SELECT 'arrival', 'orders', _batch_id, _source_file, _source_row_number, order_id,
       ARRAY['unknown_customer_at_arrival']
FROM staging.arrival_orphan_orders
UNION ALL
SELECT 'arrival', 'order_items', i._batch_id, i._source_file, i._source_row_number, i.order_item_id::text,
       ARRAY['orphan_order_at_arrival']
FROM staging.order_items i
WHERE EXISTS (
    SELECT 1 FROM staging.arrival_orphan_orders o
    WHERE o.order_id = i.order_id AND o._batch_id <= i._batch_id
);
