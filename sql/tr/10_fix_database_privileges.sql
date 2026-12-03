-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/10_fix_database_privileges.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/10_fix_database_privileges.sql

-- =====================================================================
-- 10_fix_database_privileges.sql
-- Amaç: Geri yüklenen veritabanına orijinaliyle aynı veritabanı seviyesi
--       yetkileri vermek (bkz. 04_privileges.sql): varsayılan olarak
--       kimse bağlanamaz, yalnızca app_rw ve app_ro bağlanabilir.
-- Çalıştırma yeri: herhangi bir veritabanı (postgres olur), postgres kullanıcısı.
-- Kullanım: Dosyanın tamamını çalıştır (F5), sonra
--       09_after_restore_checks.sql dosyasını shop_recovery_restored'da tekrar çalıştır.
-- =====================================================================


-- Her rolün bağlanmasına izin veren varsayılanı kaldır.
REVOKE ALL ON DATABASE shop_recovery_restored FROM PUBLIC;

-- CONNECT'i yalnızca iki grup rolüne geri ver; giriş rolleri bunu,
-- orijinal veritabanında olduğu gibi üyelikleri üzerinden alır.
GRANT CONNECT ON DATABASE shop_recovery_restored TO app_rw, app_ro;
