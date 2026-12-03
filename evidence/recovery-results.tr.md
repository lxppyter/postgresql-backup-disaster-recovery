# Kurtarma Sonuçları

🇬🇧 [English](recovery-results.md) | 🇹🇷 **Türkçe**

Yedekleme ve kurtarma çalışmasının ölçümleri. Her bölüm, ilgili adım yapıldıkça doldurulur.

## 1. Yedek anındaki referans değerler

`shop_recovery` veritabanında [`sql/tr/06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) ile alındı. Ekran görüntüsü: [`03_validation_baseline.png`](03_validation_baseline.png)

| Kontrol | Değer |
| ------- | ----- |
| customers satır | 10.000 |
| orders satır | 100.000 |
| order_items satır | 250.000 |
| customers özeti | `a338937201b03ac0d1df7ab5838a361d` |
| orders özeti | `3820602d46bcfab165a90e380bdde5a1` |
| order_items özeti | `693f771294d8d89b63e8ed1af5dc45dd` |
| Bütünlük kontrolleri (3) | hepsi 0 |
| Son id'ler (customers / orders / order_items) | 10.000 / 100.000 / 250.000 |

## 2. Yedek

Ekran görüntüleri: [`04_backup_settings.png`](04_backup_settings.png), [`04_backup_completed.png`](04_backup_completed.png)

| Öğe | Değer |
| --- | ----- |
| Araç | pgAdmin 4 *Backup...* (`pg_dump` 18) |
| Format | Custom (`-Fc`, sıkıştırılmış) |
| Başlangıç | 2026-12-03 18:41:54 (yerel saat) |
| Süre | 0,66 sn |
| Veritabanı boyutu | 49 MB |
| Yedek dosyası boyutu | 2,48 MB |
| Saklama yeri | Repo dışında |

Yedek, veritabanından yaklaşık 20 kat küçük: indeksler yalnızca tanım olarak saklanır ve geri yüklemede yeniden kurulur, tablo sayfalarındaki boş alan kopyalanmaz ve tekrarlı test verisi iyi sıkışır.

## 3. Henüz ölçülecekler

| Öğe | Adım |
| --- | ---- |
| Rol (globals) yedeği | r5 |
| Yedekten sonra eklenen satırlar | r6 |
| Kontrollü veri kaybı | r7 |
| Geri yükleme süresi | r8 |
| Referans değerlerle karşılaştırma | r9 |
| Kaybolan satırlar (RPO) ve toplam kurtarma süresi (RTO) | r9 |
