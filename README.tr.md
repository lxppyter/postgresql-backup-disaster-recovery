# PostgreSQL Yedekleme ve Felaket Kurtarma

🇬🇧 [English](README.md) | 🇹🇷 **Türkçe**

Bir PostgreSQL 18 veritabanını yedeklediğim, kazara veri kaybını canlandırdığım, yedeği geri yüklediğim ve geri gelen verinin yedekle aynı olduğunu SQL ile kanıtladığım uygulamalı bir laboratuvar projesi.

> **Durum:** Tamamlandı. Yedek, veri kaybı, geri yükleme, doğrulama ve ikinci bir sunucuda tam yeniden kurulum yapıldı ve ölçüldü.
>
> Bu kişisel bir laboratuvar projesidir, üretim ortamı deneyimi değildir. Tüm veriler yapaydır.
>
> **Dil notu:** Reponun ana dili İngilizcedir. SQL dosyalarının Türkçe açıklamalı kopyaları [`sql/tr/`](sql/tr/) klasöründedir; kodları birebir aynıdır.

> 📚 **Bu projeden öğrenmek mi istiyorsun?** [Ders Notları](docs/LEARNING_NOTES.tr.md) ile başla.

## Bir bakışta sonuçlar

| Ölçüm | Sonuç |
| ----- | ----- |
| Yedek (Custom format) | 49 MB'lık veritabanı için 0,66 sn, 2,48 MB |
| Olay | `WHERE`'i olmayan `DELETE`: 251.000 sipariş satırının hepsi gitti |
| Yeni bir veritabanına geri yükleme | 0,69 sn |
| Doğrulama | Referans değerlerin **12'si de 12** tutuyor (satır sayıları, özetler, bütünlük, identity konumları) |
| Kaybolan veri (RPO) | Yedekten sonraki 1 sa 16 dk içinde yazılan 500 sipariş ve 1.000 satır |
| Kurtarma süresi (RTO) | Olaydan doğrulanmış kurtarmaya **28 dk 22 sn**; geri yükleme bunun 1 saniyesinden azıydı |
| Güvenlik bulgusu | Yeni bir veritabanına yapılan geri yükleme `CONNECT`'i her role açık bıraktı; tespit edildi ve düzeltildi |
| Sunucu kaybı | Boş bir sunucuda iki dosyadan 0,72 sn'de yeniden kuruldu; veri, roller, sahiplik ve yetkiler doğrulandı |

Ayrıntılar: [kurtarma sonuçları](evidence/recovery-results.tr.md).

## 1. Amaç

Hiç geri yüklenmemiş bir yedek, yedek değildir. Bu proje:

1. yedek alır ve yedek anındaki referans değerleri (satır sayıları ve özetler) kaydeder,
2. veriyi bilerek siler,
3. yedeği yeni ve boş bir veritabanına geri yükler,
4. geri gelen veriyi referans değerlerle karşılaştırır,
5. ne kadar veri kaybedildiğini (RPO) ve kurtarmanın ne kadar sürdüğünü (RTO) ölçer.

## 2. Ortam

