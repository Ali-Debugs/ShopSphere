-- 8. Discount effectiveness: AOV and margin % for orders with each discount code vs no code.
-- Delivered orders only. NULL is the no-code group regardless of line discounts.
-- AOV weights orders equally. Margin uses total revenue and is undefined at zero revenue.
WITH orders AS (
    SELECT order_id, discount_code, sum(recognized_revenue) AS revenue,
           sum(recognized_margin) AS margin
    FROM mart.fact_order_items
    WHERE status = 'delivered'
    GROUP BY order_id, discount_code
)
SELECT discount_code, count(*) AS orders, sum(revenue) AS revenue, sum(margin) AS margin,
       round(avg(revenue), 2) AS aov,
       round(100 * sum(margin) / nullif(sum(revenue), 0), 2) AS margin_pct
FROM orders GROUP BY discount_code
ORDER BY discount_code NULLS FIRST;
