-- SQL exercises on the CloudShop schema. Run them in a TRANSACTION you can roll back:
--   BEGIN;  ...experiment...  ROLLBACK;   (or COMMIT; to keep the changes)

-- ============ SELECT / WHERE / ORDER BY ============
SELECT id, first_name, last_name, email FROM customers WHERE country = 'France' ORDER BY last_name;

-- ============ INSERT ============
INSERT INTO customers (first_name, last_name, email, country)
VALUES ('Grace', 'Hopper', 'grace.hopper@example.com', 'France')
RETURNING id, email;

-- ============ UPDATE ============
UPDATE customers SET country = 'Canada' WHERE email = 'grace.hopper@example.com' RETURNING id, country;

-- ============ DELETE ============
-- Fails (on purpose) for a customer that has orders: FK is ON DELETE RESTRICT.
DELETE FROM customers WHERE email = 'grace.hopper@example.com';

-- ============ JOIN ============
SELECT o.id AS order_id, c.email, o.status, o.total_amount
FROM orders o
JOIN customers c ON c.id = o.customer_id
ORDER BY o.created_at DESC
LIMIT 10;

-- LEFT JOIN: customers that never ordered
SELECT c.id, c.email
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.id
WHERE o.id IS NULL;

-- Order lines with product names (3-table join)
SELECT o.id, p.name, oi.quantity, oi.unit_price, oi.quantity * oi.unit_price AS line_total
FROM order_items oi
JOIN orders o   ON o.id = oi.order_id
JOIN products p ON p.id = oi.product_id
ORDER BY o.id, p.name
LIMIT 20;

-- ============ GROUP BY / COUNT / SUM / AVG ============
SELECT status, COUNT(*) AS orders, SUM(total_amount) AS revenue, ROUND(AVG(total_amount), 2) AS avg_order
FROM orders
GROUP BY status
ORDER BY revenue DESC;

SELECT cat.name AS category, COUNT(p.id) AS products, ROUND(AVG(p.price), 2) AS avg_price
FROM categories cat
LEFT JOIN products p ON p.category_id = cat.id
GROUP BY cat.name
HAVING COUNT(p.id) > 0
ORDER BY avg_price DESC;

-- ============ Subqueries ============
-- Customers whose total spend is above the average customer spend
SELECT c.email, SUM(o.total_amount) AS spent
FROM customers c
JOIN orders o ON o.customer_id = c.id
GROUP BY c.email
HAVING SUM(o.total_amount) > (
    SELECT AVG(per_customer) FROM (
        SELECT SUM(total_amount) AS per_customer FROM orders GROUP BY customer_id
    ) t
)
ORDER BY spent DESC;

-- Products never ordered
SELECT id, name FROM products WHERE id NOT IN (SELECT DISTINCT product_id FROM order_items);

-- ============ Indexes ============
-- 1) See the plan WITHOUT an index on a non-indexed column
EXPLAIN ANALYZE SELECT * FROM products WHERE name = 'Pro Books item 1';
-- 2) Create the index (CONCURRENTLY cannot run inside a transaction block)
CREATE INDEX IF NOT EXISTS ix_products_name ON products (name);
-- 3) Compare the plan (on tiny tables PostgreSQL may still prefer a sequential scan)
EXPLAIN ANALYZE SELECT * FROM products WHERE name = 'Pro Books item 1';
-- 4) Clean up the exercise index
DROP INDEX IF EXISTS ix_products_name;
