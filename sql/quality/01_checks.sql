-- Each named query returns one count. Critical counts must be zero.
-- Count normalized raw identities independently of the staging DISTINCT ON.
-- Compare each source and batch separately so differences cannot cancel.
-- check: raw_staging_reconciliation
WITH expected AS (
    SELECT 'customers' AS source, _batch_id, count(DISTINCT (
        staging.parse_bigint(customer_id), NULLIF(initcap(btrim(first_name)), ''),
        NULLIF(initcap(btrim(last_name)), ''), NULLIF(lower(btrim(email)), ''),
        NULLIF(btrim(phone), ''), NULLIF(btrim(address_city), ''),
        staging.normalize_country(address_country), NULLIF(btrim(address_postal_code), ''),
        NULLIF(initcap(btrim(segment)), ''), staging.parse_source_ts(signup_date)::date,
        staging.parse_boolean(marketing_opt_in), staging.parse_source_ts(updated_at)
    )) AS n FROM raw.customers GROUP BY _batch_id
    UNION ALL
    SELECT 'products', _batch_id, count(DISTINCT (
        NULLIF(btrim(product_id), ''), NULLIF(upper(btrim(sku)), ''),
        NULLIF(btrim(product_name), ''), NULLIF(initcap(btrim(category)), ''),
        NULLIF(btrim(brand), ''), staging.parse_numeric(unit_cost),
        staging.parse_numeric(regexp_replace(btrim(list_price), '^[$]', '')),
        staging.parse_boolean(is_active), staging.parse_source_ts(updated_at)
    )) FROM raw.products GROUP BY _batch_id
    UNION ALL
    SELECT 'orders', _batch_id, count(DISTINCT (
        NULLIF(btrim(order_id), ''), staging.parse_bigint(customer_id),
        staging.parse_source_ts(order_ts), NULLIF(lower(btrim(status)), ''),
        NULLIF(replace(lower(btrim(channel)), ' ', '_'), ''),
        NULLIF(lower(btrim(payment_method)), ''), staging.parse_numeric(shipping_cost),
        NULLIF(upper(btrim(discount_code)), ''), NULLIF(upper(btrim(currency)), ''),
        staging.parse_source_ts(ingested_at)
    )) FROM raw.orders GROUP BY _batch_id
    UNION ALL
    SELECT 'order_items', _batch_id, count(DISTINCT (
        staging.parse_bigint(order_item_id), NULLIF(btrim(order_id), ''),
        NULLIF(btrim(product_id), ''), staging.parse_bigint(quantity),
        staging.parse_numeric(unit_price), staging.parse_numeric(discount_pct)
    )) FROM raw.order_items GROUP BY _batch_id
), actual AS (
    SELECT 'customers' AS source, _batch_id, count(*) AS n FROM staging.customers GROUP BY _batch_id
    UNION ALL SELECT 'products', _batch_id, count(*) FROM staging.products GROUP BY _batch_id
    UNION ALL SELECT 'orders', _batch_id, count(*) FROM staging.orders GROUP BY _batch_id
    UNION ALL SELECT 'order_items', _batch_id, count(*) FROM staging.order_items GROUP BY _batch_id
)
SELECT count(*) FROM expected e FULL JOIN actual a USING (source, _batch_id)
WHERE e.n IS DISTINCT FROM a.n;

-- check: staging_duplicates
WITH observations AS (
    SELECT 'customers' AS source, to_jsonb(s) - ARRAY[
        '_source_file', '_source_row_number', '_loaded_at'
    ] AS payload FROM staging.customers s
    UNION ALL
    SELECT 'products' AS source, to_jsonb(s) - ARRAY[
        '_source_file', '_source_row_number', '_loaded_at'
    ] AS payload FROM staging.products s
    UNION ALL
    SELECT 'orders' AS source, to_jsonb(s) - ARRAY[
        '_source_file', '_source_row_number', '_loaded_at'
    ] AS payload FROM staging.orders s
    UNION ALL
    SELECT 'order_items' AS source, to_jsonb(s) - ARRAY[
        '_source_file', '_source_row_number', '_loaded_at'
    ] AS payload FROM staging.order_items s
)
SELECT count(*) - count(DISTINCT (source, payload)) FROM observations;

-- check: line_disposition
-- Repeated identical observations may share one accepted business identity.
SELECT count(*)
FROM staging.order_items i
LEFT JOIN dq_lines v USING (order_item_id)
LEFT JOIN staging.quarantine q ON q.validation_scope = 'current'
    AND q.source_table = 'order_items'
    AND (q._batch_id, q._source_file, q._source_row_number) =
        (i._batch_id, i._source_file, i._source_row_number)
    AND cardinality(q.reasons) > 0
WHERE (v.order_item_id IS NULL) = (q.source_table IS NULL);

-- check: fact_identities
SELECT count(*) FROM dq_lines i
FULL JOIN mart.fact_order_items f USING (order_item_id)
WHERE i.order_item_id IS NULL OR f.order_item_id IS NULL
   OR i.order_id IS DISTINCT FROM f.order_id;

-- check: fact_keys
SELECT count(*) - count(DISTINCT order_item_id) FILTER (
    WHERE customer_key IS NOT NULL AND product_key IS NOT NULL AND date_key IS NOT NULL
) FROM mart.fact_order_items;

