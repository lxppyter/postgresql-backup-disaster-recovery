-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/08_simulate_data_loss.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/08_simulate_data_loss.sql

-- =====================================================================
-- 08_simulate_data_loss.sql
-- Amaç: Sık görülen bir kazayı canlandırmak: WHERE'i unutulmuş bir DELETE.
--       Biri TEK bir siparişin satırlarını silmek istedi ama komutu WHERE
--       satırı olmadan çalıştırdı; bütün sipariş satırları gitti.
-- Çalıştırma yeri: YALNIZCA shop_recovery, postgres kullanıcısı.
--       İlk projenin veritabanında (shopdb) aynı isimli bir tablo var;
--       aşağıdaki koruma script'i orada durdurur.
-- Kullanım: Dosyanın tamamını bir kez çalıştır (F5). Bu gerçekten veri siler.
--       Veri yalnızca r8 adımındaki geri yükleme ile geri gelir.
-- =====================================================================


-- Koruma ve silme aynı DO bloğundadır; birlikte başarılı olur ya da
-- birlikte başarısız olur: başka bir veritabanında hiçbir şey silinmez.
DO $$
DECLARE
    deleted_rows bigint;
BEGIN
    IF current_database() <> 'shop_recovery' THEN
        RAISE EXCEPTION 'Wrong database: %. This script must run in shop_recovery.',
                        current_database();
    END IF;

    -- Kaza. Çalıştırılmak istenen komut şuydu:
    --     DELETE FROM app.order_items WHERE order_id = 42;
    DELETE FROM app.order_items;

    GET DIAGNOSTICS deleted_rows = ROW_COUNT;
    RAISE NOTICE 'Deleted % rows from app.order_items.', deleted_rows;
END
$$;


-- Kazadan sonraki durum ve kazanın zamanı.
-- incident_time, kurtarma saatini (RTO) başlatır.
-- Siparişler hâlâ duruyor, ama hiçbirinin satırı kalmadı.
SELECT now()                                        AS incident_time,
       (SELECT count(*) FROM app.orders)            AS orders_left,
       (SELECT count(*) FROM app.order_items)       AS order_items_left;
