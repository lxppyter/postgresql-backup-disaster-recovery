# Ders Notları

🇬🇧 [English](LEARNING_NOTES.md) | 🇹🇷 **Türkçe**

Bu notlar projeyi bir derse dönüştürür. Her derste öğrenilecek konular, kolayca gözden kaçan püf noktaları ve kendini kontrol etmen için birkaç soru var. Proje ilerledikçe yeni dersler eklenir.

**Nasıl çalışılır:** ana noktaları oku, bağlantıdaki SQL'i deneme amaçlı bir veritabanında çalıştır, kontrol sorularını cevapları açmadan **önce** cevapla ve bir hafta sonra tekrar cevapla.

## İçindekiler

1. [Yedekleme ve kurtarmanın temelleri](#1-yedekleme-ve-kurtarmanın-temelleri)
2. [Sunucu, veritabanları ve test verisi](#2-sunucu-veritabanları-ve-test-verisi)
3. [İki veri kopyasının aynı olduğunu kanıtlamak](#3-iki-veri-kopyasının-aynı-olduğunu-kanıtlamak)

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

---

## 2. Sunucu, veritabanları ve test verisi

**Dosya:** [`sql/tr/05_load_data.sql`](../sql/tr/05_load_data.sql)

**Ana noktalar**

- Tek bir PostgreSQL sunucusu (**cluster** da denir) birçok veritabanı barındırır. Docker konteyneri tek bir sunucu çalıştırır; `pgdata` volume'u o sunucunun bütün veri klasörünü tutar: her veritabanı ve ortak kataloglar.
- Hiyerarşi şöyledir: **sunucu → veritabanı → şema → tablo**. **Roller** sunucu seviyesinde, veritabanlarının yanında, ortak katalog `pg_authid` içinde durur. Her veritabanı aynı rolleri görür.
- Bu yüzden `shop_recovery`, `01_roles.sql` yeniden çalıştırılmadan `shop_owner`'ı kullanabildi.
- **Deterministik test verisi** (`random()` ve `now()` yok) her çalıştırmada aynı satırları üretir; böylece yeniden kurulumlar arasında sayılar ve özetler karşılaştırılabilir.
- `generate_series` ve aritmetik (`g % 4`, `1 + g % 10000`), rastgele sayı kullanmadan değerleri eşit dağıtır.
- Her satırı güncelleyen bir `UPDATE`, satır başına bir ölü satır bırakır. Toplu yüklemeden sonra `VACUUM (ANALYZE)` çalıştır: ölü satırları temizler ve planlayıcının kullandığı istatistikleri yeniler.

**Püf noktaları**

- ⚠️ `VACUUM` bir transaction bloğu içinde çalışamaz. pgAdmin'de tek başına çalıştır.
- ⚠️ PostgreSQL primary key için indeks oluşturur, foreign key için **oluşturmaz**. `order_items.order_id` üzerinde indeks yok. Her siparişin satırlarına tek tek bakan bir sorgu (correlated subquery) 250.000 satırı 100.000 kez tarar ve takılmış gibi görünür. Toplamları bunun yerine `JOIN` ve `GROUP BY` ile karşılaştır. İndeksler üçüncü projenin konusu.

<details>
<summary>Kendini kontrol et</summary>

1. `shopdb`'ye bağlıyken bir rol oluşturuyorsun. Onu `shop_recovery`'de yeniden oluşturmadan kullanabilir misin?
   → Evet. Roller bir veritabanına değil sunucuya aittir.
2. Yükleme script'i neden `random()` ve `now()` kullanmıyor?
   → Her çalıştırma aynı satırları üretsin, sayılar ve özetler karşılaştırılabilsin diye.
3. `FOREIGN KEY (order_id) REFERENCES app.orders (id)`, `order_items.order_id` üzerinde indeks oluşturur mu?
   → Hayır. Yalnızca başvurulan primary key'in indeksi vardır.

</details>

---

## 3. İki veri kopyasının aynı olduğunu kanıtlamak

**Dosya:** [`sql/tr/06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql)

**Ana noktalar**

- "Geri yükleme hatasız bitti" demek verinin doğru olduğunu kanıtlamaz. Yedek anında alınan **referans değerleri**, geri yüklemeden sonra alınan aynı değerlerle karşılaştır.
- **Satır sayıları** eksik ya da fazla satırı gösterir, ama içeriğin doğru olduğunu göstermez.
- **Özet (checksum)** (`md5(string_agg(t::text, '|' ORDER BY t.id))`) bütün tabloyu tek bir kısa değere çevirir. Tek bir satırda tek bir karakter değişse özet de değişir.
- `ORDER BY t.id` şarttır: o olmadan satırlar farklı sırada gelebilir ve aynı veri farklı özet verir.
- **Bütünlük kontrolleri** (sahipsiz satırlar, yanlış toplamlar) verinin kendisine bakar, çünkü yarıda kalan bir geri yükleme tabloları kısıtları olmadan bırakabilir.
- **Identity konumları** (`pg_sequences.last_value`) da geri gelmelidir. Sequence daha düşük bir değerden başlarsa sonraki `INSERT` var olan bir id'yi kullanmaya çalışır ve hata verir.

**Püf noktaları**

- ⚠️ `t::text`, `timestamptz` değerini **oturumun saat diliminde** yazar. Test edildi: aynı `customers` tablosu `TimeZone = 'UTC'` ile `a338937201b03ac0d1df7ab5838a361d`, `Europe/Istanbul` ile `ac84a664bc212176de9050ecbaf9ce66` verir. Dosya bu yüzden `SET TimeZone = 'UTC'` ve `SET DateStyle = 'ISO, MDY'` ile başlar.
- ⚠️ pgAdmin yalnızca **son** komutun sonucunu gösterir. Bu yüzden dosya her şeyi tek bir sonuç tablosunda döndürür.
- ⚠️ MD5 kazara oluşan farkları bulmak için yeterlidir; bir güvenlik özelliği değildir. Parolaları korumak veya bilerek yapılan değişikliklere karşı kullanma.

<details>
<summary>Kendini kontrol et</summary>

1. Geri yüklemeden sonra her tablonun satır sayısı doğru, ama bir müşterinin e-posta adresi farklı. Bunu hangisi yakalar: satır sayısı mı, özet mi?
   → Özet. Satır sayısı aynı kalır.
2. Doğrulama dosyasını `SET TimeZone` satırı olmadan, bir kez UTC'deki bir oturumdan, bir kez de Europe/Istanbul'daki bir oturumdan çalıştırıyorsun. `orders` özetleri aynı çıkar mı?
   → Hayır. `created_at` farklı yazılır; veri aynı olsa da metin ve özet değişir.
3. Dosya neden dört ayrı `SELECT` yerine tek bir sonuç tablosu döndürüyor?
   → pgAdmin yalnızca son komutun sonucunu gösterir; tek tablo ayrıca ekran görüntüsü almak ve karşılaştırmak için daha kolaydır.

</details>
