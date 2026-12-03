-- =====================================================================
-- 10_fix_database_privileges.sql
-- Purpose: Give the restored database the same database-level
--          privileges as the original (see 04_privileges.sql):
--          nobody connects by default, only app_rw and app_ro may.
-- Run in:  any database (postgres is fine), as the postgres user.
-- Usage:   Run the whole file (F5), then run
--          09_after_restore_checks.sql again in shop_recovery_restored.
-- Turkish version with learning notes: sql/tr/10_fix_database_privileges.sql
-- =====================================================================


-- Remove the default that lets every role connect.
REVOKE ALL ON DATABASE shop_recovery_restored FROM PUBLIC;

-- Give CONNECT back only to the two group roles; login roles get it
-- through their membership, as in the original database.
GRANT CONNECT ON DATABASE shop_recovery_restored TO app_rw, app_ro;
