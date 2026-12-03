# Ders Notları

🇬🇧 [English](LEARNING_NOTES.md) | 🇹🇷 **Türkçe**

Bu notlar projeyi bir derse dönüştürür. Her derste öğrenilecek konular, kolayca gözden kaçan püf noktaları ve kendini kontrol etmen için birkaç soru var. Proje ilerledikçe yeni dersler eklenir.

**Nasıl çalışılır:** ana noktaları oku, bağlantıdaki SQL'i deneme amaçlı bir veritabanında çalıştır, kontrol sorularını cevapları açmadan **önce** cevapla ve bir hafta sonra tekrar cevapla.

## İçindekiler

1. [Yedekleme ve kurtarmanın temelleri](#1-yedekleme-ve-kurtarmanın-temelleri)

---

## 1. Yedekleme ve kurtarmanın temelleri

**Dosyalar:** [`sql/tr/02_database.sql`](../sql/tr/02_database.sql), [`sql/tr/03_schema.sql`](../sql/tr/03_schema.sql), [`sql/tr/04_privileges.sql`](../sql/tr/04_privileges.sql)

**Ana noktalar**

- Bir yedek ancak **geri yüklenip kontrol edildiğinde** kanıtlanmış olur. Yedek almak işin yarısıdır.
- **Mantıksal yedek** (`pg_dump`): tablo tanımlarını ve veriyi bir dosyaya yazar. Bir veritabanını veya bir kısmını, aynı ya da daha yeni ana sürümdeki herhangi bir sunucuya geri yükleyebilir.
- **Fiziksel yedek** (base backup + WAL): veri dosyalarının kopyası ve işlem günlüğü (write-ahead log). **Belirli bir ana dönmeyi (PITR)** sağlar.
- **RPO** (Recovery Point Objective): kabul edilebilir en fazla veri kaybı. Günde bir yedekle bir günlük değişiklik kaybolabilir.
- **RTO** (Recovery Time Objective): sistemin geri gelip doğrulanmasına kadar ne kadar süre kapalı kalabileceği.
- **Roller bir veritabanına değil, sunucuya aittir.** Veritabanı yedeği rolleri içermez; roller ayrıca yedeklenir (pgAdmin: *Backup Globals*).
- Docker volume bir yedek **değildir**. Verinin tek kopyasıdır. Bir `DELETE`, diğer her değişiklik gibi ona da yazılır.

**Püf noktaları**

- ⚠️ Yedek dosyalarını Git reposunun **dışında** tut. Yedek bütün veriyi içerir; rol yedeği parola hash'leri içerebilir.
- ⚠️ `CREATE DATABASE` bir transaction bloğu içinde çalışamaz. Tek başına çalıştır.
- ⚠️ Veritabanı seviyesindeki yetkiler (`CONNECT`, `REVOKE ... FROM PUBLIC`) veritabanının kendisinde saklanır. Yeni ve boş bir veritabanına yapılan geri yükleme bunları getirmeyebilir. r8 adımında bunu kontrol edeceğiz.

<details>
<summary>Kendini kontrol et</summary>

1. Her gece 02:00'de yedek alıyorsun. Saat 17:00'de bir tablo yanlışlıkla siliniyor. PITR olmadan en fazla ne kadar veri kaybedilir?
   → 02:00'den bu yana yapılan tüm değişiklikler, yaklaşık 15 saat.
2. Docker volume neden yedek değildir?
   → Verinin tek kopyasıdır. Silmeler ve bozulmalar da ona yazılır.
3. `shop_recovery`'yi yepyeni bir sunucuya geri yüklüyorsun. Tablolar geliyor ama `app_user` yok. Neden?
   → Roller sunucu genelindedir ve veritabanı yedeğinin parçası değildir. Ayrı bir globals yedeği gerekir.

</details>
