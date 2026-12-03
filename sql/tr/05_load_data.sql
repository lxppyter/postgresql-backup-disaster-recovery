-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/05_load_data.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/05_load_data.sql

-- =====================================================================
-- 05_load_data.sql
-- Amaç: Yedekleme testleri için daha büyük bir yapay veri seti yüklemek:
--       10.000 müşteri, 100.000 sipariş ve 250.000 sipariş satırı.
-- Çalıştırma yeri: shop_recovery veritabanı, postgres kullanıcısı.
-- Kullanım: INSERT ve UPDATE komutlarını birlikte çalıştır (F5).
--           Sondaki VACUUM komutunu ise tek başına çalıştır.
--
-- Veri deterministiktir: random() ve now() kullanılmaz.
-- Her çalıştırma birebir aynı satırları üretir. Böylece projeyi
-- yeniden kuran herkes aynı sayıları ve aynı özetleri (checksum) alır.
-- =====================================================================


-- 1) 10.000 müşteri
--    example.com, örnekler için ayrılmış bir alan adıdır.
INSERT INTO app.customers (full_name, email, city, created_at)
SELECT 'Test Customer ' || g,
       'customer' || g || '@example.com',
       (ARRAY['Istanbul', 'Ankara', 'Izmir', 'Bursa', 'Antalya'])[1 + g % 5],
       timestamptz '2025-01-01 00:00:00+00' + g * interval '1 minute'
FROM generate_series(1, 10000) AS g;


-- 2) 100.000 sipariş, müşterilere eşit dağıtılır
--    Tablo yeni ve boş olduğu için müşteri id'leri 1'den başlar.
INSERT INTO app.orders (customer_id, status, created_at)
SELECT 1 + g % 10000,
       (ARRAY['pending', 'paid', 'shipped', 'cancelled'])[1 + g % 4],
       timestamptz '2025-06-01 00:00:00+00' + g * interval '5 minutes'
FROM generate_series(1, 100000) AS g;


-- 3) Her siparişe 1 ile 4 arasında satır: toplam 250.000 satır
--    (sipariş id % 4) değeri 0, 1, 2 ve 3'ü eşit sıklıkta verir; ortalama 2,5 olur.
INSERT INTO app.order_items (order_id, product_name, quantity, unit_price)
SELECT o.id,
       (ARRAY['Keyboard', 'Mouse', 'Monitor', 'Headset', 'Webcam'])[1 + (o.id + i) % 5],
       1 + (o.id + i) % 3,
       (ARRAY[450, 250, 3200, 900, 1100])[1 + (o.id + i) % 5]
FROM app.orders AS o
CROSS JOIN generate_series(1, 1 + o.id % 4) AS i;


-- 4) Her siparişin toplamını satırlarından hesapla
--    Not: Bu UPDATE 100.000 siparişin hepsini yeniden yazar ve geride
--    100.000 ölü satır (dead tuple) bırakır (ilk projede ders 9).
UPDATE app.orders AS o
SET total_amount = s.total
FROM (SELECT order_id, sum(quantity * unit_price) AS total
      FROM app.order_items
      GROUP BY order_id) AS s
WHERE s.order_id = o.id;


-- 5) Satır sayılarını kontrol et
SELECT (SELECT count(*) FROM app.customers)   AS customers,
       (SELECT count(*) FROM app.orders)      AS orders,
       (SELECT count(*) FROM app.order_items) AS order_items;
-- Beklenen: 10000 | 100000 | 250000


-- 6) Ölü satırları temizle ve planlayıcı istatistiklerini yenile.
--    Bu komutu TEK BAŞINA çalıştır: VACUUM bir transaction bloğu içinde
--    çalışamaz ve pgAdmin birden fazla komut içeren bir seçimi tek
--    transaction olarak gönderir.
VACUUM (ANALYZE) app.customers, app.orders, app.order_items;
