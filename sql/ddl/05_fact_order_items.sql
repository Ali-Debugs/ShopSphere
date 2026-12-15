-- Run immediately after 04_dimensions.sql in the same transaction.
-- Join each accepted line to its latest accepted header across all batches.
-- Missing matches violate NOT NULL. Multiple matches violate the line PK.
INSERT INTO mart.fact_order_items (
    order_item_id, order_id, customer_key, product_key, date_key,
    order_ts, status, channel, payment_method, discount_code, currency,
    quantity, unit_price, discount_pct, unit_cost, gross_line_value,
    discount_amount, net_line_value, total_cost, gross_margin,
    recognized_revenue, recognized_margin, returned_value,
    order_ingested_at, order_batch_id, order_source_file, order_source_row_number,
    line_batch_id, line_source_file, line_source_row_number
)
WITH matched AS (
    SELECT i.order_item_id, i.order_id, c.customer_key, p.product_key, d.date_key,
           o.order_ts, o.status, o.channel, o.payment_method, o.discount_code, o.currency,
           i.quantity, i.unit_price, i.discount_pct, p.unit_cost,
           i.quantity * i.unit_price AS gross_line_value,
           i.quantity * p.unit_cost AS total_cost,
           o.ingested_at AS order_ingested_at, o._batch_id AS order_batch_id,
           o._source_file AS order_source_file, o._source_row_number AS order_source_row_number,
           i._batch_id AS line_batch_id, i._source_file AS line_source_file,
           i._source_row_number AS line_source_row_number
    FROM staging.valid_order_items i
    LEFT JOIN staging.valid_orders o ON o.order_id = i.order_id
    LEFT JOIN mart.dim_customer c ON c.customer_id = o.customer_id
        AND o.order_ts >= c.valid_from
        AND (o.order_ts < c.valid_to OR c.valid_to IS NULL)
    LEFT JOIN mart.dim_product p ON p.product_id = i.product_id
    LEFT JOIN mart.dim_date d ON d.full_date = o.order_ts::date
), valued AS (
    -- Assessment net revenue formula before recognition. Shipping is excluded.
    SELECT matched.*, gross_line_value * (1 - discount_pct / 100) AS net_line_value
    FROM matched
)
SELECT order_item_id, order_id, customer_key, product_key, date_key,
       order_ts, status, channel, payment_method, discount_code, currency,
       quantity, unit_price, discount_pct, unit_cost, gross_line_value,
       gross_line_value - net_line_value, net_line_value, total_cost,
       net_line_value - total_cost,
       CASE WHEN status = 'delivered' THEN net_line_value ELSE 0 END,
       CASE WHEN status = 'delivered' THEN net_line_value - total_cost ELSE 0 END,
       CASE WHEN status = 'returned' THEN net_line_value ELSE 0 END,
       order_ingested_at, order_batch_id, order_source_file, order_source_row_number,
       line_batch_id, line_source_file, line_source_row_number
FROM valued;