Bu proje [postgresql-secure-administration](https://github.com/lxppyter/postgresql-secure-administration) ile aynı Docker sunucusunu kullanır, ama kendi veritabanı vardır: `shop_recovery`. O projenin rolleri sunucuda zaten mevcuttur.

```mermaid
flowchart LR
    A["Windows üzerinde pgAdmin 4"] -->|"127.0.0.1:5433"| B["Docker'da PostgreSQL 18"]
    B --> C[("shopdb (1. proje)")]
    B --> D[("shop_recovery (bu proje)")]
    A -->|"Yedekleme / Geri yükleme"| E["Repo dışındaki yedek dosyaları"]
```

## 3. Uygulama Adımları

| Adım | Dosya                                                  | Açıklama                                                   |
| ---- | ------------------------------------------------------ | ---------------------------------------------------------- |
| 1    | [`sql/tr/01_roles.sql`](sql/tr/01_roles.sql)           | Roller (ilk projeden zaten varsa atla)                     |
| 2    | [`sql/tr/02_database.sql`](sql/tr/02_database.sql)     | `shop_recovery` veritabanı                                 |
| 3    | [`sql/tr/03_schema.sql`](sql/tr/03_schema.sql)         | `app` şeması ve sahibi `shop_owner` olan üç tablo          |
| 4    | [`sql/tr/04_privileges.sql`](sql/tr/04_privileges.sql) | En az yetki, ilk projedeki gibi                            |
| 5    | [`sql/tr/05_load_data.sql`](sql/tr/05_load_data.sql)   | Deterministik test verisi: 10.000 müşteri, 100.000 sipariş, 250.000 satır |
| 6    | [`sql/tr/06_validate_recovery.sql`](sql/tr/06_validate_recovery.sql) | Referans değerler: satır sayıları, özetler, bütünlük kontrolleri, identity konumları |
| 7    | [`sql/tr/07_changes_after_backup.sql`](sql/tr/07_changes_after_backup.sql) | Yedekten sonra yazılan 500 sipariş: geri yüklemenin kaybedeceği veri |
| 8    | [`sql/tr/08_simulate_data_loss.sql`](sql/tr/08_simulate_data_loss.sql) | Kaza: `WHERE`'i olmayan bir `DELETE`; yalnızca `shop_recovery`'de çalışacak şekilde korumalı |
| 9    | [`sql/tr/09_after_restore_checks.sql`](sql/tr/09_after_restore_checks.sql) | Geri yüklemeden sonra: istatistikleri yenile, veritabanı yetkilerini orijinalle karşılaştır |
| 10   | [`sql/tr/10_fix_database_privileges.sql`](sql/tr/10_fix_database_privileges.sql) | Yeni bir veritabanına yapılan geri yüklemenin getirmediği veritabanı yetkilerini geri ver |
| 11   | [`sql/tr/11_check_new_server.sql`](sql/tr/11_check_new_server.sql) | İkinci sunucu: tam yeniden kurulumdan sonra roller, üyelikler, sahiplik ve yetkiler |

## 4. Nasıl Tekrar Kurulur

**Gereksinimler:** Docker Desktop, pgAdmin 4 ve ilk projedeki `db` servisinin çalışıyor olması.

1. [`sql/tr/01_roles.sql`](sql/tr/01_roles.sql) dosyasını, roller henüz yoksa `postgres` veritabanında çalıştır.
2. [`sql/tr/02_database.sql`](sql/tr/02_database.sql) dosyasını `postgres` veritabanında tek başına çalıştır.
3. `shop_recovery`'ye bağlan, sonra [`sql/tr/03_schema.sql`](sql/tr/03_schema.sql) ve [`sql/tr/04_privileges.sql`](sql/tr/04_privileges.sql) dosyalarını çalıştır.
4. [`sql/tr/05_load_data.sql`](sql/tr/05_load_data.sql) dosyasını son komutu hariç çalıştır, sonra `VACUUM` komutunu tek başına çalıştır.
5. [`sql/tr/06_validate_recovery.sql`](sql/tr/06_validate_recovery.sql) dosyasının tamamını (F5) `shop_recovery`'de çalıştır ve sonucu referans değer olarak sakla.
6. pgAdmin'de `shop_recovery`'ye sağ tıkla → **Backup...**, **Custom** formatını seç ve dosyayı repo **dışına** kaydet. Başlangıç saatini, süreyi ve dosya boyutunu not et.
7. **Sunucuya** sağ tıkla → **Backup Globals...** ve rol dosyasını yedeğin yanına, repo dışına kaydet. Parola hash'leri içerir: asla commit etme ve içeriğini gösterme.
8. Yedekten sonra yapılan işi canlandırmak için [`sql/tr/07_changes_after_backup.sql`](sql/tr/07_changes_after_backup.sql) dosyasını bir kez (F5) çalıştır.
9. [`sql/tr/08_simulate_data_loss.sql`](sql/tr/08_simulate_data_loss.sql) dosyasını `shop_recovery`'de bir kez (F5) çalıştır ve `incident_time` değerini not et.
10. `postgres` veritabanında `CREATE DATABASE shop_recovery_restored;` komutunu tek başına çalıştır. Yeni veritabanına sağ tıkla → **Restore...**, yedek dosyasını seç ve süreyi not et.
11. `shop_recovery_restored`'da [`sql/tr/09_after_restore_checks.sql`](sql/tr/09_after_restore_checks.sql) dosyasını, sonra [`sql/tr/10_fix_database_privileges.sql`](sql/tr/10_fix_database_privileges.sql) dosyasını, sonra kontrolü tekrar çalıştır.
12. `shop_recovery_restored`'da [`sql/tr/06_validate_recovery.sql`](sql/tr/06_validate_recovery.sql) dosyasını çalıştır ve her değeri referans değerlerle karşılaştır.
13. *(İsteğe bağlı: sunucu kaybı.)* Başka bir portta ikinci, boş bir PostgreSQL 18 konteyneri başlat. Önce globals dosyasını onda çalıştır (`\restrict`/`\unrestrict` satırları ve iki `ROLE postgres` satırı olmadan), sonra yedeği onun `postgres` veritabanından **Include CREATE DATABASE statement** ile geri yükle. [`sql/tr/11_check_new_server.sql`](sql/tr/11_check_new_server.sql) ve [`sql/tr/06_validate_recovery.sql`](sql/tr/06_validate_recovery.sql) ile kontrol et, sonra konteyneri sil.

**Yedek dosyalarını, rol yedeklerini veya `secrets/` klasörünü asla commit etme.** Yedekler repo dışında saklanır.

## 5. Belgeler

| Belge | İçerik |
| ----- | ------ |
| [Kurtarma sonuçları](evidence/recovery-results.tr.md) | Bütün ölçümler: referans değerler, yedek, veri kaybı, geri yükleme, RPO ve RTO, ikinci sunucu |
| [Yedekleme politikası](docs/BACKUP_POLICY.tr.md) | Ne yedeklenir, ne sıklıkla, nerede tutulur, hedefler ve ölçülenler, bilinen sınırlar |
| [Kurtarma runbook'u](docs/RECOVERY_RUNBOOK.tr.md) | Çalışan sunucuda veri kaybı ve kaybolan sunucu için adım adım kurtarma, püf noktaları kontrol listesi |
| [Ders notları](docs/LEARNING_NOTES.tr.md) | Her adım için dersler, püf noktaları ve kontrol soruları |

## Kullanılan Teknolojiler

PostgreSQL 18 · Docker Compose · pgAdmin 4 · SQL
