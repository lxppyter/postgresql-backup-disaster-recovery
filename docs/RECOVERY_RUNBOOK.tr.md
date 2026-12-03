# Kurtarma Runbook'u

🇬🇧 [English](RECOVERY_RUNBOOK.md) | 🇹🇷 **Türkçe**

`shop_recovery` veritabanını yedeklerinden kurtarmak için adım adım prosedürler. Aşağıdaki her adım bu laboratuvarda uygulandı; ölçülen süreler [sonuçlar](../evidence/recovery-results.tr.md) dosyasında. Yedeklerin kendisi [yedekleme politikasında](BACKUP_POLICY.tr.md) anlatılıyor.

**Başlamadan önce elinde olsun:**

- [ ] en son veritabanı yedeği (`*.backup`) ve **başlangıç saati**
- [ ] ona eşlik eden globals dosyası (`globals*.sql`)
- [ ] yedek anında kaydedilen referans değerler ([`06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) çıktısı)
- [ ] saatleri yazacağın bir yer: aşağıdaki her adım neyi kaydedeceğini söylüyor

**Hangi senaryo?**

| Durum | Senaryo |
| ----- | ------- |
| Sunucu çalışıyor ama veri silindi veya bozuldu | [A](#senaryo-a-çalışan-bir-sunucuda-veri-kaybı) |
| Sunucu, diski veya volume'u gitti | [B](#senaryo-b-sunucunun-tamamı-kayboldu) |

---

## Senaryo A: Çalışan bir sunucuda veri kaybı

Bu laboratuvarda ölçülen: olaydan doğrulanmış kurtarmaya 28 dk 22 sn.

### A1. Hasarı durdur ve saati kaydet

1. Hasara sebep olanı durdur: script'i, görevi, uygulamayı.
2. Hiçbir şeyi silmeden uygulamaları hasarlı veritabanından uzak tut. `postgres` veritabanında:
   ```sql
   REVOKE CONNECT ON DATABASE shop_recovery FROM app_rw, app_ro;

   -- hâlâ bağlı olan oturumları sonlandır
   SELECT pg_terminate_backend(pid)
   FROM pg_stat_activity
   WHERE datname = 'shop_recovery' AND usename <> current_user;
   ```
3. **Olay saatini kaydet.** RTO buradan itibaren ölçülür.

⚠️ Hasarlı veritabanını **silme**, üzerine yazma veya "onarmaya" çalışma. Yedekte olmayan satırlar içinde olabilir.

### A2. Neyin kaybolduğunu bul

1. En son sağlam yedeği seç ve **başlangıç saatini** not et. Ondan sonra yazılan her şey yedekte yok.
2. Hasarlı veritabanında [`06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) dosyasını çalıştır ve referans değerlerle karşılaştır. Satır sayıları ve özetler hangi tabloların etkilendiğini gösterir.
3. Hâlâ var olan en yüksek id'leri not et (`last id:` satırları). Yedeğin referans değerlerinden büyük id'li satırlar yedekten sonra yazılmıştır.

### A3. Yeni bir veritabanına geri yükle

1. `postgres` veritabanında, tek başına:
   ```sql
   CREATE DATABASE shop_recovery_restored;
   ```
2. `shop_recovery_restored`'a sağ tıkla → **Restore...** → Format *Custom or tar* → yedek dosyası → **Restore**.
3. Başlangıç saatini ve süreyi kaydet (pgAdmin *Processes*).

### A4. Geri yüklemenin getirmediklerini düzelt

1. `shop_recovery_restored`'da [`09_after_restore_checks.sql`](../sql/tr/09_after_restore_checks.sql) dosyasını çalıştır. `ANALYZE` çalıştırır (istatistikler dump'ta yok) ve veritabanı yetkilerini karşılaştırır.
2. `public_can_connect` `true` ise [`10_fix_database_privileges.sql`](../sql/tr/10_fix_database_privileges.sql) dosyasını çalıştır ve `same_as_original` `true` olana kadar kontrolü tekrarla.

### A5. Veriyi doğrula

1. `shop_recovery_restored`'da [`06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) dosyasını çalıştır.
2. Her değer referans değerlerle aynı olmalı. Biri tutmuyorsa dur: yedek ya da geri yükleme sandığın gibi değil.

### A6. Kurtarma ve sequence'ler

1. *(İsteğe bağlı)* Yedekten sonra yazılmış ve hasarlı veritabanında hâlâ duran satırlar kopyalanabilir. Bir yol: hasarlı veritabanında bu satırlarla bir tablo oluştur (`CREATE TABLE app.salvage_orders AS SELECT * FROM app.orders WHERE id > <referans son id>;`), yalnızca o tabloyu yedekle, `shop_recovery_restored`'a geri yükle, sonra:
   ```sql
   INSERT INTO app.orders OVERRIDING SYSTEM VALUE
   SELECT * FROM app.salvage_orders;
   DROP TABLE app.salvage_orders;
   ```
   id'ler `GENERATED ALWAYS` olduğu için `OVERRIDING SYSTEM VALUE` gerekir.
2. Satır kurtarılsa da kurtarılmasa da **her sequence'i daha önce verilmiş id'lerin ötesine taşı**. Her `last_value` değerini **hasarlı** veritabanındaki `pg_sequences`'tan al ve geri yüklenende ayarla, örneğin:
   ```sql
   SELECT setval('app.orders_id_seq', 100500);
   SELECT setval('app.order_items_id_seq', 251000);
   ```
   Aksi halde yeni satırlar, müşterilerin belki zaten gördüğü id'leri yeniden kullanır.

