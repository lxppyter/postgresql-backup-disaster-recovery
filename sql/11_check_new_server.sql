-- =====================================================================
-- 11_check_new_server.sql
-- Purpose: After rebuilding shop_recovery on a SECOND server (roles from
--          the globals file first, then the backup), check what the data
--          checksums cannot see: roles, memberships, ownership and
--          privileges. 06_validate_recovery.sql checks the data itself.
-- Run in:  shop_recovery on the new server, as the postgres user.
-- Usage:   Run the whole file (F5). It returns ONE result set and only
--          reads; it changes nothing.
-- Turkish version with learning notes: sql/tr/11_check_new_server.sql
-- =====================================================================


-- 1) Roles: does each application role exist, can it log in, and which
--    group is it a member of? A missing role shows "MISSING".
SELECT 1 AS section,
       'role ' || expected.rolname AS check_name,
       CASE
           WHEN r.oid IS NULL THEN 'MISSING'
           ELSE CASE WHEN r.rolcanlogin THEN 'login' ELSE 'no login' END
                || coalesce(', member of ' ||
                   (SELECT string_agg(g.rolname, ', ' ORDER BY g.rolname)
                    FROM pg_auth_members AS m
                    JOIN pg_roles AS g ON g.oid = m.roleid
                    WHERE m.member = r.oid), '')
       END AS result
FROM (VALUES ('shop_owner'), ('app_rw'), ('app_ro'),
             ('app_user'), ('report_user')) AS expected (rolname)
LEFT JOIN pg_roles AS r ON r.rolname = expected.rolname

UNION ALL

-- 2) Database-level privileges of this database.
--    "NULL (defaults)" means PUBLIC can connect, as in step r8.
SELECT 2, 'database privileges',
       coalesce(d.datacl::text, 'NULL (defaults)')
FROM pg_database AS d
WHERE d.datname = current_database()

UNION ALL

SELECT 2, 'PUBLIC can connect',
       has_database_privilege('public', current_database(), 'CONNECT')::text

UNION ALL

-- 3) Ownership and table privileges.
--    Without the roles, the restore cannot set owners and grants:
--    the tables then belong to the user who ran the restore.
SELECT 3, 'owner of schema app', pg_get_userbyid(n.nspowner)
FROM pg_namespace AS n
WHERE n.nspname = 'app'

UNION ALL

SELECT 3, 'tables in app not owned by shop_owner', count(*)::text
FROM pg_class AS c
WHERE c.relnamespace = 'app'::regnamespace
  AND c.relkind = 'r'
  AND pg_get_userbyid(c.relowner) <> 'shop_owner'

UNION ALL

-- The role is looked up by oid, so a missing role gives
-- "role missing" instead of an error.
SELECT 3, 'app_ro can read app.orders',
       coalesce((SELECT has_table_privilege(r.oid, 'app.orders', 'SELECT')::text
                 FROM pg_roles AS r WHERE r.rolname = 'app_ro'), 'role missing')

UNION ALL

SELECT 3, 'app_rw can insert into app.orders',
       coalesce((SELECT has_table_privilege(r.oid, 'app.orders', 'INSERT')::text
                 FROM pg_roles AS r WHERE r.rolname = 'app_rw'), 'role missing')

ORDER BY section, check_name;
