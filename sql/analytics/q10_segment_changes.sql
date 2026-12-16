-- 10. Using SCD2: for customers who changed segment in `batch_02`, show revenue attributed to their **old** vs **new** segment (point-in-time join).
-- One update per existing customer in batch_02. Group genuine transitions by segment pair.
-- Historical fact keys determine the segment. Include changers without delivered sales on either side.
WITH history AS (
    SELECT customer_id, segment, source_batch_id,
           lag(segment) OVER (PARTITION BY customer_id ORDER BY valid_from) AS old_segment
    FROM mart.dim_customer
), changes AS (
    SELECT customer_id, old_segment, segment AS new_segment
    FROM history
    WHERE source_batch_id = 'batch_02' AND old_segment IS NOT NULL AND old_segment <> segment
), sales AS (
    SELECT c.customer_id, c.segment, sum(f.recognized_revenue) AS revenue
    FROM mart.fact_order_items f
    JOIN mart.dim_customer c USING (customer_key)
    WHERE f.status = 'delivered'
    GROUP BY c.customer_id, c.segment
)
SELECT t.old_segment, t.new_segment, count(*) AS customers,
       sum(coalesce(before_sale.revenue, 0)) AS old_revenue,
       sum(coalesce(after_sale.revenue, 0)) AS new_revenue
FROM changes t
LEFT JOIN sales before_sale ON before_sale.customer_id = t.customer_id
    AND before_sale.segment = t.old_segment
LEFT JOIN sales after_sale ON after_sale.customer_id = t.customer_id
    AND after_sale.segment = t.new_segment
GROUP BY t.old_segment, t.new_segment
ORDER BY t.old_segment, t.new_segment;
