-- 5. **RFM segmentation**: score customers on recency, frequency and monetary value (1–5) and count customers per segment.
-- Delivered buyers only. Reference date is one day after the latest fact event, all statuses.
-- NTILE assigns 5 to the best values. Equal values may split across tiles by customer ID.
WITH buyers AS (
    SELECT c.customer_id, max(f.order_ts)::date AS last_purchase,
           count(DISTINCT f.order_id) AS frequency, sum(f.recognized_revenue) AS monetary
    FROM mart.fact_order_items f
    JOIN mart.dim_customer c USING (customer_key)
    WHERE f.status = 'delivered'
    GROUP BY c.customer_id
), measures AS (
    SELECT buyers.*, reference_date, reference_date - last_purchase AS recency_days
    FROM buyers CROSS JOIN (
        SELECT max(order_ts)::date + 1 AS reference_date FROM mart.fact_order_items
    ) cutoff
), scores AS (
    SELECT reference_date,
           ntile(5) OVER (ORDER BY recency_days DESC, customer_id) AS r,
           ntile(5) OVER (ORDER BY frequency, customer_id) AS f,
           ntile(5) OVER (ORDER BY monetary, customer_id) AS m
    FROM measures
)
SELECT reference_date, r, f, m, count(*) AS customers
FROM scores GROUP BY reference_date, r, f, m
ORDER BY r DESC, f DESC, m DESC;