### A7. Geçiş yap

1. İki veritabanındaki bütün oturumları kapat, sonra `postgres` veritabanında:
   ```sql
   ALTER DATABASE shop_recovery RENAME TO shop_recovery_damaged;
   ALTER DATABASE shop_recovery_restored RENAME TO shop_recovery;
   ```
2. Adı değişen veritabanının yetkilerinin hâlâ doğru olduğunu kontrol et ([`09_after_restore_checks.sql`](../sql/tr/09_after_restore_checks.sql) `shop_recovery` adına göre karşılaştırdığı için `datacl` değerine doğrudan bak), sonra uygulamaları içeri al.
3. **Saati kaydet.** RTO burada biter.
4. `shop_recovery_damaged`'ı olay incelemesi kapanana kadar sakla, sonra sil.

### A8. Sonrasında

- Şunları yaz: olay saati, yedeğin başlangıç saati, kaybolan satırlar (RPO), toplam kurtarma süresi (RTO) ve en uzun süren şey.
- Kurtarılan veritabanının hemen yeni bir yedeğini al: eski yedekte kurtarılan satırlar ve yeni sequence konumları yok.
- Neden olduğunu ve neyin önleyeceğini sor (bir `WHERE` kontrolü, veritabanı adına bir koruma, satır sayısı kontrolüyle bir transaction).

---

## Senaryo B: Sunucunun tamamı kayboldu

Bu laboratuvarda ölçülen: boş ikinci sunucuda geri yükleme 0,72 sn; bütün kontroller geçti.

### B1. Yeni bir sunucu hazırla

1. **Aynı ya da daha yeni ana sürümde** yeni, boş bir PostgreSQL sunucusu başlat (burada: PostgreSQL 18).
2. pgAdmin'e kaydet ve `postgres` olarak bağlan.
3. Saati kaydet.

### B2. Önce roller

1. Globals dosyasını yeni sunucunun `postgres` veritabanında Query Tool ile aç. Ekran görüntüsü alma: parola hash'leri içerir.
2. Editörde şu satırları sil (dosyayı kaydetme):
   - `\restrict ...` ve `\unrestrict ...`: Query Tool'un çalıştıramadığı `psql` komutları
   - `CREATE ROLE postgres;`: rol zaten var; tek bir hata bütün dosyayı durdurur
   - `ALTER ROLE postgres WITH ... PASSWORD ...`: yeni sunucunun süper kullanıcı parolasını değiştirirdi
3. Dosyayı çalıştır (F5). Hatasız bitmeli.

### B3. Sonra veritabanı

1. Yeni sunucunun `postgres` veritabanına sağ tıkla → **Restore...** → yedek dosyası.
2. **Include CREATE DATABASE statement** (`--create`) seçeneğini aç. Geri yükleme o zaman `shop_recovery`'yi saklanan veritabanı yetkileriyle oluşturur.
3. Çalıştır, süreyi kaydet, *Databases*'i yenile.

### B4. Güvenliği ve veriyi doğrula

1. `shop_recovery`'de [`11_check_new_server.sql`](../sql/tr/11_check_new_server.sql) dosyasını çalıştır: hiçbir rol `MISSING` değil, `PUBLIC can connect` `false`, `shop_owner`'a ait olmayan tablo sayısı `0`.
2. [`06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) dosyasını çalıştır: her değer referans değerlerle aynı olmalı.
3. `ANALYZE;` çalıştır ve gerekirse sequence'leri [A6](#a6-kurtarma-ve-sequenceler)'daki gibi taşı.

### B5. Geçiş yap ve temizle

1. Uygulamaları yeni sunucuya yönlendir ve saati kaydet (RTO'nun sonu).
2. Yeni sunucudan yeni bir yedek ve yeni bir globals dosyası al.
3. Veriyi tutan her geçici sunucuyu veya kopyayı kaldır.

---

## Püf noktaları kontrol listesi

| ✔ | Kontrol | Neden |
| - | ------- | ----- |
| ☐ | Hasarlı veritabanı saklandı, üzerine yazılmadı | Yedekte olmayan satırlar içinde olabilir |
| ☐ | Globals, veritabanından **önce** geri yüklendi | Aksi halde sahiplik ve yetkiler başarısız olur, özetler yine de tutar |
| ☐ | Veritabanı yetkileri orijinalle karşılaştırıldı | Kendi oluşturduğun veritabanına yapılan geri yükleme `CONNECT`'i PUBLIC'e açık bırakır |
| ☐ | Geri yüklemeden sonra `ANALYZE` | Planlayıcı istatistikleri dump'ta yok |
| ☐ | 12 referans değerin hepsi tutuyor | "Geri yükleme hatasız bitti" tek başına hiçbir şey kanıtlamaz |
| ☐ | Sequence'ler kaybolan id'lerin ötesine taşındı | Geri yüklenen sequence'ler yedek anındaki konumdan devam eder |
| ☐ | Kurtarmadan sonra yeni yedek alındı | Eski yedek kurtarılmış durumu içermez |
| ☐ | Her adımda saat kaydedildi | RPO ve RTO tahmin edilmez, ölçülür |
