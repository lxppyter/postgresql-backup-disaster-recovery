-- =====================================================================
-- 08_simulate_data_loss.sql
-- Purpose: Simulate a common accident: a DELETE without a WHERE clause.
--          Someone meant to delete the items of ONE order, but ran the
--          statement without its WHERE line, so every order item is gone.
-- Run in:  shop_recovery ONLY, as the postgres user.
--          The first project's database (shopdb) has a table with the
--          same name; the guard below stops the script there.
-- Usage:   Run the whole file (F5) once. This really deletes data.
--          The data comes back only through the restore in step r8.
-- Turkish version with learning notes: sql/tr/08_simulate_data_loss.sql
-- =====================================================================


-- The guard and the delete are in one DO block, so they succeed or fail
-- together: in any other database nothing is deleted.
DO $$
DECLARE
    deleted_rows bigint;
BEGIN
    IF current_database() <> 'shop_recovery' THEN
        RAISE EXCEPTION 'Wrong database: %. This script must run in shop_recovery.',
                        current_database();
    END IF;

    -- The accident. The intended statement was:
    --     DELETE FROM app.order_items WHERE order_id = 42;
    DELETE FROM app.order_items;

    GET DIAGNOSTICS deleted_rows = ROW_COUNT;
    RAISE NOTICE 'Deleted % rows from app.order_items.', deleted_rows;
END
$$;


-- The state after the accident, and the time it happened.
-- incident_time starts the recovery clock (RTO).
-- Orders still exist, but none of them has any item left.
SELECT now()                                        AS incident_time,
       (SELECT count(*) FROM app.orders)            AS orders_left,
       (SELECT count(*) FROM app.order_items)       AS order_items_left;
