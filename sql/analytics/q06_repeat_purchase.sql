-- 6. Repeat purchase rate and average days between a customer's consecutive orders.
-- Delivered buyers only. A repeat buyer has at least two distinct orders.
-- Weight each consecutive interval equally, including simultaneous orders.
WITH orders AS (
    SELECT DISTINCT c.customer_id, f.order_id, f.order_ts
    FROM mart.fact_order_items f
    JOIN mart.dim_customer c USING (customer_key)
    WHERE f.status = 'delivered'
), gaps AS (
    SELECT customer_id, order_ts - lag(order_ts) OVER (
        PARTITION BY customer_id ORDER BY order_ts, order_id
    ) AS gap
    FROM orders
)
SELECT count(DISTINCT customer_id) AS buyers,
       count(DISTINCT customer_id) FILTER (WHERE gap IS NOT NULL) AS repeat_buyers,
       round(100.0 * count(DISTINCT customer_id) FILTER (WHERE gap IS NOT NULL)
             / nullif(count(DISTINCT customer_id), 0), 2) AS repeat_pct,
       count(gap) AS intervals,
       round(avg(extract(epoch FROM gap)) / 86400, 2) AS avg_days
FROM gaps;
