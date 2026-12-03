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

## 3. Rol yedeği (globals)

Ekran görüntüsü: [`05_globals_completed.png`](05_globals_completed.png)

| Öğe | Değer |
| --- | ----- |
| Araç | pgAdmin 4 *Backup Globals...* (`pg_dumpall --globals-only`) |
| Başlangıç | 2026-12-03 19:05:39 (yerel saat) |
| Süre | 0,11 sn |
| İçerik | Bütün sunucunun rolleri, rol üyelikleri ve rol ayarları; parolalar SCRAM-SHA-256 hash olarak |
| Saklama yeri | Repo dışında, veritabanı yedeğinin yanında |

Dosya commit edilmez ve içeriği hiçbir ekran görüntüsünde gösterilmez, çünkü `postgres` dahil her rolün parola hash'ini içerir.

## 4. Yedekten sonraki değişiklikler

[`sql/tr/07_changes_after_backup.sql`](../sql/tr/07_changes_after_backup.sql) ile yazıldı. Ekran görüntüsü: [`06_changes_after_backup.png`](06_changes_after_backup.png)

| Öğe | Değer |
| --- | ----- |
| Yeni siparişler | 500 (id 100.001 – 100.500) |
| Yeni sipariş satırları | 1.000 |
| Yeni siparişlerin tutarı | 350.000,00 |
| Yazılma zamanı | 2026-12-03 16:16:55 UTC (yerel saatle 19:16:55), yedeğin başlamasından yaklaşık 35 dakika sonra |

500 siparişin hepsinin `created_at` değeri aynı, çünkü `now()` transaction'ın başlangıç zamanını döndürür ve eklemenin tamamı tek bir transaction'da çalıştı.

Bu satırlar yedekte **yok**. O yedekten yapılan geri yükleme onları kaybeder: RPO'nun anlattığı veri kaybı budur.

## 5. Veri kaybı (olay)

[`sql/tr/08_simulate_data_loss.sql`](../sql/tr/08_simulate_data_loss.sql) ile oluşturuldu. Ekran görüntüsü: [`07_data_loss.png`](07_data_loss.png)

| Öğe | Değer |
| --- | ----- |
| Olay | `DELETE FROM app.order_items;` komutu `WHERE` olmadan çalıştırıldı |
| Olay zamanı | 2026-12-03 16:58:20 UTC (yerel saatle 19:58:20); kurtarma saati (RTO) burada başlar |
| Silinen satırlar | 251.000 sipariş satırı (hepsi) |
| Kalan satırlar | 100.500 sipariş, 0 sipariş satırı |

Doğrulama sorgusunun bütünlük kontrolleri bunu yakalamazdı: hiç satır kalmadığı için sayılacak sahipsiz satır ya da yanlış toplam da yok. Kaybı yalnızca satır sayıları ve özetler gösterir.

## 6. Geri yükleme

Yeni ve boş `shop_recovery_restored` veritabanına geri yüklendi; hasarlı `shop_recovery` olduğu gibi bırakıldı. Ekran görüntüleri: [`08_restore_completed.png`](08_restore_completed.png), [`08_privileges_before_fix.png`](08_privileges_before_fix.png), [`08_privileges_after_fix.png`](08_privileges_after_fix.png)

