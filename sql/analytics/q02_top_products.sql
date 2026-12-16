-- 2. Top 5 products by net revenue **within each category** (use a ranking window function).
-- Delivered lines only. Rank selling products by exact revenue.
-- Product ID breaks ties so each category has at most five rows.
WITH sales AS (
    SELECT p.category, p.product_id, p.product_name, sum(f.recognized_revenue) AS revenue
    FROM mart.fact_order_items f
    JOIN mart.dim_product p USING (product_key)
    WHERE f.status = 'delivered'
    GROUP BY p.category, p.product_id, p.product_name
), ranked AS (
    SELECT sales.*, row_number() OVER (
        PARTITION BY category ORDER BY revenue DESC, product_id
    ) AS product_rank
    FROM sales
)
SELECT category, product_rank, product_id, product_name, revenue
FROM ranked WHERE product_rank <= 5
ORDER BY category, product_rank;
