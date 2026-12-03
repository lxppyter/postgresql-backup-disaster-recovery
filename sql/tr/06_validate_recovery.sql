-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/06_validate_recovery.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/06_validate_recovery.sql

-- =====================================================================
-- 06_validate_recovery.sql
-- Amaç: Veriyi tam olarak tarif eden referans değerler üretmek:
--       satır sayıları, içerik özetleri (checksum), bütünlük kontrolleri
--       ve identity konumları. Yedek anında çalıştır, sonra geri yüklenen
--       veritabanında tekrar çalıştır. Bütün değerler aynıysa geri
--       yüklemenin eksiksiz ve doğru olduğu kanıtlanmış olur.
-- Çalıştırma yeri: kontrol etmek istediğin veritabanı (shop_recovery,
--       sonra shop_recovery_restored), postgres kullanıcısı.
-- Kullanım: Dosyanın tamamını çalıştır (F5). TEK bir sonuç tablosu
--       döndürür, çünkü pgAdmin yalnızca son komutun sonucunu gösterir.
--       Bu dosya yalnızca okur; hiçbir veriyi değiştirmez.
-- =====================================================================


-- Bu oturum için tarih ve saatlerin metin biçimini sabitle.
-- Özet (checksum), her satırın metninden hesaplanır. timestamptz değeri
-- oturumun saat dilimine göre yazılır; bu yüzden farklı bir TimeZone veya
-- DateStyle ayarında aynı satır farklı bir özet verirdi.
SET TimeZone = 'UTC';
SET DateStyle = 'ISO, MDY';


WITH
-- 1) Tablo başına satır sayısı ve özet.
--    t::text bütün satırı tek bir metne çevirir.
--    ORDER BY id sırayı sabitler; böylece özet tekrarlanabilir olur.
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

-- 2) Bütünlük kontrolleri. Buradaki her değer 0 olmalı.
--    Foreign key ve CHECK kısıtları bu sorunları engellemeli; ama yarıda
--    kalan bir geri yükleme kısıtları atlayabilir. Bu yüzden verinin
--    kendisini kontrol ediyoruz.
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

-- 3) Identity konumları: her id sequence'inin verdiği son değer.
--    Geri yüklemeden sonra öncekinden düşük olmamalı; aksi halde
--    sonraki INSERT var olan bir id'yi tekrar kullanmaya çalışır ve hata verir.
sequences AS (
    SELECT 'last id: ' || sequencename AS check_name,
           coalesce(last_value::text, 'not used yet') AS result
    FROM pg_sequences
    WHERE schemaname = 'app'
)

-- Tek sonuç tablosu: ekran görüntüsü almak ve satır satır karşılaştırmak kolay.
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
