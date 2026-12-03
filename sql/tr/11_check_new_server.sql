-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/11_check_new_server.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/11_check_new_server.sql

-- =====================================================================
-- 11_check_new_server.sql
-- Amaç: shop_recovery'yi İKİNCİ bir sunucuda yeniden kurduktan sonra
--       (önce globals dosyasındaki roller, sonra yedek) veri özetlerinin
--       göremediği şeyleri kontrol etmek: roller, üyelikler, sahiplik ve
--       yetkiler. Verinin kendisini 06_validate_recovery.sql kontrol eder.
-- Çalıştırma yeri: yeni sunucudaki shop_recovery, postgres kullanıcısı.
-- Kullanım: Dosyanın tamamını çalıştır (F5). TEK bir sonuç tablosu
--       döndürür ve yalnızca okur; hiçbir şeyi değiştirmez.
-- =====================================================================


-- 1) Roller: her uygulama rolü var mı, giriş yapabiliyor mu ve hangi
--    grubun üyesi? Eksik bir rol "MISSING" olarak görünür.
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

-- 2) Bu veritabanının veritabanı seviyesindeki yetkileri.
--    "NULL (defaults)", r8 adımındaki gibi PUBLIC'in bağlanabildiği anlamına gelir.
SELECT 2, 'database privileges',
       coalesce(d.datacl::text, 'NULL (defaults)')
FROM pg_database AS d
WHERE d.datname = current_database()

UNION ALL

SELECT 2, 'PUBLIC can connect',
       has_database_privilege('public', current_database(), 'CONNECT')::text

UNION ALL

-- 3) Sahiplik ve tablo yetkileri.
--    Roller yoksa geri yükleme sahipleri ve yetkileri ayarlayamaz:
--    tablolar o zaman geri yüklemeyi çalıştıran kullanıcıya ait olur.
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

-- Rol oid ile aranır; böylece eksik bir rol hata yerine
-- "role missing" sonucunu verir.
SELECT 3, 'app_ro can read app.orders',
       coalesce((SELECT has_table_privilege(r.oid, 'app.orders', 'SELECT')::text
                 FROM pg_roles AS r WHERE r.rolname = 'app_ro'), 'role missing')

UNION ALL

SELECT 3, 'app_rw can insert into app.orders',
       coalesce((SELECT has_table_privilege(r.oid, 'app.orders', 'INSERT')::text
                 FROM pg_roles AS r WHERE r.rolname = 'app_rw'), 'role missing')

ORDER BY section, check_name;
