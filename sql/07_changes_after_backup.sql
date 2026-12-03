-- =====================================================================
-- 07_changes_after_backup.sql
-- Purpose: Simulate normal business AFTER the backup was taken:
--          500 new paid orders with 2 items each. These rows are not in
--          the backup, so a restore from that backup will lose them.
--          Counting them later measures the real data loss (RPO).
-- Run in:  shop_recovery, as the postgres user.
-- Usage:   Run the whole file (F5) ONCE. Running it again adds another
--          500 orders and makes the expected numbers wrong.
-- Turkish version with learning notes: sql/tr/07_changes_after_backup.sql
-- =====================================================================


-- One statement inserts the orders and their items together.
-- new_orders: inserts 500 orders and returns their new ids.
--   created_at is left to its default, now(): the real time of the
--   insert, which is later than the backup start time.
--   Each order gets one Keyboard (450) and one Mouse (250), so its
--   total is known in advance: 700.
-- The main INSERT then adds the 2 items for each returned id.
WITH new_orders AS (
    INSERT INTO app.orders (customer_id, status, total_amount)
    SELECT 1 + g % 10000, 'paid', 700
    FROM generate_series(1, 500) AS g
    RETURNING id
)
INSERT INTO app.order_items (order_id, product_name, quantity, unit_price)
SELECT o.id, p.product_name, 1, p.unit_price
FROM new_orders AS o
CROSS JOIN (VALUES ('Keyboard', 450), ('Mouse', 250)) AS p (product_name, unit_price);


-- Summary of the rows written after the backup.
-- 100000 is the last order id recorded in the reference values (r3),
-- so every order with a higher id was created after the backup.
-- Times are shown in the session's time zone; "+00" means UTC.
SELECT count(*)                                   AS orders_after_backup,
       min(o.id)                                  AS first_new_order_id,
       max(o.id)                                  AS last_new_order_id,
       (SELECT count(*) FROM app.order_items AS i
        WHERE i.order_id > 100000)                AS items_after_backup,
       sum(o.total_amount)                        AS revenue_after_backup,
       min(o.created_at)                          AS first_created_at,
       max(o.created_at)                          AS last_created_at
FROM app.orders AS o
WHERE o.id > 100000;
