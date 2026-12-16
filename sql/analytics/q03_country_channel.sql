-- 3. Net revenue and order count by country and channel.
-- Delivered orders only. Use the customer country effective at purchase.
-- Count orders once within each country and channel, summing each line once.
SELECT c.address_country AS country, f.channel,
       sum(f.recognized_revenue) AS revenue, count(DISTINCT f.order_id) AS orders
FROM mart.fact_order_items f
JOIN mart.dim_customer c USING (customer_key)
WHERE f.status = 'delivered'
GROUP BY c.address_country, f.channel
ORDER BY country, channel;
