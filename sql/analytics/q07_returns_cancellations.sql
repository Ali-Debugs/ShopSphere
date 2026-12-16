-- 7. Return rate and cancellation rate by category, with revenue lost to returns.
-- Denominator includes all represented orders per category, across all statuses.
-- A mixed order counts once in each category. Only returned lines in that category contribute loss.
WITH category_orders AS (
    SELECT p.category, f.order_id, f.status, sum(f.returned_value) AS lost
    FROM mart.fact_order_items f
    JOIN mart.dim_product p USING (product_key)
    GROUP BY p.category, f.order_id, f.status
)
SELECT category, count(*) AS orders,
       count(*) FILTER (WHERE status = 'returned') AS returned_orders,
       count(*) FILTER (WHERE status = 'cancelled') AS cancelled_orders,
       round(100.0 * count(*) FILTER (WHERE status = 'returned') / count(*), 2) AS return_pct,
       round(100.0 * count(*) FILTER (WHERE status = 'cancelled') / count(*), 2) AS cancellation_pct,
       sum(lost) AS lost_revenue
FROM category_orders GROUP BY category
ORDER BY category;
