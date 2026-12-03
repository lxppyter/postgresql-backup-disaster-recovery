-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/09_after_restore_checks.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/09_after_restore_checks.sql

-- =====================================================================
-- 09_after_restore_checks.sql
-- Amaç: Yedeği yeni ve boş shop_recovery_restored veritabanına geri
--       yükledikten sonraki ilk adımlar:
--       1. planlayıcı istatistiklerini yenilemek (dump'ta yoklar),
--       2. geri yüklenen veritabanının veritabanı seviyesindeki
--          yetkilerini orijinal veritabanıyla karşılaştırmak.
-- Çalıştırma yeri: shop_recovery_restored, postgres kullanıcısı.
-- Kullanım: Dosyanın tamamını çalıştır (F5). Düzeltmeyi görmek için
--       10_fix_database_privileges.sql dosyasından sonra tekrar çalıştır.
-- =====================================================================


-- 1) Planlayıcı istatistikleri.
-- pg_dump tablo verisini ve tanımları saklar, ama planlayıcının sorgu
-- planı seçerken kullandığı istatistikleri saklamaz. ANALYZE çalışana
-- (ya da autovacuum sıra getirene) kadar planlayıcı kaba tahminlerle çalışır.
-- Tablo adı verilmeyen ANALYZE bu veritabanındaki her tabloyu kapsar.
ANALYZE;


-- 2) Veritabanı seviyesindeki yetkiler.
-- pg_database ortak bir katalogdur; bu yüzden iki veritabanı buradan
-- karşılaştırılabilir. datacl veritabanı yetkilerini (CONNECT ve diğerleri) tutar.
-- NULL "yerleşik varsayılanlar" demektir ve varsayılanlar PUBLIC'in
-- (sunucudaki her rolün) bağlanmasına izin verir.
-- Geri yükleme veritabanını tablolarla ve tablo yetkileriyle doldurdu, ama
-- veritabanının kendisini biz boş ve varsayılan yetkilerle oluşturduk.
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
