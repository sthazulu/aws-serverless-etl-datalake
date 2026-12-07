-- Athena queries for the curated orders table.
-- Workgroup: orders-etl-wg. Database: orders_etl_db (default ProjectName; dashes in ProjectName become underscores).

-- 1. Revenue by month
SELECT order_month,
       COUNT(*)           AS orders,
       SUM(total_amount)  AS revenue
FROM orders_etl_db.orders_curated
GROUP BY order_month
ORDER BY order_month;

-- 2. Top products by revenue
SELECT product,
       SUM(quantity)      AS units,
       SUM(total_amount)  AS revenue
FROM orders_etl_db.orders_curated
GROUP BY product
ORDER BY revenue DESC;

-- 3. Revenue by country for one month (partition filter limits the data scanned)
SELECT country, SUM(total_amount) AS revenue
FROM orders_etl_db.orders_curated
WHERE order_month = '2026-03'
GROUP BY country
ORDER BY revenue DESC;

-- 4. Column-level security check. As the data engineer this works.
--    As the analyst role it fails, because Lake Formation excludes customer_email.
SELECT order_id, customer_email FROM orders_etl_db.orders_curated LIMIT 5;
