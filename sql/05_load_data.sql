-- =====================================================================
-- 05_load_data.sql
-- Purpose: Load a larger synthetic data set for the backup tests:
--          10,000 customers, 100,000 orders and 250,000 order items.
-- Run in:  shop_recovery database, as the postgres user.
-- Usage:   Run the INSERT and UPDATE statements together (F5).
--          Then run the VACUUM statement at the end on its own.
-- Turkish version with learning notes: sql/tr/05_load_data.sql
--
-- The data is deterministic: there is no random() and no now().
-- Every run produces exactly the same rows, so anyone who rebuilds
-- the project gets the same counts and the same checksums.
-- =====================================================================


-- 1) 10,000 customers
--    example.com is a domain reserved for examples.
INSERT INTO app.customers (full_name, email, city, created_at)
SELECT 'Test Customer ' || g,
       'customer' || g || '@example.com',
       (ARRAY['Istanbul', 'Ankara', 'Izmir', 'Bursa', 'Antalya'])[1 + g % 5],
       timestamptz '2025-01-01 00:00:00+00' + g * interval '1 minute'
FROM generate_series(1, 10000) AS g;


-- 2) 100,000 orders, spread evenly across the customers
--    Customer ids start at 1 because the table is new and empty.
INSERT INTO app.orders (customer_id, status, created_at)
SELECT 1 + g % 10000,
       (ARRAY['pending', 'paid', 'shipped', 'cancelled'])[1 + g % 4],
       timestamptz '2025-06-01 00:00:00+00' + g * interval '5 minutes'
FROM generate_series(1, 100000) AS g;


-- 3) 1 to 4 items per order: 250,000 items in total
--    (order id % 4) is 0, 1, 2 or 3 equally often, so the average is 2.5.
INSERT INTO app.order_items (order_id, product_name, quantity, unit_price)
SELECT o.id,
       (ARRAY['Keyboard', 'Mouse', 'Monitor', 'Headset', 'Webcam'])[1 + (o.id + i) % 5],
       1 + (o.id + i) % 3,
       (ARRAY[450, 250, 3200, 900, 1100])[1 + (o.id + i) % 5]
FROM app.orders AS o
CROSS JOIN generate_series(1, 1 + o.id % 4) AS i;


-- 4) Calculate each order's total from its items
--    Note: this UPDATE rewrites all 100,000 orders, so it leaves
--    100,000 dead tuples behind (see the first project, lesson 9).
UPDATE app.orders AS o
SET total_amount = s.total
FROM (SELECT order_id, sum(quantity * unit_price) AS total
      FROM app.order_items
      GROUP BY order_id) AS s
WHERE s.order_id = o.id;


-- 5) Check the row counts
SELECT (SELECT count(*) FROM app.customers)   AS customers,
       (SELECT count(*) FROM app.orders)      AS orders,
       (SELECT count(*) FROM app.order_items) AS order_items;
-- Expected: 10000 | 100000 | 250000


-- 6) Clean up the dead tuples and refresh the planner statistics.
--    Run this statement ON ITS OWN: VACUUM cannot run inside a
--    transaction block, and pgAdmin sends a multi-statement selection
--    as one transaction.
VACUUM (ANALYZE) app.customers, app.orders, app.order_items;
