# Yedekleme Politikası

🇬🇧 [English](BACKUP_POLICY.md) | 🇹🇷 **Türkçe**

Bu politika `shop_recovery` veritabanının nasıl yedeklendiğini, yedeklerin nerede tutulduğunu ve nasıl test edildiğini anlatır. Hedefler, bu laboratuvarda gerçekten ölçülen değerlerle karşılaştırılır ([sonuçlar](../evidence/recovery-results.tr.md)).

> Bu, tek bilgisayardaki küçük bir veritabanı için yazılmış bir laboratuvar politikasıdır. 7. bölüm, üretimdeki bir sistemin bunun üstüne nelere ihtiyaç duyacağını listeler.

## 1. Kapsam

| Ne | Nasıl | Neden |
| -- | ----- | ----- |
| `shop_recovery` veritabanı | `pg_dump`, **Custom** format (pgAdmin *Backup...*) | Tablolar, veri, tanımlar, tablo yetkileri ve veritabanı özellikleri |
| Sunucunun rolleri (globals) | `pg_dumpall --globals-only` (pgAdmin *Backup Globals...*) | Roller ve üyelikler sunucu geneline aittir ve veritabanı yedeğinde **yoktur** |

Tam bir kurtarma için iki dosya da gerekir. Eşleşen globals dosyası olmayan bir veritabanı yedeği eksiktir.

## 2. Hedefler

| Hedef | Değer | Anlamı |
| ----- | ----- | ------ |
| **RPO** (en fazla veri kaybı) | 24 saat | En fazla bir günlük değişiklik kaybolabilir |
| **RTO** (en fazla kurtarma süresi) | 1 saat | Olaydan doğrulanmış, kullanılabilir bir veritabanına kadar |

### Bu laboratuvarda ölçülenler

| | Hedef | Ölçülen | Sonuç |
| - | ----- | ------- | ----- |
| RPO | 24 sa | 1 sa 16 dk (500 sipariş, 1.000 satır) | ✅ hedef içinde |
| RTO, aynı sunucu | 1 sa | 28 dk 22 sn | ✅ hedef içinde |
| Geri yükleme süresi (`pg_restore`) | — | 0,69 sn | RTO'nun büyük kısmı insan işiydi |

RPO yalnızca olay yedekten kısa süre sonra yaşandığı için hedef içinde kaldı. Günde bir yedekle **en kötü durumda** 24 saate yakın veri kaybolur.

## 3. Zamanlama ve saklama süresi

| Yedek | Ne zaman | Ne kadar tutulur |
| ----- | -------- | ---------------- |
| Veritabanı (Custom) | Her gün, mesai saatleri dışında | 7 günlük kopya |
| Globals | Her gün ve her rol değişikliğinden sonra | 7 günlük kopya |
| Haftalık kopya | Pazar günkü yedek | 4 haftalık kopya |
| Riskli değişikliklerden önce | Bir migration'dan veya büyük bir elle değişiklikten önce | Değişiklik onaylanana kadar |

Bu laboratuvarda yedekler elle alındı. Bunları zamanlanmış olarak çalıştırmak (örneğin zamanlanmış bir görev ya da `cron` ile) üretime giden ilk adımdır.

## 4. Saklama yeri

- **Asla Git reposunun içinde değil** ve asla commit edilmez. `.gitignore`; `*.backup`, `*.dump`, `*.tar`, `backups/` ve `globals*.sql` dosyalarını engeller, ama dosyalar yine de repo dışında tutulur.
- **Veritabanı sunucusunun kendi diskinde veya volume'unda değil.** Veritabanıyla aynı diski paylaşan bir yedek, onunla birlikte kaybolur.
- **3-2-1 kuralı** (hedef): verinin 3 kopyası, 2 farklı türde depolamada, 1'i başka bir konumda.
- **Globals dosyasına bir parola dosyası gibi davran:** her rolün parola hash'ini içerir. Kimlerin okuyabileceğini sınırla; asla yapıştırma veya ekran görüntüsünde gösterme.
- Bilgisayardan çıkan yedekleri **şifrele**. Yedek, veritabanının her satırını içerir.

Bu laboratuvarda: tek kopya, aynı bilgisayarda, repo dışında. Bu, 3-2-1 hedeflerinin hiçbirini karşılamaz; bkz. 7. bölüm.

## 5. Doğrulama

Bir yedeğe ancak geri yüklenip kontrol edildikten sonra güvenilir.

| Kontrol | Ne zaman | Nasıl |
| ------- | -------- | ----- |
| Yedek bitti mi | Her yedekten sonra | pgAdmin *Processes*: durum *Successfully completed*, dosya boyutu sıfır değil |
| Referans değerler | Yedek anında | [`06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql): satır sayıları, özetler, bütünlük kontrolleri, identity konumları |
| Test geri yüklemesi, aynı sunucu | Her ay | [Runbook, senaryo A](RECOVERY_RUNBOOK.tr.md#senaryo-a-çalışan-bir-sunucuda-veri-kaybı), yeni bir veritabanına, sonra silinir |
| Test geri yüklemesi, yeni sunucu | 6 ayda bir | [Runbook, senaryo B](RECOVERY_RUNBOOK.tr.md#senaryo-b-sunucunun-tamamı-kayboldu), boş bir test sunucusunda, sonra silinir |

Her test geri yüklemesi, [sonuç dosyasında](../evidence/recovery-results.tr.md) olduğu gibi süresini ve sonucunu kaydeder.

## 6. Roller ve sorumluluklar

| Görev | Kim |
| ----- | --- |
| Yedek almak ve saklamak | DBA |
| Aylık test geri yüklemesi ve kaydı | DBA |
| Bir olayda geri yükleme kararı | DBA, uygulama sahibiyle birlikte |
| Yedek dosyalarına ve globals dosyasına erişim | Yalnızca DBA |

## 7. Bilinen sınırlar

| Sınır | Risk | Ne çözerdi |
| ----- | ---- | ---------- |
| Yedekler elle alınıyor | Unutulan bir yedek RPO'yu büyütür | Başarısız olduğunda uyarı veren zamanlanmış bir görev |
| Tek kopya, aynı bilgisayarda | Disk arızası, hırsızlık veya fidye yazılımı veritabanını ve yedeği birlikte kaybettirir | 3-2-1: ikinci bir disk ve şirket dışı ya da bulut kopyası |
| Yalnızca mantıksal yedek, PITR yok | 24 saate kadar veri kaybolabilir; seçilen bir dakikaya dönülemez | Base backup ile WAL arşivleme (örneğin pgBackRest) |
| Şifreleme yok | Çalınan bir yedek dosyası bütün veriyi açığa çıkarır | Şifreli yedekler ve şifreli depolama |
| Yedek (standby) sunucu yok | Kaybolan bir sunucu dosyalardan yeniden kurulmak zorunda (r10'da ölçüldü) | Bir standby sunucuya streaming replication |