-- check: current_customers
SELECT count(*) FROM staging.customer_bounds b
FULL JOIN (SELECT customer_id, count(*) FILTER (WHERE is_current) AS n
           FROM mart.dim_customer GROUP BY customer_id) d USING (customer_id)
WHERE b.customer_id IS NULL OR d.n IS DISTINCT FROM 1;

-- check: customer_intervals
WITH history AS (
    SELECT valid_from, valid_to, is_current,
           lead(valid_from) OVER (PARTITION BY customer_id ORDER BY valid_from) AS next_start
    FROM mart.dim_customer
)
SELECT count(*) FROM history
WHERE valid_to IS DISTINCT FROM next_start OR valid_to <= valid_from
   OR is_current <> (valid_to IS NULL);

-- check: customer_attribution
SELECT count(*) FROM mart.fact_order_items f
LEFT JOIN dq_orders o USING (order_id)
LEFT JOIN mart.dim_customer c ON c.customer_key = f.customer_key
    AND c.customer_id = o.customer_id AND o.order_ts >= c.valid_from
    AND (o.order_ts < c.valid_to OR c.valid_to IS NULL)
WHERE c.customer_key IS NULL;

-- check: product_date_attribution
SELECT count(*) FROM mart.fact_order_items f
JOIN dq_lines i USING (order_item_id)
LEFT JOIN mart.dim_product p ON p.product_key = f.product_key AND p.product_id = i.product_id
LEFT JOIN mart.dim_date d ON d.date_key = f.date_key AND d.full_date = f.order_ts::date
WHERE p.product_key IS NULL OR d.date_key IS NULL;

-- check: financial_formulas
SELECT count(*) FROM mart.fact_order_items f
JOIN dq_lines i USING (order_item_id)
LEFT JOIN staging.valid_products p ON p.product_id = i.product_id
WHERE (f.quantity, f.unit_price, f.discount_pct, f.unit_cost)
      IS DISTINCT FROM (i.quantity, i.unit_price, i.discount_pct, p.unit_cost)
   OR f.gross_line_value <> i.quantity * i.unit_price
   OR f.discount_amount <> f.gross_line_value * i.discount_pct / 100
   OR f.net_line_value <> i.quantity * i.unit_price * (1 - i.discount_pct / 100)
   OR f.total_cost <> i.quantity * p.unit_cost
   OR f.gross_margin <> f.net_line_value - f.total_cost;

-- check: recognition
SELECT count(*) FROM mart.fact_order_items
WHERE recognized_revenue <> CASE WHEN status = 'delivered' THEN net_line_value ELSE 0 END
   OR recognized_margin <> CASE WHEN status = 'delivered' THEN gross_margin ELSE 0 END
   OR returned_value <> CASE WHEN status = 'returned' THEN net_line_value ELSE 0 END;

-- check: latest_header_and_lineage
SELECT count(*) FROM mart.fact_order_items f
JOIN dq_lines i USING (order_item_id)
LEFT JOIN dq_orders o ON o.order_id = i.order_id
WHERE (f.status, f.order_ts, f.order_ingested_at, f.channel, f.currency,
       f.payment_method, f.discount_code, f.order_batch_id, f.order_source_file,
       f.order_source_row_number, f.line_batch_id, f.line_source_file, f.line_source_row_number)
   IS DISTINCT FROM
      (o.status, o.order_ts, o.ingested_at, o.channel, o.currency,
       o.payment_method, o.discount_code, o._batch_id, o._source_file,
       o._source_row_number, i._batch_id, i._source_file, i._source_row_number);

-- check: accepted_categories
SELECT (SELECT count(*) FROM mart.fact_order_items
        WHERE status NOT IN ('pending','shipped','delivered','cancelled','returned')
           OR channel NOT IN ('web','mobile_app','marketplace') OR currency <> 'USD')
     + (SELECT count(*) FROM mart.dim_customer
        WHERE segment NOT IN ('Consumer','Corporate','Small Business')
           OR address_country NOT IN ('Pakistan','United States','United Kingdom',
                                      'United Arab Emirates','Germany'))
     + (SELECT count(*) FROM mart.dim_product
        WHERE category NOT IN ('Electronics','Home & Kitchen','Fashion','Beauty','Sports','Books'));

-- check: numeric_ranges
SELECT (SELECT count(*) FROM mart.fact_order_items
        WHERE quantity <= 0 OR unit_price < 0 OR unit_cost < 0 OR discount_pct NOT BETWEEN 0 AND 100)
     + (SELECT count(*) FROM mart.dim_product WHERE unit_cost < 0 OR list_price < 0);

-- check: source_freshness
SELECT count(*) FROM dq_orders o
JOIN (SELECT order_id, max(ingested_at) AS latest FROM staging.orders GROUP BY order_id) s
    USING (order_id)
WHERE o.order_ts > o.ingested_at OR o.ingested_at IS DISTINCT FROM s.latest;

-- check: headers_without_facts info
SELECT count(*) FROM dq_missing_orders;

-- check: headers_without_source_lines info
SELECT count(*) FROM dq_missing_orders WHERE lines = 0;

-- check: headers_all_lines_rejected info
SELECT count(*) FROM dq_missing_orders WHERE lines > 0 AND lines = rejected;

-- check: unexplained_headers
SELECT count(*) FROM dq_missing_orders WHERE lines <> rejected;
