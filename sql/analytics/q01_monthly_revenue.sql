-- 1. Monthly net revenue, number of orders, average order value (AOV) and month-over-month growth %.
-- Delivered orders only. Include empty calendar months and the partial latest month.
-- AOV is undefined without orders. Growth needs positive prior-month revenue.
WITH months AS (
    SELECT DISTINCT month_start FROM mart.dim_date
), sales AS (
    SELECT d.month_start, sum(f.recognized_revenue) AS revenue,
           count(DISTINCT f.order_id) AS orders
    FROM mart.fact_order_items f
    JOIN mart.dim_date d USING (date_key)
    WHERE f.status = 'delivered'
    GROUP BY d.month_start
), monthly AS (
    SELECT month_start, coalesce(revenue, 0) AS revenue, coalesce(orders, 0) AS orders
    FROM months LEFT JOIN sales USING (month_start)
), comparison AS (
    SELECT monthly.*, lag(revenue) OVER (ORDER BY month_start) AS prior
    FROM monthly
)
SELECT month_start, revenue, orders, round(revenue / nullif(orders, 0), 2) AS aov,
       round(100 * (revenue - prior) / nullif(prior, 0), 2) AS mom_pct
FROM comparison
ORDER BY month_start;
