-- =====================================================================
-- 09_after_restore_checks.sql
-- Purpose: First steps after restoring the backup into the new, empty
--          database shop_recovery_restored:
--          1. refresh the planner statistics (they are not in the dump),
--          2. compare the database-level privileges of the restored
--             database with the original one.
-- Run in:  shop_recovery_restored, as the postgres user.
-- Usage:   Run the whole file (F5). Run it again after
--          10_fix_database_privileges.sql to see the fix.
-- Turkish version with learning notes: sql/tr/09_after_restore_checks.sql
-- =====================================================================


-- 1) Planner statistics.
-- pg_dump stores table data and definitions, but not the statistics
-- the planner uses to choose query plans. Until ANALYZE runs (or
-- autovacuum gets to it), the planner works with rough guesses.
-- ANALYZE without a table name covers every table in this database.
ANALYZE;


-- 2) Database-level privileges.
-- pg_database is a shared catalog, so both databases can be compared
-- from here. datacl holds the database privileges (CONNECT and others).
-- NULL means "built-in defaults", and the defaults let PUBLIC (every
-- role on the server) connect.
-- The restore filled the database with tables and table grants, but the
-- database itself was created by us, empty, with default privileges.
SELECT d.datname                                         AS database_name,
       pg_get_userbyid(d.datdba)                         AS owner,
       coalesce(d.datacl::text, 'NULL (defaults)')       AS database_privileges,
       has_database_privilege('public', d.oid, 'CONNECT') AS public_can_connect,
       d.datacl IS NOT DISTINCT FROM
           (SELECT o.datacl FROM pg_database AS o
            WHERE o.datname = 'shop_recovery')           AS same_as_original
FROM pg_database AS d
WHERE d.datname IN ('shop_recovery', 'shop_recovery_restored')
ORDER BY d.datname;
