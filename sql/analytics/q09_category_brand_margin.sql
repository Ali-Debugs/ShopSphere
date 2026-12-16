-- 9. Gross margin and margin % by category and brand; flag anything with margin below 15%.
-- Delivered line margins are weighted by revenue. Keep unknown brands together per category.
-- Compare exact totals before rounding. Zero revenue leaves both percentage and flag undefined.
WITH totals AS (
    SELECT p.category, p.brand, sum(f.recognized_revenue) AS revenue,
           sum(f.recognized_margin) AS gross_margin
    FROM mart.fact_order_items f
    JOIN mart.dim_product p USING (product_key)
    WHERE f.status = 'delivered'
    GROUP BY p.category, p.brand
)
SELECT category, brand, revenue, gross_margin,
       round(100 * gross_margin / nullif(revenue, 0), 2) AS margin_pct,
       CASE WHEN revenue <> 0 THEN gross_margin < 0.15 * revenue END AS below_15_pct
FROM totals ORDER BY category, brand NULLS LAST;
