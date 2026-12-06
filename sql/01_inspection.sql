-- Database inspection queries (read-only).
-- Run with:  docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"'
-- or feed the file:  docker compose exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < sql/01_inspection.sql

-- ---------- psql meta-commands (type them interactively) ----------
-- \dt                 list tables
-- \d customers        columns, indexes, constraints of one table
-- \di                 list indexes
-- \l                  list databases
-- \conninfo           current connection
-- \x                  toggle expanded output
-- \q                  quit

-- ---------- Basics from the project brief ----------
SELECT * FROM customers LIMIT 20;
SELECT * FROM products LIMIT 20;
SELECT COUNT(*) FROM orders;

SELECT DATE(created_at) AS order_date,
       COUNT(*)          AS total_orders
FROM orders
GROUP BY DATE(created_at)
ORDER BY order_date;

-- ---------- Tables, schemas, columns ----------
SELECT table_schema, table_name
FROM information_schema.tables
WHERE table_schema = 'public'
ORDER BY table_name;

SELECT table_name, column_name, data_type, is_nullable
FROM information_schema.columns
WHERE table_schema = 'public'
ORDER BY table_name, ordinal_position;

-- ---------- Constraints (PK / FK / UNIQUE / CHECK) ----------
SELECT conrelid::regclass AS table_name, conname, contype, pg_get_constraintdef(oid) AS definition
FROM pg_constraint
WHERE connamespace = 'public'::regnamespace
ORDER BY 1, 2;

-- ---------- Indexes ----------
SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
ORDER BY tablename, indexname;

-- Which indexes are actually used? (idx_scan = 0 means never used since stats reset)
SELECT relname AS table_name, indexrelname AS index_name, idx_scan
FROM pg_stat_user_indexes
ORDER BY idx_scan DESC;

-- ---------- Sizes and statistics ----------
SELECT pg_size_pretty(pg_database_size(current_database())) AS database_size;

SELECT relname AS table_name,
       n_live_tup AS approx_rows,
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_stat_user_tables
ORDER BY pg_total_relation_size(relid) DESC;

-- Exact row count of every table
SELECT 'categories' AS table_name, COUNT(*) FROM categories
UNION ALL SELECT 'customers', COUNT(*) FROM customers
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items;

-- Current activity / connections
SELECT state, COUNT(*) FROM pg_stat_activity WHERE datname = current_database() GROUP BY state;

-- Applied Alembic migration
SELECT * FROM alembic_version;