| Öğe | Değer |
| --- | ----- |
| Araç | pgAdmin 4 *Restore...* (`pg_restore` 18) |
| Başlangıç | 2026-12-03 20:05:49 yerel saat (17:05:49 UTC), olaydan yaklaşık 7,5 dakika sonra |
| Süre | 0,69 sn |
| Geri yüklemeden sonra planlayıcı istatistikleri | yok (dump'ta bulunmaz); [`09_after_restore_checks.sql`](../sql/tr/09_after_restore_checks.sql) içindeki `ANALYZE` ile yenilendi |
| Geri yüklemeden sonra veritabanı yetkileri | `NULL` (varsayılanlar): **PUBLIC bağlanabiliyordu** |
| Düzeltmeden sonra veritabanı yetkileri | orijinaliyle aynı, PUBLIC bağlanamıyor ([`10_fix_database_privileges.sql`](../sql/tr/10_fix_database_privileges.sql)) |

Geri yüklemenin kendisi bir saniyeden kısa sürdü. Olay ile geri yükleme arasındaki sürenin neredeyse tamamı insan adımlarına gitti: fark etmek, karar vermek, veritabanını oluşturmak ve pencereyi doldurmak.

## 7. Referans değerlerle karşılaştırma

[`sql/tr/06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) bu sefer `shop_recovery_restored`'da tekrar çalıştırıldı. Ekran görüntüsü: [`09_validation_restored.png`](09_validation_restored.png)

**Sonuç: 12 değerin hepsi 1. bölümdeki referans değerlerle aynı**: satır sayıları, üç özet, üç bütünlük kontrolü ve üç identity konumu. Geri yüklenen veritabanı, veritabanının yedek anındaki halinin birebir kopyası.

Doğrulama zamanı: 2026-12-03 17:26:42 UTC (yerel saatle 20:26:42).

## 8. RPO ve RTO

### Kaybedilen veri (RPO)

| Öğe | Değer |
| --- | ----- |
| Yedeğin kapsamadığı zaman aralığı | Yerel saatle 18:41:54 → 19:58:20: **1 sa 16 dk 26 sn** (yedeğin başlangıcı → olay) |
| Kaybolan siparişler | **500** (id 100.001 – 100.500), tutar 350.000,00 |
| Kaybolan sipariş satırları | **1.000** |
| Kurtarılan sipariş satırları | 251.000'in 250.000'i |

Kaybolan 500 sipariş, hasarlı `shop_recovery`'de hâlâ duruyor; yalnızca satırları silindi. Sipariş kayıtları geri yüklenen veritabanına kopyalanabilir, ama satırları kalıcı olarak kayıp: yedekten sonra yazıldılar ve olayda silindiler.

### Kurtarma süresi (RTO)

| Aşama | Başlangıç → bitiş (UTC) | Süre |
| ----- | ----------------------- | ---- |
| Olay → geri yüklemenin başlaması | 16:58:20 → 17:05:49 | 7 dk 28 sn |
| Geri yükleme (`pg_restore`) | 17:05:49 → 17:05:50 | 0,69 sn |
| Kontroller, yetki düzeltmesi ve doğrulama | 17:05:50 → 17:26:42 | 20 dk 52 sn |
| **Toplam: olay → doğrulanmış kurtarma** | 16:58:20 → 17:26:42 | **28 dk 22 sn** |

### Sayılar ne söylüyor

- 28 dakikanın içinde geri yüklemenin kendisi **1 saniyeden kısa** sürdü. Kurtarma süresi insanlara ve sürece gitti: fark etmek, karar vermek, veritabanını oluşturmak, yetkileri kontrol etmek ve doğrulamak. Yazılı bir runbook tam olarak bu adımları kısaltır.
- Veri kaybını geri yüklemenin hızı değil, **son yedeğin ne kadar eski olduğu** belirler. Elle alınan tek bir yedekle, o yedekten sonraki her şey risk altındadır. Daha sık yedek ya da WAL arşivleme ile belirli bir ana dönme (PITR) bunu azaltır.
- Yeni bir veritabanına yapılan geri yükleme **veritabanı seviyesindeki yetkileri geri getirmez**: r8'deki kontrol olmasaydı sunucudaki her rol geri yüklenen veritabanına bağlanabilirdi.
- Bu, tek bilgisayardaki küçük bir laboratuvar veritabanıdır. Süreler yöntemi gösterir, üretimdeki bir veritabanının ihtiyacını değil.

## 9. İkinci sunucu: sunucu kaybından sonra yeniden kurulum (isteğe bağlı)

İkinci, boş bir PostgreSQL 18 konteyneri (port 5434, volume yok) yepyeni bir sunucu yerine kullanıldı. Yalnızca iki yedek dosyası kullanıldı. Ekran görüntüleri: [`10_new_server_restore.png`](10_new_server_restore.png), [`10_new_server_checks.png`](10_new_server_checks.png), [`10_new_server_validation.png`](10_new_server_validation.png)

| Adım | Yapılan | Sonuç |
| ---- | ------- | ----- |
| 1 | Globals dosyası `postgres` veritabanında, `\restrict`/`\unrestrict` satırları ve iki `ROLE postgres` satırı olmadan çalıştırıldı | Bütün uygulama rolleri ve üyelikleri oluşturuldu |
| 2 | Yedek, `postgres` veritabanından **Include CREATE DATABASE statement** (`pg_restore --create`) ile geri yüklendi, 2026-12-03 | 0,72 sn, hatasız |
| 3 | [`sql/tr/11_check_new_server.sql`](../sql/tr/11_check_new_server.sql) | Roller var, veritabanı yetkileri orijinaliyle aynı, PUBLIC bağlanamıyor, şemanın ve bütün tabloların sahibi `shop_owner` |
| 4 | [`sql/tr/06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) | 12 değerin hepsi referans değerlerle aynı |
| 5 | Test sunucusu pgAdmin'den kaldırıldı, konteyner durduruldu ve silindi | Verinin ve parola hash'lerinin fazladan kopyası kalmadı |

**Sıra neden önemli (bu çalışmadan önce deneme sunucularında test edildi):** yedeği rollerden *önce* geri yüklemek 10 hata verir. Şema ve tabloların sahibi `postgres` olur, tablo yetkileri eksik kalır ve PUBLIC bağlanabilir; **ama bütün özetler yine tutar**. Yalnızca veri kontrolleri bu geri yüklemeyi başarılı sayardı.

**Neden burada `--create` var ama r8'de yok:** `--create` ile veritabanını geri yüklemenin kendisi oluşturur ve saklanan yetkilerini uygular; bu yüzden r8'deki sorun ortaya çıkmaz. r8'de kullanılamazdı, çünkü aynı sunucuda `shop_recovery` adında bir veritabanı zaten vardı.
