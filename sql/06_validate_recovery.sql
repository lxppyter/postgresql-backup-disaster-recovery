-- =====================================================================
-- 06_validate_recovery.sql
-- Purpose: Produce reference values that describe the data exactly:
--          row counts, content checksums, integrity checks and
--          identity positions. Run it at backup time, and again on the
--          restored database. If every value matches, the restore is
--          proven to be complete and correct.
-- Run in:  the database you want to check (shop_recovery, or later
--          shop_recovery_restored), as the postgres user.
-- Usage:   Run the whole file (F5). It returns ONE result set, because
--          pgAdmin shows only the result of the last statement.
--          This file only reads; it changes no data.
-- Turkish version with learning notes: sql/tr/06_validate_recovery.sql
-- =====================================================================


-- Fix the text format of dates and times for this session.
-- A checksum is calculated from the text of each row. A timestamptz is
-- printed in the session's time zone, so the same row would give a
-- different checksum under a different TimeZone or DateStyle setting.
SET TimeZone = 'UTC';
SET DateStyle = 'ISO, MDY';


WITH
-- 1) Row count and checksum per table.
--    t::text turns the whole row into one text value.
--    ORDER BY id makes the order fixed, so the checksum is repeatable.
table_checks AS (
    SELECT 'customers' AS table_name,
           count(*) AS row_count,
           md5(string_agg(t::text, '|' ORDER BY t.id)) AS checksum
    FROM app.customers AS t
    UNION ALL
    SELECT 'orders',
           count(*),
           md5(string_agg(t::text, '|' ORDER BY t.id))
    FROM app.orders AS t
    UNION ALL
    SELECT 'order_items',
           count(*),
           md5(string_agg(t::text, '|' ORDER BY t.id))
    FROM app.order_items AS t
),

-- 2) Integrity checks. Every value here should be 0.
--    Foreign keys and CHECK constraints should prevent these problems,
--    but a restore can skip constraints if it fails halfway, so we
--    check the data itself.
integrity AS (
    SELECT 'orphan order_items (no matching order)' AS check_name,
           count(*)::text AS result
    FROM app.order_items AS i
    LEFT JOIN app.orders AS o ON o.id = i.order_id
    WHERE o.id IS NULL
    UNION ALL
    SELECT 'orphan orders (no matching customer)',
           count(*)::text
    FROM app.orders AS o
    LEFT JOIN app.customers AS c ON c.id = o.customer_id
    WHERE c.id IS NULL
    UNION ALL
    SELECT 'orders with a wrong total',
           count(*)::text
    FROM app.orders AS o
    JOIN (SELECT order_id, sum(quantity * unit_price) AS total
          FROM app.order_items
          GROUP BY order_id) AS s ON s.order_id = o.id
    WHERE o.total_amount <> s.total
),

-- 3) Identity positions: the last value each id sequence handed out.
--    After a restore they must not be lower than before; otherwise the
--    next INSERT would try to reuse an existing id and fail.
sequences AS (
    SELECT 'last id: ' || sequencename AS check_name,
           coalesce(last_value::text, 'not used yet') AS result
    FROM pg_sequences
    WHERE schemaname = 'app'
)

-- One result set: easy to screenshot and compare line by line.
SELECT 1 AS section, table_name || ' rows' AS check_name, row_count::text AS result
FROM table_checks
UNION ALL
SELECT 2, table_name || ' checksum', checksum
FROM table_checks
UNION ALL
SELECT 3, check_name, result
FROM integrity
UNION ALL
SELECT 4, check_name, result
FROM sequences
ORDER BY section, check_name;
