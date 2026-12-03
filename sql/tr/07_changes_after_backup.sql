-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/07_changes_after_backup.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/07_changes_after_backup.sql

-- =====================================================================
-- 07_changes_after_backup.sql
-- Amaç: Yedek ALINDIKTAN SONRA devam eden normal işi canlandırmak:
--       her biri 2 ürünlü 500 yeni ödenmiş sipariş. Bu satırlar yedekte
--       yok; bu yüzden o yedekten yapılan geri yükleme onları kaybeder.
--       Sonradan bunları saymak, gerçek veri kaybını (RPO) ölçer.
-- Çalıştırma yeri: shop_recovery, postgres kullanıcısı.
-- Kullanım: Dosyanın tamamını BİR KEZ çalıştır (F5). Tekrar çalıştırmak
--       500 sipariş daha ekler ve beklenen sayıları bozar.
-- =====================================================================


-- Tek bir komut siparişleri ve ürün satırlarını birlikte ekler.
-- new_orders: 500 sipariş ekler ve yeni id'lerini döndürür.
--   created_at varsayılan değerine, now()'a bırakılır: eklemenin gerçek
--   zamanı. Bu zaman yedeğin başlangıç saatinden sonradır.
--   Her siparişte bir Keyboard (450) ve bir Mouse (250) var; bu yüzden
--   toplamı baştan bellidir: 700.
-- Ana INSERT, dönen her id için 2 ürün satırını ekler.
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


-- Yedekten sonra yazılan satırların özeti.
-- 100000, referans değerlerde (r3) kaydedilen son sipariş id'sidir;
-- bu yüzden daha büyük id'li her sipariş yedekten sonra oluşturuldu.
-- Saatler oturumun saat diliminde gösterilir; "+00" UTC demektir.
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
