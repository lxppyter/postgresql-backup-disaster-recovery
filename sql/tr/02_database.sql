-- Türkçe açıklamalı öğrenme kopyası.
-- Kod, sql/02_database.sql dosyasıyla aynıdır; yalnızca açıklamalar Türkçedir.
-- English version: sql/02_database.sql

-- =====================================================================
-- 02_database.sql
-- Amaç: Yedekleme ve kurtarma testleri için shop_recovery
--       veritabanını oluşturmak.
-- Çalıştırma yeri: postgres veritabanı, postgres kullanıcısı.
-- Komutu tek başına çalıştır: CREATE DATABASE bir transaction
-- bloğu içinde çalışamaz.
-- =====================================================================

CREATE DATABASE shop_recovery;
