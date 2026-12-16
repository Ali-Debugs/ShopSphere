-- 4. Monthly customer **cohort retention**: by first-order month, % of customers who ordered again in months 1–6.
-- First delivered month defines membership. Count each natural customer once per month.
-- The source ingestion watermark is exclusive (generator loads through the previous day).
-- Only completed follow-up months are observable. Cohort size remains fixed.
WITH coverage AS (
    SELECT max(order_ingested_at) AS cutoff FROM mart.fact_order_items
), purchases AS (
    SELECT DISTINCT c.customer_id, d.month_start
    FROM mart.fact_order_items f
    JOIN mart.dim_customer c USING (customer_key)
    JOIN mart.dim_date d USING (date_key)
    WHERE f.status = 'delivered'
), members AS (
    SELECT customer_id, min(month_start) AS cohort_month
    FROM purchases GROUP BY customer_id
), follow_up AS (
    SELECT m.cohort_month, n AS month_number, count(*) AS cohort_size,
           (m.cohort_month + (n + 1) * interval '1 month') <= coverage.cutoff AS observed,
           count(p.customer_id) AS active
    FROM members m CROSS JOIN generate_series(1, 6) AS offsets(n)
    CROSS JOIN coverage
    LEFT JOIN purchases p ON p.customer_id = m.customer_id
        AND p.month_start = m.cohort_month + n * interval '1 month'
    GROUP BY m.cohort_month, n, coverage.cutoff
)
SELECT cohort_month, month_number, cohort_size, observed,
       CASE WHEN observed THEN active END AS retained_customers,
       CASE WHEN observed THEN round(100.0 * active / cohort_size, 2) END AS retention_pct
FROM follow_up
ORDER BY cohort_month, month_number;
