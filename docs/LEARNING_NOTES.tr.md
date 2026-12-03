# Ders Notları

🇬🇧 [English](LEARNING_NOTES.md) | 🇹🇷 **Türkçe**

Bu notlar projeyi bir derse dönüştürür. Her derste öğrenilecek konular, kolayca gözden kaçan püf noktaları ve kendini kontrol etmen için birkaç soru var. Proje ilerledikçe yeni dersler eklenir.

**Nasıl çalışılır:** ana noktaları oku, bağlantıdaki SQL'i deneme amaçlı bir veritabanında çalıştır, kontrol sorularını cevapları açmadan **önce** cevapla ve bir hafta sonra tekrar cevapla.

## İçindekiler

1. [Yedekleme ve kurtarmanın temelleri](#1-yedekleme-ve-kurtarmanın-temelleri)
2. [Sunucu, veritabanları ve test verisi](#2-sunucu-veritabanları-ve-test-verisi)
3. [İki veri kopyasının aynı olduğunu kanıtlamak](#3-iki-veri-kopyasının-aynı-olduğunu-kanıtlamak)
4. [Mantıksal yedek almak](#4-mantıksal-yedek-almak)
5. [Rolleri yedeklemek (globals)](#5-rolleri-yedeklemek-globals)
6. [Veri kaybı ve RPO](#6-veri-kaybı-ve-rpo)
7. [Geri yüklemek ve doğrulamak](#7-geri-yüklemek-ve-doğrulamak)
8. [Kaybolan bir sunucuyu yeniden kurmak](#8-kaybolan-bir-sunucuyu-yeniden-kurmak)
9. [Yedekleme politikası ve runbook](#9-yedekleme-politikası-ve-runbook)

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

---

## 4. Mantıksal yedek almak

**Sonuçlar:** [`evidence/recovery-results.tr.md`](../evidence/recovery-results.tr.md)

**Ana noktalar**

- pgAdmin'deki *Backup...*, `pg_dump`'ı senin bilgisayarında çalıştırır. Sunucuya diğer istemciler gibi bağlanır; bu yüzden yedek dosyası konteynerin içine değil, Windows diskine yazılır.
- `pg_dump` tutarlı bir anlık görüntü alır: kullanıcılar yedek sırasında yazmaya devam etse bile dosya, veritabanını yedeğin başladığı andaki haliyle içerir.
- **Formatlar:**
  - **Plain** (`.sql`): okunabilir SQL metni. `psql` ile geri yüklenir. Ya hepsi ya hiçbiri.
  - **Custom** (`-Fc`): sıkıştırılmış tek dosya. `pg_restore` ile geri yüklenir; tek tablo seçebilir ve paralel geri yükleyebilir. En yaygın seçim.
  - **Directory** (`-Fd`): her tablo için bir dosya; yedek alma da paralel yapılabilir. Büyük veritabanları için kullanışlı.
  - **Tar** (`-Ft`): Custom gibidir ama sıkıştırılmaz.
- Yedek, **tablo verisini ve nesne tanımlarını** saklar. İndeksler yalnızca `CREATE INDEX` komutu olarak saklanır ve geri yüklemede yeniden kurulur. 49 MB'lık veritabanının 2,48 MB'lık bir dosyaya dönüşmesinin ve geri yüklemenin yedeklemeden çok daha uzun sürebilmesinin sebebi budur.
- **Başlangıç saatini** kaydet: o andan sonra yazılan her şey yedekte yoktur. RPO'nun temeli budur.

**Püf noktaları**

- ⚠️ Dosyayı repo dışında ve sunucunun kendi diski veya volume'u dışında sakla. Aynı diskteki yedek, diskle birlikte kaybolur.
- ⚠️ `pg_dump` **tek bir veritabanını** yedekler. Roller ve tablespace'ler içinde yoktur; ayrı bir globals yedeği gerekir (sonraki ders).
- ⚠️ `pg_dump` sürümü sunucuyla aynı ya da daha yeni olmalı. Hangisinin çalışacağını pgAdmin'in *Binary path* ayarı belirler.

<details>
<summary>Kendini kontrol et</summary>

1. Yedek dosyası 2,48 MB, veritabanı 49 MB. Yedekte `order_items` primary key indeksinin verisi var mı? Evet/hayır ve bir gerekçe.
   → Hayır. Yalnızca tanımı saklanır; indeks geri yüklemede yeniden kurulur.
2. Yedek 18:41:54'te başlıyor ve 0,66 sn sürüyor. 18:42:10'da bir sipariş ekleniyor. Bu sipariş yedekte var mı?
   → Hayır. Anlık görüntü alındıktan sonra yazıldı.
3. Dün geceki yedekten yalnızca `app.customers` tablosunu geri yüklemen gerekiyor. Plain mi Custom mı: hangi format bunu doğrudan yapmanı sağlar?
   → Custom. `pg_restore` tek bir tablo seçebilir; Plain dosyanın elle düzenlenmesi gerekir.

</details>

---

## 5. Rolleri yedeklemek (globals)

**Sonuçlar:** [`evidence/recovery-results.tr.md`](../evidence/recovery-results.tr.md)

**Ana noktalar**

- *Globals*, tek bir veritabanına değil bütün sunucuya ait nesnelerdir: **roller**, rol üyelikleri, rol ayarları ve tablespace'ler. pgAdmin'deki *Backup Globals...*, `pg_dumpall --globals-only` komutunu çalıştırır.
- Yeni bir sunucuda tam kurtarma şu sırayla yapılır: **1. globals, 2. veritabanı.** Roller henüz yoksa geri yükleme sahipleri ve yetkileri ayarlayamaz ve hata verir.
- Parolalar açık metin olarak değil, **SCRAM-SHA-256 hash** olarak saklanır. Hash'ten parola geri elde edilemez.
- Dosya yine de hassastır. Hash'i ele geçiren kişi **çevrimdışı tahmin** yapabilir: kendi bilgisayarında milyonlarca parola dener ve her sonucu hash ile karşılaştırır. Giriş kaydı, hesap kilitleme veya süre sınırı yoktur. Salt ve 4.096 tekrar bunu yavaşlatır, ama zayıf bir parola yine bulunur. Dosya ayrıca bütün rol adlarını listeler; bu da saldırgana bir harita verir.

**Püf noktaları**

- ⚠️ Globals dosyasını asla commit etme, hiçbir yere yapıştırma ve içeriğini ekran görüntüsünde gösterme. Bir parola dosyası gibi davran.
- ⚠️ Veritabanı seviyesindeki yetkiler (`GRANT CONNECT ON DATABASE`) globals dosyasında **yoktur**. Veritabanına aittirler ve yalnızca veritabanı özellikleriyle birlikte geri yüklenirse geri gelirler. r8 adımı eksik olduklarında ne olduğunu gösterir.
- ⚠️ Dosyanın paylaşılması gerekiyorsa (örneğin bir test sunucusunu yeniden kurmak için) `pg_dumpall --globals-only --no-role-passwords` rolleri parolasız yazar; parolalar sonra elle yeniden belirlenir.

<details>
<summary>Kendini kontrol et</summary>

1. Globals dosyasında `app_user` için `SCRAM-SHA-256$4096:...` yazıyor. Parola açık metin olarak mı var, hash olarak mı?
   → Hash olarak.
2. Bu dosya neden yine de GitHub'a konmamalı?
   → Herkes hash'e karşı çevrimdışı ve sınırsız parola deneyebilir; zayıf parolalar bulunur. Dosya ayrıca bütün rol adlarını gösterir.
3. Yepyeni bir sunucuda önce `shop_recovery` yedeğini, sonra globals dosyasını geri yüklüyorsun. Ne ters gider?
   → Sahiplik ve yetki komutları hata verir, çünkü geri yükleme sırasında roller henüz yoktur.

</details>

---

## 6. Veri kaybı ve RPO

**Dosyalar:** [`sql/tr/07_changes_after_backup.sql`](../sql/tr/07_changes_after_backup.sql), [`sql/tr/08_simulate_data_loss.sql`](../sql/tr/08_simulate_data_loss.sql) · **Sonuçlar:** [`evidence/recovery-results.tr.md`](../evidence/recovery-results.tr.md)

**Ana noktalar**

- Veri kaybının en sık sebebi bozuk bir disk değil, **bir insandır**: `WHERE`'i olmayan bir `DELETE` veya `UPDATE`, yanlış veritabanında çalıştırılan bir script, silinen bir tablo.
- Otomatik commit açıkken bir komut biter bitmez kalıcı olur. PostgreSQL'de "geri al" yoktur; veriyi yalnızca bir yedek (veya PITR) geri getirir.
- Yedek başladıktan **sonra** yazılan her şey yedekte yoktur. Geri yüklemenin kaybettiği veri budur; bunu ölçmek gerçek **RPO**'yu verir: zaman olarak (yedeğin başlangıcı → olay) ve satır olarak (burada 500 sipariş ve 1.000 satır).
- Yedek anındaki id konumlarını kaydet. Olaydan sonra daha yüksek id'ye sahip satırlar tam olarak kaybolacak satırlardır.

**Püf noktaları**

- ⚠️ Yıkıcı script'lere bir koruma koy: `IF current_database() <> 'beklenen' THEN RAISE EXCEPTION ...`. İki veritabanında aynı isimli tablolar olabilir.
- ⚠️ Üretimde elle yapılan değişikliklerde: `BEGIN;` → değişikliği çalıştır → bildirilen satır sayısını kontrol et → doğruysa `COMMIT;`, değilse `ROLLBACK;`.
- ⚠️ `now()` **transaction'ın başlangıç zamanını** döndürür; bu yüzden tek bir transaction'da eklenen her satır aynı zamanı alır. `clock_timestamp()` gerçek anlık zamanı döndürür.
- ⚠️ Bütünlük kontrolleri boşaltılmış bir tabloyu yakalamaz: satır yoksa bozuk satır da yoktur. Satır sayıları ve özetler yakalar.

<details>
<summary>Kendini kontrol et</summary>

1. `DELETE FROM app.order_items;` komutundan sonra "orphan order_items (no matching order)" kontrolü kaç satır gösterir?
   → 0. Sahipsiz kalabilecek bir satır kalmadı.
2. 500 sipariş tek bir transaction'da `created_at DEFAULT now()` ile ekleniyor. Kaç farklı `created_at` değeri olur?
   → Bir. `now()` bütün transaction boyunca sabittir.
3. Yedek 18:41:54'te başladı, olay 19:58:20'de oldu. Yedeğin kapsamadığı süre ne kadar?
   → 1 sa 16 dk 26 sn.

</details>

---

## 7. Geri yüklemek ve doğrulamak

**Dosyalar:** [`sql/tr/09_after_restore_checks.sql`](../sql/tr/09_after_restore_checks.sql), [`sql/tr/10_fix_database_privileges.sql`](../sql/tr/10_fix_database_privileges.sql), [`sql/tr/06_validate_recovery.sql`](../sql/tr/06_validate_recovery.sql) · **Sonuçlar:** [`evidence/recovery-results.tr.md`](../evidence/recovery-results.tr.md)

**Ana noktalar**

- Önce **yeni bir veritabanına** geri yükle ve hasarlı olana dokunma: içinde yedekte olmayan veri hâlâ bulunabilir (burada 500 sipariş).
- Geri yüklemeden sonra şu sırayla: istatistikleri yenile (`ANALYZE`), veritabanı yetkilerini kontrol et, sonra her referans değeri karşılaştır. Kurtarma ancak o zaman biter ve RTO saati ancak o zaman durur.
- Sequence'ler **yedek anındaki konumlarına** döner. Sonraki ekleme, yedekten sonra zaten verilmiş (belki müşterilere gönderilmiş) id'leri yeniden kullanır. Onları kaybolan aralığın ötesine taşı, örneğin `SELECT setval('app.orders_id_seq', 100500);`.
- Kaybolan satırları orijinal id'leriyle `GENERATED ALWAYS` bir identity sütununa geri kopyalamak için eklemede `OVERRIDING SYSTEM VALUE` gerekir; sonra sequence `setval` ile ilerletilir.
- Geri yüklemenin kendisi genellikle RTO'nun en kısa parçasıdır. Burada 28 dk 22 sn'nin 0,69 sn'si; geri kalanı insanlar ve süreçti.

**Püf noktaları**

- ⚠️ `CREATE DATABASE` ile oluşturulan veritabanı varsayılan yetkilere sahiptir (`datacl` `NULL`): **PUBLIC bağlanabilir**. `--create` olmadan yapılan geri yükleme tabloları doldurur ama veritabanının kendi `REVOKE`/`GRANT`'lerini geri getirmez. `pg_database.datacl` değerini orijinalle karşılaştır ve düzelt.
- ⚠️ `pg_dump` varsayılan olarak planlayıcı istatistiklerini içermez. `ANALYZE` çalışana kadar sorgu planları kaba tahminlere dayanır.
- ⚠️ "Geri yükleme hatasız bitti" kurtarmanın sonu değildir. Referans değerlerle yapılan doğrulama sonudur.

<details>
<summary>Kendini kontrol et</summary>

1. `app_rw` ya da `app_ro` üyesi olmayan bir rol, yetki düzeltmesinden önce geri yüklenen veritabanına bağlanmaya çalışıyor. Girebilir mi?
   → Evet. `datacl` `NULL` olduğu için PUBLIC'in `CONNECT` yetkisi var.
2. Geri yüklemeden sonra `last id: orders_id_seq` ne gösterir ve bir sonraki yeni siparişin id'si ne olur?
   → 100000; bir sonraki sipariş 100001 alır: kaybolan bir siparişe zaten ait olan bir id.
3. 100.001–100.500 numaralı siparişleri hasarlı veritabanından geri yüklenene kopyalıyorsun. Neyi kurtarırsın, ne hâlâ kayıptır?
   → Kurtarılan: 500 sipariş kaydı (müşteri, durum, tutar, zaman). Kayıp: iki veritabanında da olmayan 1.000 ürün satırı.

</details>

---

## 8. Kaybolan bir sunucuyu yeniden kurmak

**Dosya:** [`sql/tr/11_check_new_server.sql`](../sql/tr/11_check_new_server.sql) · **Sonuçlar:** [`evidence/recovery-results.tr.md`](../evidence/recovery-results.tr.md)

**Ana noktalar**

- Sunucunun tamamı gittiğinde **iki dosya** gerekir: globals (roller) ve veritabanı yedeği. Biri olmadan diğeri kurtarma değildir.
- Sıra sabittir: **1. globals, 2. veritabanı.** Yedek rollere adlarıyla başvurur (`OWNER TO shop_owner`, `GRANT ... TO app_ro`); roller henüz yoksa bu komutlar başarısız olur.
- **`--create`** ile (pgAdmin: *Include CREATE DATABASE statement*), `postgres` veritabanına bağlıyken geri yükle. Geri yükleme o zaman veritabanını oluşturur ve saklanan yetkilerini ve ayarlarını uygular.
- Tam yeniden kurulumdan sonra iki farklı şeyi kontrol et: **veriyi** (`06_validate_recovery.sql`) ve **güvenliği** (`11_check_new_server.sql`: roller, üyelikler, sahiplik, yetkiler).
- Üretim verisinin kopyasını tutan bir test sunucusu başlı başına bir risktir: test bitince kaldır.

**Püf noktaları**

- ⚠️ Roller eksikken geri yükleme yine bütün satırları yükler ve her özet tutar; ama sahipler `postgres` olur, yetkiler eksik kalır ve PUBLIC bağlanabilir. **Verinin tutması, geri yüklemenin doğru olduğunu kanıtlamaz.**
- ⚠️ Yeni `pg_dump`/`pg_dumpall` sürümleri (2025'ten itibaren) düz SQL dosyalarına `\restrict` ve `\unrestrict` satırları yazar. Bunlar `psql` komutlarıdır; pgAdmin'in Query Tool'u bunları çalıştıramaz. Ya sil ya da dosyayı `psql` ile çalıştır.
- ⚠️ Globals dosyası `CREATE ROLE postgres` satırını ve eski sunucunun `postgres` parola hash'ini içerir. Yeni sunucuda ilk satır hata verir, ikincisi süper kullanıcı parolasını değiştirir. Bilinçli karar ver; bu laboratuvarda iki satır da silindi.
- ⚠️ pgAdmin bir dosyayı tek parça çalıştırır: tek bir hata, içindeki **hiçbir şeyin** uygulanmadığı anlamına gelir.

<details>
<summary>Kendini kontrol et</summary>

1. Yeni bir sunucuda önce yedeği, sonra globals'ı geri yüklüyorsun. `app` şemasının sahibi kim olur?
   → `postgres`, yani geri yüklemeyi çalıştıran kullanıcı.
2. Bu yanlış sırada `06_validate_recovery.sql` özetleri yine tutar mı?
   → Evet. Satırlar aynıdır; yalnızca sahiplik ve yetkiler yanlıştır.
3. r8 adımında neden doğrudan `--create` kullanılamadı?
   → Aynı sunucuda `shop_recovery` adında bir veritabanı zaten vardı.

</details>

---

## 9. Yedekleme politikası ve runbook

**Dosyalar:** [`docs/BACKUP_POLICY.tr.md`](BACKUP_POLICY.tr.md), [`docs/RECOVERY_RUNBOOK.tr.md`](RECOVERY_RUNBOOK.tr.md)

**Ana noktalar**

- Bir **yedekleme politikası** şunları cevaplar: ne yedeklenir, ne sıklıkla, nerede tutulur, ne kadar süre, kim sorumludur ve nasıl test edilir. RPO ve RTO hedeflerini de belirtir.
- Yedekleme sıklığı **en kötü durumdaki RPO**'yu belirler: günde bir yedekle 24 saate yakın değişiklik kaybolabilir. Yedekten kısa süre sonra yaşanan şanslı bir olay bunu değiştirmez.
- **3-2-1 kuralı:** 3 kopya, 2 tür depolama, 1'i başka bir konumda. Veritabanıyla aynı diskteki bir yedek, o diskin kaybına karşı koruma değildir.
- **Saklama süresi** önemlidir, çünkü bazı hasarlar geç fark edilir: üç gün sonra bulunan yanlış bir `UPDATE`, üç günden eski bir yedeğe ihtiyaç duyar.
- Bir **runbook**, bilgiyi başka birinin gece 03:00'te uygulayabileceği adımlara çevirir. Ölçülen RTO 28 dakikaydı ve geri yükleme bunun bir saniyesini bile almadı; runbook insan kısmını kısaltır.
- **Sınırları** dürüstçe yaz: elle alınan yedekler, tek kopya, PITR yok, şifreleme yok. Bunları bilmek işin parçasıdır.

**Püf noktaları**

- ⚠️ Hiç test edilmeyen bir politika bir dilektir. Test geri yüklemelerini planla, sürelerini ve sonuçlarını kaydet.
- ⚠️ RPO saat değil dakika olmak zorundaysa günlük `pg_dump` bunu karşılayamaz. Bunun için WAL arşivleme ve belirli bir ana dönme (PITR) gerekir.
- ⚠️ Kurtarmadan sonra hemen **yeni bir yedek** al: eskisi kurtarılan satırları ve taşınan sequence'leri içermez.

<details>
<summary>Kendini kontrol et</summary>

1. Yedekler her gece 02:00'de alınıyor. En kötü durumda ne kadar veri kaybolur?
   → Yaklaşık 24 saat: bir sonraki yedekten hemen önce yaşanan bir olay, son yedekten beri olan her şeyi kaybettirir.
2. Yanlış bir `UPDATE` 10 gün sonra fark ediliyor. Yedekler 7 gün tutuluyor. Veri yedeklerden kurtarılabilir mi?
   → Hayır. Saklanan her yedek zaten yanlış değerleri içeriyor; saklama süresi çok kısaydı.
3. İş birimi 5 dakikalık bir RPO istiyor. Günlük `pg_dump` yeterli mi?
   → Hayır. WAL arşivleme ile belirli bir ana dönme (ya da replikasyon) gerekir.

</details>
