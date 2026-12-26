# reverse — MANUAL çekirdek normatif sözleşmesi

**Slice:** `REV-MANUAL-CONTRACT-01`; düzelticiler
`REV-MANUAL-CONTRACT-02`, `REV-MANUAL-CONTRACT-03`; O2 düzeltmesi
`REV-MANUAL-CORE-01-S5`; R-0004 O2 temizliği
`REV-CLASSIFICATION-CODE-CLEANUP-01`; B15 public işlevleri
`REV-OBSERVATION-SUMMARY-API-01`; B09 data-plane SINGLE
`REV-SINGLE-MODE-01-S1`; B10 data-plane PANEL `REV-PANEL-MODE-01-S1`

**Owner · Reviewer:** `-01` Codex · Claude; `-02` Claude · Codex;
`-03` Codex · Claude; `-S5` Claude · Codex;
`REV-CLASSIFICATION-CODE-CLEANUP-01` Claude · Codex;
`REV-OBSERVATION-SUMMARY-API-01` Claude · Codex;
`REV-SINGLE-MODE-01-S1` Codex · Claude;
`REV-PANEL-MODE-01-S1` Codex · Claude

**Dayanak:** `governance/DECISIONS.md` S-0002, S-0002-A1, P-0001, R-0002,
S-0003, P-0002, R-0003, S-0004, P-0003, S-0010 ve onu onaylayan P kaydı;
S-0018 ve onu onaylayan P kaydı; S-0022 ve onu onaylayan P kaydı;
S-0025, S-0025-A1 ve onları onaylayan P-0039; S-0027,
S-0027-A1, S-0027-A2, S-0027-A3 ve onları onaylayan P-0042

Bu belge Aşama 1 MANUAL çekirdeğinin veri, işlev, güvenlik ve kabul
sözleşmesidir. Common Lisp üretim kodu veya test uygulaması değildir. Belge ancak
reviewer kapanışında exact uygulama commit'i ve bu dosyanın SHA-256 özeti
`governance/DECISIONS.md` içinde birlikte bağlandığında kabul edilmiş normatif
sözleşme olur.

## 1. Amaç, sınır ve kapsam dışı işler

MANUAL çekirdek, yapay zekâ veya editör olmadan aşağıdaki işi yapar:

1. Bellekte oluşturulmuş kanıt ve iddia kayıtlarını doğrular.
2. İddiayı geçerli kanıtlardan sınıflandırır.
3. Sınıflandırmayı yedi insan-okur gösterim etiketinden birine dönüştürür.
4. İddia, kanıt ve koşum girdilerinden sınıflandırmaları kanonik yolla türetip
   provenance taşıyan gösterimden bağımsız rapor modelini kurar.
5. Rapor modelinin kapanışını ve türetilmiş sınıflandırmalarını yeniden
   doğrulayıp deterministik Markdown metnine dönüştürür.
6. Doğrulanmış iki gözlem koleksiyonunu iddia kimliği bazında eşleşen,
   çelişen veya belirsiz bilgi olarak karşılaştırır.
7. Önceden kaydedilmiş test kanıtlarını run kapısından geçirip hüküm
   sayılarını ve ait oldukları iddiaları özetler.

Çekirdek Claude, Codex, Emacs, SLIME veya panel köprüsünü bilmez. Model
değerlendirmesi yalnız güvenilmeyen bir kanıt türüdür. `REV-MANUAL-CORE-01`
R-0010 kapanışında Aşama 1 yalnız `manual` inceleme modunu uyguluyor,
`single` ile `panel`i reddediyordu. `REV-SINGLE-MODE-01-S1` yalnız data-plane
`single`ı normatif hedefe ekledi. `REV-PANEL-MODE-01-S1` data-plane `panel`i
normatif hedefe ekler: bu belgenin güncel kapsamı `manual`, `single` ve
`panel`dır.

Bu sözleşmenin ve ilk MANUAL çekirdek slice'ının kapsamı dışında olanlar:

- canlı model çağrısı, prompt/protocol, provider/API/SDK, credential, ağ,
  timeout/retry, streaming, cache, concurrency ve harcama;
- PANEL'in SINGLE'dan ölçülebilir fayda iddiası;
- JSON/YASON, dosyadan içe aktarım veya başka dış kalıcılık;
- Common Lisp reader ile veri alma, `load` veya `eval`;
- Emacs, SLIME, Ghidra, binutils veya başka araç adaptörü;
- SBCL trace/IR parser'ı;
- Deney B ve C, disassembly ve performans kazanımı iddiası;
- ağ erişimi, paket indirme, kurulum veya güncelleme.

`compare-observations` ve `summarize-test-results` S-0002-A1 F2 ile `ERTELE`
edilmiş, `REV-OBSERVATION-SUMMARY-API-01` (S-0022) ile Bölüm 7.6–7.7'de public
yüzeye eklenmiştir.

`single` veri sınırının canlı model çağrısı anlamına gelmediği bağlayıcıdır.
Prompt/protocol, provider API/SDK, credential, ağ, token/bütçe/harcama,
timeout/retry, streaming, cache ve concurrency ayrı
`REV-SINGLE-LIVE-INTEGRATION-01` (`needs-owner-input`) işidir.

`panel` veri sınırı da canlı participant çağrısı veya köprü otomasyonu
değildir. Bunlar `REV-PANEL-LIVE-INTEGRATION-01` (`needs-owner-input`),
SINGLE'dan ölçülebilir fark iddiası ise
`REV-PANEL-BENEFIT-01` (`deferred`) işidir. Owner raporu §12 Aşama 5'in
“tek modelden farkı ölçülebilir” teslimi bu contract ile karşılanmaz.

Owner raporu satır 468 uyarınca mevcut yerel köprü salt-okunur incelenmiştir.
Commit `9db66046d547fe8be97decfe4f81cfd48260e021` snapshot'ında BODY serbest
metindir, exact char count ve UTF-8 SHA-256 ile çerçevelenir, `read`/`eval`
edilmez. Bu yalnız snapshot-default transport uyumluluğudur: automatic BODY
en çok 524.288 UTF-8 byte, bütün envelope—header'lar, blank separator, BODY,
BODY sonrası iki LF, baton ve baton sonrası final LF dahil—en çok 4.194.304
byte olabilir. Daha büyük package için chunking, defcustom veya protokol
değişikliği canlı entegrasyon işine aittir.

### 1.1 S1–S2 ara durumu

Bu B10 S1 sözleşmesi reviewer tarafından kapanırsa yalnız contract commit'i
ile iki contract SHA'sını bağlar. B09 S2 ile `manual` ve `single` shipped
runtime'da desteklenir. Ayrı B10 S2 implementation kapanışına kadar shipped
production önceki davranışı korur: core `panel` için
`unsupported-review-mode`, JSON decode `"panel"` için D11 `invalid-value`
verir. Bu cümle yalnız tarihsel ara-durumdur: B10 S2 kapanışında
`unsupported-review-mode` güncel condition/diagnostic/cause kümelerinden
emekli edilir ve bu §1.1 uygulama durumu tarihsel not olarak kalır. S2
kapanışına kadar PANEL implemented veya kullanılabilir diye sunulamaz.

## 2. Ortak türler, eksik değer ve boyut sınırları

### 2.1 Sabit enum'lar

Uygulama aşağıdaki kapalı enum kümelerini kullanır; bilinmeyen sembol sessizce
kabul edilmez.

| Ad | İzinli değerler |
|---|---|
| `source-kind` | `human`, `model`, `tool`, `system` |
| `review-mode` | `manual`, `single`, `panel` |
| `evidence-kind` | `observation`, `test`, `proof`, `model-assessment` |
| `execution` | `not-run`, `ran` |
| `verdict` | `unresolved`, `supported`, `contradicted`, `inconclusive` |
| `assessment-stance` | `supports`, `contradicts`, `uncertain`, `not-applicable` |
| `proof-check-kind` | `checker-run`, `human-check`, `not-applicable` |
| `profile` | `correctness`, `measurement` |
| `display-label` | `observed`, `hypothesis`, `tested`, `proved`, `contradicted`, `inconclusive`, `not-run` |

`manual`, `single` ve `panel` desteklenir. Kapalı küme dışı değer
`invalid-review-mode`dur. Tarihsel R-0010 ve R-0026 kapanışlarında sırasıyla
`single`/`panel` ve sonra yalnız `panel` reddediliyordu;
`REV-PANEL-MODE-01` güncel davranışta `unsupported-review-mode`u emekli eder.

#### 2.1.1 SINGLE provenance ve sonuç değişmezliği

- Bir review package veya report-model içindeki header, claim ve evidence
  kayıtları `manual` ile `single`ı birbirinden bağımsız taşıyabilir. Header
  modu child modlarını kısıtlamaz; miras, coercion, majority veya otomatik
  yükseltme yoktur.
- `source-id`, input'ta verilen string olarak exact korunur; uydurulmaz,
  varsayılanlanmaz, provider/model adından türetilmez, normalize edilmez veya
  başka kayıttan kopyalanmaz. `single`, her kayıt için `source-kind=model`
  şartı getirmez; `model-assessment`ın mevcut model-source kuralı değişmez.
- Yalnız `review-mode` alanı `manual` ↔ `single` değiştirilen her girdide
  —geçerli veya geçersiz— modu yankılayan provenance ve onu taşıyan
  Markdown/JSON byte'ları dışında sonuç aynıdır. Geçersiz girdilerde
  diagnostic kod/payload/sırası, condition türü/payload'u ve JSON
  code/path/cause; geçerli girdilerde classification, display-label, closure,
  observation comparison ve test summary aynıdır. Model stance teknik hüküm
  değildir.

#### 2.1.2 PANEL provenance, composition ve sonuç değişmezliği

- Header, claim ve evidence mode'ları bağımsızdır; miras, coercion veya
  header-child eşitliği yoktur. Yalnız report header `review-mode=panel`
  report-level PANEL composition ve görünümünü açar. Başka header altında
  child `panel` provenance'ı geçerlidir fakat PANEL görünümünü açmaz.
- PANEL participant, evidence closure içindeki `kind=model-assessment`
  kayıtlarının exact `source-id` değeridir. Participant sırası closure'daki
  ilk görünüm sırasıdır; child review-mode'u sayıma katılmaz. `source-id`
  uydurulmaz, normalize edilmez veya başka kayıttan kopyalanmaz.
- PANEL header altında distinct participant sayısı yalnız 1 veya 2 olabilir:
  bir participant `single-review`, iki participant `two-review` panel-state
  üretir. Sıfır veya ikiden çok participant
  `invalid-panel-participant-count` condition'ıdır. Aynı otherwise-valid
  kayıtlar `manual`/`single` header ile kurulabilir; model yokluğu çekirdeği
  durdurmaz.
- Aynı claim için aynı participant source-id ile ikinci model-assessment
  yasaktır; closure sırasındaki ikinci kayıt `duplicate-panel-assessment`
  condition'ıdır. Bir veya iki assessment teknik evidence değildir;
  agreement/disagreement classification ya da display-label'ı yükseltmez.
- Geçerli veya geçersiz bir record-level girdide yalnız review-mode
  `manual`/`single`/`panel` arasında değiştirilirse modu yankılayan alanlar
  dışında diagnostic sırası/payload'u, condition ve classification sonucu
  aynıdır. Bilinçli tek fark report header `panel`in aşağıdaki composition
  kapısını açmasıdır.
- Her kullanılan model-assessment için teknik ilişki yalnız stance ile
  teknik evidence önceliğinden çıkan claim verdict-state'inden türetilir:
  `supports+contradicted` veya `contradicts+supported` → `conflicts`;
  `supports+supported` veya `contradicts+contradicted` → `consistent`;
  diğer bütün çiftler → `no-technical-verdict`. Bu ilişki hükmü değiştirmez;
  iddia kapsamını yeniden değerlendirmek insan eylemidir.

### 2.2 Eksik değer

Zorunlu alan yoksa uygulama sıfır, boş metin, rastgele kimlik veya başka bir
varsayılan uydurmaz. Alan `missing` durumuna girer ve ilgili tanı üretilir.
`not-applicable`, yalnız bu sözleşmenin açıkça izin verdiği alanlarda geçerli bir
değerdir; `missing` ile aynı değildir.

### 2.3 Değişmezlik

Public işlevler giriş kayıtlarını ve giriş koleksiyonlarını değiştirmez. Çıktılar
yeni değerlerdir. Uygulama `defstruct`, vektör veya hash tablosu seçebilir; bu
seçim gözlenebilir sözleşmeyi değiştiremez. Girdi koleksiyonunun sırası ancak bu
belgede açıkça belirtildiği yerde anlam taşır.

### 2.4 Sınırlar

Sınırlar tasarım seçimidir; dış girdinin güvenilir olduğu varsayımı değildir.

| Sınır | Değer |
|---|---:|
| Kimlik alanı UTF-8 uzunluğu | 1–256 bayt |
| Repo-relative yol UTF-8 uzunluğu | 1–4096 bayt |
| Tek serbest-metin alanı UTF-8 uzunluğu | en çok 65.536 bayt |
| Bir koleksiyondaki eleman sayısı | en çok 4.096 |
| Bir rapordaki iddia sayısı | en çok 4.096 |
| İç içe kayıt/koleksiyon derinliği | en çok 16 |
| Bir kaydın bütün metin alanlarının toplam UTF-8 uzunluğu | en çok 1.048.576 bayt |
| Üretilen Markdown'ın UTF-8 uzunluğu | en çok 4.194.304 bayt |

Toplam metin boyutu, kaydın bütün string değerlerinin UTF-8 bayt uzunluklarının
toplamıdır; keyword adları ve sayısal alanlar bu toplama girmez. Sınır aşımı
`size-limit-exceeded` tanısıdır. Yol mutlak olamaz, `..` bileşeni içeremez ve repo
kökünden kaçamaz.

Koleksiyon sınırı girdi koleksiyonlarına ve kayıt içi vektörlere uygulanır.
`compare-observations` çıktı vektörü iki girdinin iddia kimliklerinin
birleşimidir; en çok 8.192 elemandır. Bu üst sınır iki girdi sınırından
türediği için ayrıca condition üretmez.

Kayıt başına toplam metin sınırı Bölüm 3.7–3.8 çıktı kayıtlarına uygulanmaz;
bu kayıtlar çağıran girdisi değildir ve metinleri girdi sınırlarından türeyen
exact üst sınırla sınırlıdır. Bir `observation-comparison-record` bir iddia
kimliği ve en çok 8.192 evidence kimliği taşır; toplam metni en çok 2.097.408
bayttır. Bir `test-results-summary-record` en çok 4.096 iddia kimliği taşır;
toplam metni en çok 1.048.576 bayttır. Bu türetilmiş üst sınırlar da
condition üretmez.

Bir değerlendirme paketindeki bağımsız birincil kimlikler—claim/evidence/report
ortak başlığındaki `id` ile run kaydındaki `run-id`—bütün kayıt türleri arasında
**global olarak benzersizdir**. Classification kaydındaki `claim-id` bağımsız
kimlik değil, mevcut claim'e referanstır ve onunla eşleşmek zorundadır. Birincil
kimliği tür başına yeniden kullanmak `global-id-collision` tanısıdır.

## 3. Kayıt şemaları

### 3.1 Ortak başlık

Her `evidence-record`, `claim-record` ve `report-model` aşağıdaki alanları taşır.
Bu tablodaki `source-kind` + `source-id` çifti, zorunlu `author/source` atfıdır;
alanlardan biri olmadan atıf tamamlanmış sayılmaz.

| Alan | Tür | Zorunlu | Eksik/geçersiz davranışı | Mutasyon |
|---|---|---|---|---|
| `id` | sınırlar içindeki benzersiz string | evet | `missing-record-id` / `invalid-record-id` | yok |
| `source-kind` | kapalı enum | evet | `missing-source-kind` / `invalid-source-kind` | yok |
| `source-id` | 1–256 UTF-8 bayt string | evet | `missing-source-identity` / `invalid-source-identity` | yok |
| `review-mode` | kapalı enum | evet | `missing-review-mode` / `invalid-review-mode` | yok |
| `scope` | boş olmayan serbest metin | evet | `missing-scope` / `invalid-scope` | yok |
| `assumptions` | boş olmayan string vektörü veya `not-applicable` | evet | `missing-assumptions` / `invalid-assumptions` | yok |

Kimliği bilinmeyen insan veya model için kimlik uydurulmaz. Böyle bir kayıt
`missing-source-identity` tanısı alır ve dependent sınıflandırma durur.

### 3.2 `evidence-record`

Ortak başlığa ek alanlar:

| Alan | Tür | Zorunlu | Kural |
|---|---|---|---|
| `claim-id` | kayıt kimliği | evet | Var olan tek iddiaya bağlanır. |
| `kind` | `evidence-kind` | evet | Enum dışı değer reddedilir. |
| `execution` | `execution` | evet | `not-run` başarılı koşum anlamına gelmez. |
| `verdict` | `verdict` | evet | Aktivite ve doğruluk hükmü ayrı kalır. |
| `detail` | serbest metin | evet | Komut gibi görünse bile veridir. |
| `artifact-refs` | repo-relative yol/kimlik vektörü | koşullu | Observation ve proof için aşağıdaki kurallar geçerli. |
| `test-id` | kimlik veya `not-applicable` | koşullu | Test türünde zorunlu. |
| `verification-run-id` | kimlik veya `not-applicable` | koşullu | Çalışmış testte ve checker ile kontrol edilmiş proof'ta zorunlu. |
| `proof-model` | serbest metin veya `not-applicable` | koşullu | Proof türünde zorunlu. |
| `proof-check-kind` | kapalı enum | koşullu | Proof yürütme provenance'ını belirtir. |
| `assessment-stance` | kapalı enum | koşullu | Yalnız model assessment'ta `not-applicable` olamaz. |

Koşullu alan matrisi aşağıdadır. `R` zorunlu ve boş olmayan, `O` mevcutsa geçerli
ve boş olabilen vektör, `C` aşağıdaki yürütme kuralına bağlı, `NA` ise değerin tam olarak
`not-applicable` olması demektir.

| Alan | observation | test | proof | model-assessment |
|---|---|---|---|---|
| `artifact-refs` | R | O | C | O |
| `test-id` | NA | R | NA | NA |
| `verification-run-id` | NA | C | C | NA |
| `proof-model` | NA | NA | R | NA |
| `proof-check-kind` | NA | NA | C | NA |
| `assessment-stance` | NA | NA | NA | R |

Tam tür ve yürütme kuralları:

- `observation`: `execution=ran`; en az bir `artifact-ref`; verdict dört kapalı
  değerden biri olabilir. Koşullu tablodaki diğer alanlar `not-applicable`dır.
- `test`: `test-id` zorunludur. `execution=not-run` ise run-id
  `not-applicable`, verdict yalnız `unresolved` veya `inconclusive`dır.
  `execution=ran` ise var olan eksiksiz run-id zorunlu, verdict
  `supported`, `contradicted` veya `inconclusive`dır; `unresolved` geçersizdir.
- `proof`: boş olmayan `proof-model` her durumda zorunludur.
  `execution=not-run` iken `proof-check-kind` ve run-id `not-applicable`, verdict
  yalnız `unresolved` veya `inconclusive`, artefaktlar opsiyoneldir.
  `execution=ran` iken en az bir artefakt, verdict `supported`, `contradicted`
  veya `inconclusive` ve check-kind `checker-run` ya da `human-check` olmalıdır.
  `checker-run` eksiksiz run-id ister. `human-check`, `source-kind=human` ve
  run-id `not-applicable` ister; ortak başlığın `source-id` alanı insan
  provenance'ıdır. Destekleyen proof ayrıca evidence kaydında açık, boş olmayan
  assumptions vektörü ister.
- `model-assessment`: `source-kind=model`, `execution=ran` ve
  `assessment-stance` zorunludur. Teknik verdict yalnız `unresolved` veya
  `inconclusive`dır. `supports` veya `contradicts` stance'ı teknik hüküm değildir.

Bu matrisin tersine dolu bir `NA` alanı `field-must-be-not-applicable`; `R` alanı
eksikse alanın `*-required` tanısı; kapalı enum dışıysa ilgili `invalid-*`
tanısı üretilir. `artifact-refs` içindeki her değer yol/kimlik sınırlarına uyar.

### 3.3 `claim-record`

Ortak başlığa ek alanlar:

| Alan | Tür | Zorunlu | Kural |
|---|---|---|---|
| `statement` | serbest metin | evet | Boş olamaz. |
| `evidence-ids` | benzersiz kimlik vektörü | evet | Eksikse `missing-evidence-ids`; boş olabilir; her kimlik giriş evidence kümesinde tam bir kez bulunur. |

İddia, kendi sınıflandırma sonucunu taşımaz. Sonuç her zaman
`classify-claim` ile giriş kanıtlarından yeniden üretilir.

### 3.4 `verification-run-record`

Her doğrulama koşumu aşağıdaki alanları taşır:

| Alan | Tür | Zorunlu |
|---|---|---|
| `run-id` | benzersiz kimlik | evet |
| `exact-commit` | 40 küçük-hex Git SHA | evet |
| `sbcl-version` | boş olmayan string | evet |
| `platform` | boş olmayan string | evet |
| `profile` | `correctness` veya `measurement` | evet |
| `fasl-cache-directory` | güvenli repo-relative yol | evet |
| `seed` | tamsayı veya `not-applicable` | evet |
| `input-version` | boş olmayan string | evet |
| `configuration-id` | boş olmayan string | evet |
| `metrics` | benzersiz anahtarlı sayısal değer vektörü veya `not-applicable` | evet |
| `exit-code` | tamsayı | evet |
| `failure-code` | kararlı keyword veya `not-applicable` | evet |

İlk beş alan (`exact-commit`, `sbcl-version`, `platform`, `profile`,
`fasl-cache-directory`) koşum damgalarıdır. Run kapısı `classify-claim` Bölüm 6
adım 8'de uygulanır; `build-report-model` bu kapıyı Bölüm 7.4 adım 6'daki
kanonik `classify-claim` çağrıları üzerinden kullanır. Her run için şu sırayla
tek condition üretir:

1. Başvurulan run kaydı yoksa (yalnız `classify-claim`) veya beş damgadan biri
   eksikse `incomplete-verification-run`.
2. Damga mevcut ama türü, SHA/yol biçimi veya enum değeri geçersizse
   `malformed-verification-run-stamp`.
3. Beş damga mevcut ve geçerli olduğu hâlde Bölüm 4.2'deki başka herhangi bir
   run tanısı varsa (`run-id`, `seed`, `input-version`, `configuration-id`,
   `metrics`, `exit-code` veya `failure-code` eksik/geçersiz ya da kayıt-düzeyi
   sınır aşımı) bu sıralı tanıları taşıyan `invalid-verification-run-record`.

Bu üç durumdaki koşum başka koşumla teknik olarak karşılaştırılamaz ve kanıt
değildir. `not-applicable`, `seed` ve `metrics` için izinli değerdir; `missing`
ile aynı değildir.

Koşum ile teknik hüküm tutarlılığı:

- Çalışmış `test` için `supported`, `exit-code=0` ve
  `failure-code=not-applicable` ister.
- Çalışmış `test` için `contradicted`, sıfırdan farklı exit-code ve
  `not-applicable` olmayan kararlı failure-code ister.
- Çalışmış `test` için `inconclusive`, her iki sonlanma biçimine de izin verir;
  fakat gerçek exit/failure alanları aynen kaydedilir ve destek hükmü üretmez.
- `checker-run` proof için `supported` ve `contradicted` aynı exit/failure
  eşlemesini kullanır; `inconclusive` yine hüküm yükseltmez.
- `human-check` proof bir run kaydına dayanmaz; `source-kind=human`, `source-id`
  ve en az bir artefakt birlikte provenance'dır. Rapor bunun insan kontrolü
  olduğunu açıkça gösterir.

Run kapısından geçmiş kayıtta bu eşleşmelerin ihlali testte
`test-run-verdict-mismatch`, checker-run proof'ta `proof-run-verdict-mismatch`
condition'ıdır. Çalışmış proof için checker veya insan provenance'ının yokluğu
run'a bakmadan evidence kaydında görülür: `proof-run-provenance-missing`
Bölüm 4.1 evidence tanısıdır ve `classify-claim`'de yalnız
`invalid-evidence-record` içinde iletilir. Hiçbiri teknik etiket üretmek için
kullanılamaz.

### 3.5 `classification-record`

`classify-claim` çıktısıdır:

| Alan | Tür |
|---|---|
| `claim-id` | kimlik |
| `kind-state` | `claim-only`, `observation`, `test`, `proof`, `model-assessment` |
| `execution-state` | `not-run`, `ran` |
| `verdict-state` | `unresolved`, `supported`, `contradicted`, `inconclusive` |
| `context-state` | `complete-with-assumptions`, `complete-not-applicable`, `missing-scope`, `missing-assumptions` |
| `display-label` | yedi etiketten biri |
| `used-evidence-ids` | kimlik vektörü |
| `diagnostics` | kararlı tanı vektörü |

`context-state`, `claim-record` ortak başlığındaki `scope` ve `assumptions`
alanlarından türetilir. Evidence kayıtlarındaki scope/assumptions doğrulanır,
ama claim'deki eksik context'i tamamlamış gibi kullanılamaz.

### 3.6 `report-model`

Ortak başlığa ek olarak aşağıdaki alanları taşır:

| Alan | Tür ve sıra | Kaynak |
|---|---|---|
| `title` | boş olmayan serbest metin | report başlığı girdisi |
| `claims` | sırası korunmuş `claim-record` vektörü | `build-report-model` claim girdisi |
| `classifications` | claim'lerle aynı sıra ve sayıda `classification-record` vektörü | yalnız `classify-claim` çıktıları |
| `evidence-closure` | `evidence-record` vektörü | aşağıdaki deterministik kapanış |
| `run-closure` | `verification-run-record` vektörü | aşağıdaki deterministik kapanış |

**Evidence kapanışı:** claim'ler giriş sırasıyla, her claim'in `evidence-ids`
alanı kendi sırasıyla gezilir. Her evidence kimliği `string=` ile daha önce
görülmediyse ilk göründüğü konumda tam bir kez eklenir; sonraki başvurular
yeniden eklenmez. Bu açık dedup kuralıdır, global kimlik benzersizliğinin sonucu
değildir. `build-report-model` kaydı girdi evidence vektöründe kimlikle arar;
`render-report` beklenen kimlik sırasını claim'lerden kurar ve kaydı modelin
kendi `evidence-closure` vektöründe kimlikle arar. Girdi evidence vektöründe
olup bu kapanışta bulunmayan ilk kayıt `orphan-evidence-record` tanısıdır;
sessizce düşürülmez.

**Run kapanışı:** evidence kapanışı sırasıyla gezilir; `not-applicable` olmayan
her `verification-run-id`, `string=` ile daha önce görülmediyse run kaydı ilk
başvuru sırasında tam bir kez eklenir; sonraki başvurular yeniden eklenmez.
Başvurulan kimliğin run kapanışında karşılığı yoksa `unknown-run-reference`;
girdi run vektöründe olup kapanışta bulunmayan ilk kayıt
`unreferenced-run-record` tanısıdır. Hiçbir koşum sessizce düşürülmez.

Bu bölüm ve Bölüm 7.4–7.5 diagnostic payload'larındaki bütün `index` ve
`input-index` değerleri **sıfır tabanlıdır**.

**PANEL composition:** Yalnız header `review-mode=panel` ise evidence closure
içindeki model-assessment kayıtları participant ve duplicate kapılarına girer.
Distinct participant kümesi source-id exact string'lerinden ilk-görünüm
sırasıyla kurulur. Her claim için kullanılan assessment'lar classification
`used-evidence-ids` sırasından seçilir. Claim state: assessment yoksa
`no-assessment`; bir distinct participant varsa `single-review`; iki
participant ve stance'lar aynıysa `agreement`, farklıysa `disagreement`dır.
Duplicate kapısı nedeniyle participant başına claim başına en çok bir kayıt
vardır. Bu state'ler report-model struct alanı değildir; closure ve
classification'dan deterministik türetilen PANEL görünümüdür.

Geçerli report-model'de claim ve classification sayıları/kimlikleri/sıraları
birebir eşleşir; `evidence-closure` ve `run-closure` yukarıdaki algoritmanın
çıktısıyla kayıt-içeriği ve sıra bakımından aynıdır. Classification kayıtları
çağıran girdisi değildir ve yalnız `classify-claim` ile türetilir.

### 3.7 `observation-comparison-record`

`compare-observations` çıktı vektörünün elemanıdır:

| Alan | Tür |
|---|---|
| `claim-id` | kimlik |
| `outcome` | `matching`, `conflicting`, `uncertain` |
| `shared-verdict` | `supported`, `contradicted` veya `not-applicable` |
| `left-evidence-ids` | kimlik vektörü |
| `right-evidence-ids` | kimlik vektörü |

`outcome` ve `shared-verdict` Bölüm 7.6 seçim adımlarıyla türetilir.
`left-evidence-ids` ve `right-evidence-ids` kendi girdilerinin sırasını korur;
biri boş olabilir, ikisi birden boş olamaz. Bu kayıt çağıran girdisi değildir
ve kayıt doğrulama tanı kodu yoktur.

### 3.8 `test-results-summary-record`

`summarize-test-results` çıktısıdır:

| Alan | Tür |
|---|---|
| `total-count` | negatif olmayan tamsayı |
| `supported-count` | negatif olmayan tamsayı |
| `contradicted-count` | negatif olmayan tamsayı |
| `inconclusive-count` | negatif olmayan tamsayı |
| `not-run-count` | negatif olmayan tamsayı |
| `claim-ids` | kimlik vektörü |

`total-count`, diğer dört sayının toplamıdır. Sayaç ve `claim-ids` kuralları
Bölüm 7.7'dedir. Bu kayıt çağıran girdisi değildir ve kayıt doğrulama tanı kodu
yoktur.

## 4. Doğrulama tanıları ve condition'lar

### 4.1 `validate-evidence-record` tanı kodları

Tanı vektörü önce alanın aşağıdaki kanonik sırasına, aynı alanda kod adına göre
sıralanır: ortak başlık sırası; `claim-id`, `kind`, `execution`, `verdict`,
`detail`, `artifact-refs`, `test-id`, `verification-run-id`, `proof-model`,
`proof-check-kind`, `assessment-stance`; en son kayıtlar-arası kurallar.

| Alan/kural | Kararlı tanı kodları |
|---|---|
| `id` | `missing-record-id`, `invalid-record-id` |
| `source-kind` | `missing-source-kind`, `invalid-source-kind` |
| `source-id` | `missing-source-identity`, `invalid-source-identity` |
| `review-mode` | `missing-review-mode`, `invalid-review-mode` |
| `scope` | `missing-scope`, `invalid-scope` |
| `assumptions` | `missing-assumptions`, `invalid-assumptions` |
| `claim-id` | `missing-claim-id`, `invalid-claim-id` |
| `kind` | `missing-evidence-kind`, `invalid-evidence-kind` |
| `execution` | `missing-execution`, `invalid-execution` |
| `verdict` | `missing-verdict`, `invalid-verdict` |
| `detail` | `missing-detail`, `invalid-detail` |
| `artifact-refs` | `artifact-refs-required`, `invalid-artifact-ref` |
| `test-id` | `test-id-required`, `invalid-test-id`, `field-must-be-not-applicable` |
| `verification-run-id` | `verification-run-id-required`, `invalid-verification-run-id`, `field-must-be-not-applicable` |
| `proof-model` | `proof-model-required`, `invalid-proof-model`, `field-must-be-not-applicable` |
| `proof-check-kind` | `proof-check-kind-required`, `invalid-proof-check-kind`, `field-must-be-not-applicable` |
| `assessment-stance` | `assessment-stance-required`, `invalid-assessment-stance`, `field-must-be-not-applicable` |
| observation çapraz kuralı | `observation-must-be-ran` |
| test çapraz kuralları | `test-not-run-verdict-invalid`, `test-ran-verdict-invalid` |
| proof çapraz kuralları | `proof-not-run-verdict-invalid`, `proof-ran-verdict-invalid`, `proof-assumptions-required`, `proof-run-provenance-missing` |
| model çapraz kuralları | `model-source-kind-required`, `model-must-be-ran`, `model-verdict-invalid` |
| bütün kayıt/sınır | `size-limit-exceeded` |

Birden çok `NA` alanı doluysa `field-must-be-not-applicable` her alan için alan
adıyla ayrı tanıdır. `validate-evidence-record` bu alan kusurlarında condition
sinyallemez; immutable tanı vektörü döndürür.

### 4.2 Diğer kayıtların kararlı tanıları

Bu kayıtların tanı vektörleri Bölüm 4.1 sıralama kuralını kullanır: varsa ortak
başlık alanları, sonra aşağıda listelenen alan sırası, en son kayıt-düzeyi
`size-limit-exceeded`; aynı alanda kod adına göre.

- Claim başlığı ortak tabloyu kullanır; ek alan sırası `statement`, sonra
  `evidence-ids`dir. Kodları `missing-statement`, `invalid-statement`,
  `missing-evidence-ids`, `invalid-evidence-id` ve
  `duplicate-evidence-id`dır.
- Report başlığı ortak tabloyu kullanır; ek kodları `missing-title` ve
  `invalid-title`dır.
- Run kaydında her alan için eksik/geçersiz kodu sırasıyla:
  `missing-run-id`/`invalid-run-id`,
  `missing-exact-commit`/`malformed-exact-commit`,
  `missing-sbcl-version`/`malformed-sbcl-version`,
  `missing-platform`/`malformed-platform`,
  `missing-profile`/`malformed-profile`,
  `missing-fasl-cache-directory`/`malformed-fasl-cache-directory`,
  `missing-seed`/`invalid-seed`, `missing-input-version`/`invalid-input-version`,
  `missing-configuration-id`/`invalid-configuration-id`,
  `missing-metrics`/`invalid-metrics`, `missing-exit-code`/`invalid-exit-code`,
  `missing-failure-code`/`invalid-failure-code`dır.
- `classification-record` için kayıt doğrulama tanı kodu yoktur.
  Classification yalnız `classify-claim` çıktısıdır; çağıran-yazımı
  classification girdisi yoktur (Bölüm 7.4). Bir report-model'deki
  classification sapması Bölüm 7.5 adım 7'deki ilişkisel tanılarla görünür.
- Claim, report başlığı ve run kayıtlarında kayıt-düzeyi
  Bölüm 2.4 sınır aşımı, alan tanılarından sonra gelen `size-limit-exceeded`
  kodudur.
- Report-model ilişkisel kodlarının normatif sırası:
  `claim-classification-count-mismatch`,
  `claim-classification-id-mismatch`, `evidence-closure-mismatch`,
  `orphan-evidence-record`, `unknown-run-reference`, `run-closure-mismatch`,
  `unreferenced-run-record`, `report-rederivation-failed`,
  `classification-mismatch`dır. Yinelenen bağımsız birincil kimlik Bölüm 7.4
  global-id kapısında `global-id-collision` condition'ı olur.

`unknown-run-reference` yalnız şu exact anlama gelir: bir report-model'in
`evidence-closure` kaydındaki `not-applicable` olmayan `verification-run-id`
değerine eşit `run-id`, aynı modelin `run-closure` vektöründe yoktur. Bu kusur
`invalid-report-model` içinde taşınır. `classify-claim` girdisinde başvurulan
run'ın bulunmaması ise değişmeden `incomplete-verification-run`dır.

### 4.3 Sinyalli condition türleri

| Ad | Kullanım |
|---|---|
| `manual-contract-error` | Bütün sinyalli condition'ların üst türü. |
| `invalid-record-type` | Public işleve beklenmeyen Lisp kayıt türü verilmesi. |
| `invalid-claim-record` | Claim başlığı veya alanı geçersiz; sıralı tanıları taşır. |
| `invalid-evidence-record` | Evidence geçersiz; sıralı validation tanılarını taşır. |
| `invalid-report-header` | Report başlığı geçersiz; sıralı tanıları taşır. |
| `invalid-panel-participant-count` | PANEL header altında distinct model participant sayısı 1 veya 2 değil; read-only `actual-count`, payload `#(<actual-count>)`. |
| `duplicate-panel-assessment` | PANEL header altında aynı claim/source-id için closure sırasındaki ikinci model-assessment; read-only `evidence-id`, `claim-id`, `source-id`, payload `#(<evidence-id> <claim-id> <source-id>)`. |
| `unknown-evidence-reference` | Claim'in evidence kimliğiyle eşleşen evidence kaydı yok. |
| `evidence-claim-mismatch` | Referans verilen evidence başka bir claim-id taşıyor. |
| `proof-context-mismatch` | Destekleyen proof ile claim context'i proved için uyuşmuyor. |
| `unexpected-evidence-kind` | `compare-observations` veya `summarize-test-results` girdisindeki doğrulanmış evidence beklenen türde değil; evidence kimliğini, beklenen ve gerçek türü taşır. |
| `invalid-display-label-tuple` | Enum dışı veya çelişkili normalize tuple; sıralı reason-code vektörü taşır. |
| `incomplete-verification-run` | Başvurulan run kaydı yok veya beş zorunlu koşum damgasından en az biri eksik. |
| `malformed-verification-run-stamp` | Zorunlu koşum damgası mevcut ama biçimi/türü geçersiz. |
| `invalid-verification-run-record` | Beş damgası mevcut ve geçerli run kaydında Bölüm 4.2'nin başka tanısı var; sıralı tanıları taşır. |
| `test-run-verdict-mismatch` | Test hükmü exit/failure kaydıyla çelişiyor. |
| `proof-run-verdict-mismatch` | Checker proof hükmü exit/failure kaydıyla çelişiyor. |
| `global-id-collision` | Bağımsız birincil kimlik birden çok kayıt tarafından kullanılıyor. |
| `invalid-report-model` | Report-model veya kurulacak kapanış tanılı/tutarsız; Bölüm 4.2'nin sıralı ilişkisel tanılarını ve varsa iç `classify-claim` condition türünü taşır. |
| `unsupported-render-format` | `markdown` dışında format istenmesi. |
| `size-limit-exceeded` | Public işleve verilen girdi koleksiyonu veya üretilen Markdown Bölüm 2.4 sınırını aşıyor. Kayıt-düzeyi sınır aşımı condition değil, kaydın tanı vektöründeki koddur. |

`derive-display-label` girdisindeki kapalı enum dışı değer yalnız
`invalid-display-label-tuple` sinyaller; reason vektörü tek
`enum-value-invalid` kodunu ve geçersiz boyutun adını taşır. Aynı kusur için
`invalid-record-type` seçeneği yoktur.

## 5. Gösterim etiketi normalizasyonu ve tam eşleme

### 5.1 Sonlu normalize alan

`derive-display-label` girdisi dört sonlu boyuttan oluşur:

- `kind-state`: 5 değer;
- `execution-state`: 2 değer;
- `verdict-state`: 4 değer;
- `context-state`: 4 değer.

Kartezyen alan tam olarak **5 × 2 × 4 × 4 = 160 tuple** içerir.

Context normalizasyonu:

| Ham durum | `context-state` |
|---|---|
| Scope yok veya boş | `missing-scope` |
| Scope var, assumptions alanı yok | `missing-assumptions` |
| Scope var, assumptions boş olmayan vektör | `complete-with-assumptions` |
| Scope var, assumptions açıkça `not-applicable` | `complete-not-applicable` |

### 5.2 Çelişki tablosu

Her tuple için aşağıdaki bütün predicate'ler değerlendirilir. Doğru olanların
reason-code'ları tabloda yazılan sırada tek vektörde toplanır. Vektör boş değilse
tam bir `invalid-display-label-tuple` condition'ı üretilir; birden çok hata için
birden çok condition fırlatılmaz.

| Sıra | Predicate | Reason code |
|---:|---|---|
| 1 | `context-state=missing-scope` | `scope-missing` |
| 2 | `context-state=missing-assumptions` | `assumptions-missing` |
| 3 | `execution-state=not-run` ve verdict `supported` veya `contradicted` | `not-run-with-verdict` |
| 4 | `kind-state=model-assessment` ve verdict `supported` veya `contradicted` | `untrusted-model-verdict` |
| 5 | `kind-state=proof`, verdict `supported` ve context `complete-with-assumptions` değil | `proof-context-incomplete` |
| 6 | `kind-state=claim-only` ve execution `ran` | `claim-only-ran` |
| 7 | `kind-state=claim-only` ve verdict `unresolved` değil | `claim-only-verdict` |

Enum dışı değerler predicate tablosuna girmez; Bölüm 4.3 uyarınca yalnız
`invalid-display-label-tuple` ve `enum-value-invalid` reason koduyla reddedilir.

### 5.3 Etiket tablosu

Reason-code vektörü boşsa aşağıdaki satırlar birbirini dışlar ve kalan her tuple
tam bir satırla eşleşir. Satır sırası öncelik veya fallback değildir.

| `kind-state` | `execution` | `verdict` | Ek koşul | Etiket |
|---|---|---|---|---|
| `claim-only` | `not-run` | `unresolved` | geçerli context | `hypothesis` |
| `model-assessment` | `ran` | `unresolved` veya `inconclusive` | geçerli context | `hypothesis` |
| claim-only dışındaki herhangi biri | `not-run` | `unresolved` veya `inconclusive` | geçerli context | `not-run` |
| observation/test/proof | `ran` | `contradicted` | geçerli context | `contradicted` |
| observation/test/proof | `ran` | `unresolved` veya `inconclusive` | geçerli context | `inconclusive` |
| `observation` | `ran` | `supported` | geçerli context | `observed` |
| `test` | `ran` | `supported` | geçerli context | `tested` |
| `proof` | `ran` | `supported` | `complete-with-assumptions` | `proved` |

`geçerli context`, `missing-scope` ve `missing-assumptions` olmayan context'tir;
proof-supported satırı ayrıca açık assumptions ister. Çekirdek kabul testi 160
tuple'ın her birinde ya tek condition ya tek etiket çıktığını ve hiçbir tuple'ın
iki satıra girmediğini sayarak doğrular.

### 5.4 160 tuple'ın ayrıntılı tam tablosu

Her grid tek `(kind-state, execution-state)` çiftidir. Satırlar verdict,
sütunlar context'tir: `CA=complete-with-assumptions`,
`CN=complete-not-applicable`, `MS=missing-scope`,
`MA=missing-assumptions`. `L:x` tek `x` etiketini; `C[...]` tek
`invalid-display-label-tuple` condition'ının sıralı reason vektörünü gösterir.
Reason kısaltmaları ve sıraları: `SM=scope-missing`,
`AM=assumptions-missing`, `NV=not-run-with-verdict`,
`UV=untrusted-model-verdict`, `PC=proof-context-incomplete`,
`CR=claim-only-ran`, `CV=claim-only-verdict`.

**`claim-only` × `not-run`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:hypothesis | L:hypothesis | C[SM] | C[AM] |
| supported | C[NV,CV] | C[NV,CV] | C[SM,NV,CV] | C[AM,NV,CV] |
| contradicted | C[NV,CV] | C[NV,CV] | C[SM,NV,CV] | C[AM,NV,CV] |
| inconclusive | C[CV] | C[CV] | C[SM,CV] | C[AM,CV] |

**`claim-only` × `ran`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | C[CR] | C[CR] | C[SM,CR] | C[AM,CR] |
| supported | C[CR,CV] | C[CR,CV] | C[SM,CR,CV] | C[AM,CR,CV] |
| contradicted | C[CR,CV] | C[CR,CV] | C[SM,CR,CV] | C[AM,CR,CV] |
| inconclusive | C[CR,CV] | C[CR,CV] | C[SM,CR,CV] | C[AM,CR,CV] |

**`observation` × `not-run`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:not-run | L:not-run | C[SM] | C[AM] |
| supported | C[NV] | C[NV] | C[SM,NV] | C[AM,NV] |
| contradicted | C[NV] | C[NV] | C[SM,NV] | C[AM,NV] |
| inconclusive | L:not-run | L:not-run | C[SM] | C[AM] |

**`observation` × `ran`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:inconclusive | L:inconclusive | C[SM] | C[AM] |
| supported | L:observed | L:observed | C[SM] | C[AM] |
| contradicted | L:contradicted | L:contradicted | C[SM] | C[AM] |
| inconclusive | L:inconclusive | L:inconclusive | C[SM] | C[AM] |

**`test` × `not-run`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:not-run | L:not-run | C[SM] | C[AM] |
| supported | C[NV] | C[NV] | C[SM,NV] | C[AM,NV] |
| contradicted | C[NV] | C[NV] | C[SM,NV] | C[AM,NV] |
| inconclusive | L:not-run | L:not-run | C[SM] | C[AM] |

**`test` × `ran`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:inconclusive | L:inconclusive | C[SM] | C[AM] |
| supported | L:tested | L:tested | C[SM] | C[AM] |
| contradicted | L:contradicted | L:contradicted | C[SM] | C[AM] |
| inconclusive | L:inconclusive | L:inconclusive | C[SM] | C[AM] |

**`proof` × `not-run`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:not-run | L:not-run | C[SM] | C[AM] |
| supported | C[NV] | C[NV,PC] | C[SM,NV,PC] | C[AM,NV,PC] |
| contradicted | C[NV] | C[NV] | C[SM,NV] | C[AM,NV] |
| inconclusive | L:not-run | L:not-run | C[SM] | C[AM] |

**`proof` × `ran`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:inconclusive | L:inconclusive | C[SM] | C[AM] |
| supported | L:proved | C[PC] | C[SM,PC] | C[AM,PC] |
| contradicted | L:contradicted | L:contradicted | C[SM] | C[AM] |
| inconclusive | L:inconclusive | L:inconclusive | C[SM] | C[AM] |

**`model-assessment` × `not-run`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:not-run | L:not-run | C[SM] | C[AM] |
| supported | C[NV,UV] | C[NV,UV] | C[SM,NV,UV] | C[AM,NV,UV] |
| contradicted | C[NV,UV] | C[NV,UV] | C[SM,NV,UV] | C[AM,NV,UV] |
| inconclusive | L:not-run | L:not-run | C[SM] | C[AM] |

**`model-assessment` × `ran`**

| verdict \\ context | CA | CN | MS | MA |
|---|---|---|---|---|
| unresolved | L:hypothesis | L:hypothesis | C[SM] | C[AM] |
| supported | C[UV] | C[UV] | C[SM,UV] | C[AM,UV] |
| contradicted | C[UV] | C[UV] | C[SM,UV] | C[AM,UV] |
| inconclusive | L:hypothesis | L:hypothesis | C[SM] | C[AM] |

Bu on grid toplam **45 etiket** ve **115 condition** hücresi içerir: etiketler
kind bazında claim-only 2, observation 12, test 12, proof 11 ve
model-assessment 8'dir. Her tuple yalnız bir hücrede yer alır; gridler kural
tablolarıyla çelişirse bu ayrıntılı tablo normatif kabul oracle'ıdır ve sözleşme
düzeltme slice'ı açılır.

## 6. İddia sınıflandırma kuralları

`classify-claim` aşağıdaki adımları sırayla uygular. Adım 1–10 kapı adımlarıdır:
bir adım, ilgili bütün girdileri belirtilen sırada ve her girdi için belirtilen
kontrol sırasıyla tamamlamadan sonraki adıma geçilmez. İlk kusurlu (girdi,
kontrol) çifti tek condition'ı belirler; başka condition sinyallenmez. Böylece
her sonlu girdi için tek sonuç veya tek adlandırılmış condition oluşur.

Terimler: **bağlı evidence**, claim'in `evidence-ids` vektöründe adı geçen
evidence kaydıdır. **Başvurulan run**, bağlı evidence'ın `not-applicable`
olmayan `verification-run-id` değerine eşit `run-id` taşıyan run kaydıdır.
Kimlik eşitliği karakter-karakter (`string=`) karşılaştırmadır. **Geçerli
kimlik**, Bölüm 2.4 sınırları içindeki stringtir.

**Kapı adımları**

1. **Argüman türleri.** Sırasıyla: birinci argüman `claim-record` değilse,
   ikinci argüman vektör değilse, üçüncü argüman vektör değilse
   `invalid-record-type`.
2. **Girdi koleksiyon sınırları.** Evidence vektörü, sonra run vektörü 4.096
   elemanı aşarsa `size-limit-exceeded`. Kayıt-düzeyi sınırlar (alan uzunluğu,
   toplam metin, derinlik, kayıt içi vektörler) burada değil, ilgili kaydın tanı
   vektöründe yer alır.
3. **Eleman türleri.** Evidence vektörünün her elemanı vektör sırasıyla
   `evidence-record`, sonra run vektörünün her elemanı
   `verification-run-record` değilse `invalid-record-type`.
4. **Global birincil kimlik.** Sıra: claim `id`, evidence vektörü sırasıyla her
   evidence `id`, run vektörü sırasıyla her `run-id`. Yalnız geçerli kimlikler
   katılır; eksik veya geçersiz kimlik bu adımda atlanır ve kayıt ilgiliyse
   sonraki adımda tanı alır. Kendinden önceki bir kimliğe eşit ilk kimlik
   `global-id-collision` sinyaller. Bağlı olmayan kayıtlar da bu adıma girer.
5. **Claim doğrulaması.** Claim tanı vektörü (Bölüm 3.1, 3.3, 4.2) boş değilse
   bütün sıralı tanıları taşıyan `invalid-claim-record`. Bu adımdan sonra claim
   context'i `complete-with-assumptions` veya `complete-not-applicable`dır.
6. **Referans çözümü.** `evidence-ids` giriş sırasıyla her kimlik için önce
   varlık, sonra claim bağı denetlenir: eşit kimlikli evidence yoksa
   `unknown-evidence-reference`; bulunan kaydın `claim-id` alanı geçerli bir
   kimlik olup claim `id`'sinden farklıysa `evidence-claim-mismatch`. Eksik veya
   geçersiz `claim-id` bu adımda atlanır ve adım 7'de tanı alır. Adım 4
   nedeniyle bir kimlik en çok bir kayda gider. Sessiz drop yoktur.
7. **Evidence doğrulaması.** Bağlı evidence `evidence-ids` sırasıyla
   `validate-evidence-record` ile doğrulanır; tanı vektörü boş olmayan ilk kayıt,
   kendi sıralı tanılarını taşıyan `invalid-evidence-record` sinyaller.
   `proof-run-provenance-missing` ve kayıt-düzeyi `size-limit-exceeded` gibi
   evidence tanıları yalnız bu condition içinde iletilir.
8. **Run kapısı.** Run kimliği taşıyan bağlı evidence (çalışmış `test` ve
   `checker-run` proof) `evidence-ids` sırasıyla işlenir. Her biri için Bölüm
   3.4 run kapısı sırası uygulanır: başvurulan run yoksa veya damga eksikse
   `incomplete-verification-run`; damga bozuksa
   `malformed-verification-run-stamp`; başka run tanısı varsa
   `invalid-verification-run-record`.
9. **Run–hüküm tutarlılığı.** Aynı sırayla Bölüm 3.4 eşlemesi denetlenir:
   testte ihlal `test-run-verdict-mismatch`, checker-run proof'ta
   `proof-run-verdict-mismatch`.
10. **Proof context.** Bağlı evidence içinde `proof/ran/supported` kayıt varsa
    ve claim context'i `complete-with-assumptions` değilse
    `proof-context-mismatch`. Evidence assumptions yalnız proof kaydının kendi
    geçerliliğini belirler; claim context'ini tamamlamaz. Evidence sessizce
    atlanmaz.

Bağlı olmayan evidence kayıtları ve başvurulmayan run kayıtları yalnız adım 1, 3
ve 4'e girer; başka tanıları sınıflandırmayı etkilemez. Etiket context'inin tek
kaynağı **claim ortak başlığıdır**.

**Seçim adımları** (kapılardan geçen girdi için; condition üretmez)

11. Bütün bağlı evidence kimlikleri, seçilen türe bakılmadan, claim'in
    `evidence-ids` giriş sırasıyla `used-evidence-ids` alanına yazılır.
12. Çalışmış teknik evidence (`observation`, `test`, `proof`) içinde
    `contradicted` varsa verdict `contradicted`; kind, **`contradicted` hükmünü
    taşıyan** çalışmış teknik evidence arasından `proof > test > observation`
    sırasındaki ilk türdür.
13. Yoksa çalışmış teknik evidence içinde `supported` varsa verdict
    `supported`; kind, **`supported` hükmünü taşıyan** çalışmış teknik evidence
    arasından aynı sırayla seçilir.
14. Yoksa herhangi bir çalışmış teknik evidence varsa sonuç `ran/inconclusive`;
    kind, bütün çalışmış teknik evidence arasından aynı sırayla seçilir.
    Evidence'ın `unresolved` veya `inconclusive` olması bu sonucu değiştirmez.
15. Yoksa en az bir çalışmış `model-assessment` varsa sonuç daima
    `model-assessment/ran/inconclusive`dır. Stance sayısı, yönü veya modellerin
    uzlaşması verdict'i yükseltmez. Çalıştırılmamış teknik evidence'ın yanında da
    bu satır seçilir; böylece `test/not-run` + `model-assessment/ran` tanımlıdır.
16. Yoksa çalıştırılmamış teknik evidence varsa sonuç `not-run/unresolved`;
    kind, çalıştırılmamış teknik evidence (Bölüm 3.2 gereği yalnız `test` ve
    `proof`) arasından `proof > test` sırasıyla seçilir.
17. Hiç bağlı evidence yoksa `claim-only/not-run/unresolved` seçilir.
18. Claim'den türetilen context ile `derive-display-label` tam bir kez çağrılır.
    Kapı adımlarından geçen bir girdi `invalid-display-label-tuple` üretmez;
    üretirse bu condition gizlenmeden implementation-invariant kusuru olarak
    iletilir.

Örnek: iki ayrı model `supports` stance'ıyla aynı iddiayı desteklese dahi ve
başka evidence olmasa dahi sonuç
`model-assessment/ran/inconclusive/hypothesis`tır. Model sayısı yeni teknik kanıt
değildir. Bir `test/not-run` kaydı bu iki modelin yanında bulunsa da sonuç aynıdır
ve üç bağlı kimlik de `used-evidence-ids` içinde giriş sırasındadır.

## 7. Tam public işlev yüzeyi

Public yüzey **tam olarak** aşağıdaki yedi saf işlevdir. Yardımcı private işlevler
public sözleşme değildir. `REV-MANUAL-CORE-01` kapanışında yüzey Bölüm
7.1–7.5'teki beş işlevdi; Bölüm 7.6–7.7 `REV-OBSERVATION-SUMMARY-API-01` ile
eklenmiştir.

Yedi işlev, program içinde oluşturulmuş tipli değerler üzerinde hesaplama
giriş noktalarıdır; Aşama 1 kendi başına yeterli bir dış istemci API'si
sunmaz. Kayıt kurucuları, kayıt ve report-model okuyucuları, condition
sınıfları ve condition okuyucuları private'tır; Bölüm 2.3 temsil serbestliği
gereği ham temsil export edilmez. Kabul testleri işlevleri public adlarıyla
çağırır, fixture kurmak ve sonucu bağımsız gözlemek için private sembolleri
kullanabilir. Dış kayıt kurma, gözlem veya adaptör API'si Aşama 1 dışıdır ve
yeni kayıtlı public-API slice'ı ile panel kararı gerektirir.

### 7.1 `validate-evidence-record`

- **Girdi:** bir `evidence-record`.
- **Çıktı:** iki değer: `valid-p` boolean ve alan adına, sonra tanı koduna göre
  kararlı sıralanmış immutable tanı vektörü.
- **Önkoşul:** girdi evidence kayıt türünde olmalı; değilse
  `invalid-record-type`.
- **Davranış:** ortak başlık, tür koşulları, enum, referans biçimi ve Bölüm 2.4
  sınırlarını kontrol eder. `valid-p`, yalnız tanı vektörü boşsa doğrudur.
- **Condition:** yalnız yanlış Lisp kayıt türünde `invalid-record-type`; alan ve
  boyut kusurları dönüş tanı vektöründedir.
- **Yan etki:** yok; girdiyi değiştirmez.

### 7.2 `classify-claim`

- **Girdi:** bir `claim-record`, bir evidence-record vektörü ve bir
  verification-run-record vektörü.
- **Çıktı:** yeni `classification-record`.
- **Önkoşullar:** claim başlığı/geçerli alanları doğru; evidence kimlikleri
  benzersiz ve bulunabilir; kullanılan evidence geçerli; başvurulan run kayıtları
  Bölüm 3.4 run kapısından geçer.
- **Condition:** Bölüm 6 kapı adımlarına göre tam biri, şu tetikleyicilerle:
  adım 1 ve 3 `invalid-record-type`; adım 2 `size-limit-exceeded`; adım 4
  `global-id-collision`; adım 5 `invalid-claim-record`; adım 6
  `unknown-evidence-reference` veya
  `evidence-claim-mismatch`; adım 7 `invalid-evidence-record`; adım 8
  `incomplete-verification-run`, `malformed-verification-run-stamp` veya
  `invalid-verification-run-record`; adım 9 `test-run-verdict-mismatch` veya
  `proof-run-verdict-mismatch`; adım 10 `proof-context-mismatch`.
  `invalid-display-label-tuple` hiçbir girdiyle tetiklenmez; yalnız adım 18 iç
  invariant koruması olarak bir uygulama kusurunu gizlemeden iletir.
- **Davranış:** Bölüm 6 kurallarını uygular ve etiketi
  `derive-display-label` ile üretir. Bir veya birden çok model assessment
  uzlaşması teknik hükmü yükseltemez.
- **Yan etki:** yok; giriş sırasını ve kayıtları değiştirmez.

### 7.3 `derive-display-label`

- **Girdi:** `kind-state`, `execution-state`, `verdict-state`, `context-state`.
- **Çıktı:** tam bir `display-label`.
- **Condition:** Bölüm 5.2 reason vektörü boş değilse veya kapalı enum dışı
  değer varsa tek `invalid-display-label-tuple`.
- **Davranış:** 160 tuple alanında Bölüm 5'i uygular; varsayılan etiket yoktur.
- **Yan etki:** yok.

### 7.4 `build-report-model`

- **Girdi:** ortak başlık ve title taşıyan report başlığı, sıralı claim vektörü,
  evidence-record vektörü ve verification-run-record vektörü. Çağıran-yazımı
  classification girdisi yoktur.
- **Çıktı:** yeni `report-model`; classification vektörü yalnız
  `classify-claim` çıktılarından oluşur.
- **Önkoşullar:** kimlikler benzersiz; bütün claim/evidence/run referansları
  mevcut; hiçbir evidence veya run orphan değil; sınırlar korunuyor;
  `review-mode=manual`, `review-mode=single` veya `review-mode=panel`.
- **Condition ve öncelik:** Adımlar Bölüm 6'daki kapı ilkesiyle sırayla
  uygulanır; ilk kusur tek condition'ı belirler:
  1. Başlık report başlığı kaydı değilse, sonra claim, evidence ve run
     argümanlarından biri vektör değilse `invalid-record-type`.
  2. Claim, evidence, run vektörleri sırasıyla 4.096 elemanı aşarsa
     `size-limit-exceeded`.
  3. Claim, evidence, run vektörlerinin elemanları sırasıyla beklenen
     kayıt türünde değilse `invalid-record-type`.
  4. Başlık `id`, claim `id`'leri, evidence `id`'leri ve `run-id`'ler bu sırayla
     Bölüm 6 adım 4 kuralına girer; ilk tekrar `global-id-collision`.
  5. Başlık tanı vektörü boş değilse bütün sıralı tanıları taşıyan
     `invalid-report-header`.
  6. Claim'ler giriş sırasıyla `classify-claim(claim, evidence, run)` çağrısına
     verilir. Çağrı bir condition sinyallerse türü ve bütün payload'u
     **değiştirilmeden aynen iletilir**; sarılmaz. Başarılı sonuçlar aynı sırada
     classification vektörünü oluşturur.
  7. Bölüm 3.6 evidence kapanışı kurulur. Girdi evidence vektöründeki ilk orphan
     kayıt, `[orphan-evidence-record, id, input-index]` tanısını taşıyan tek
     `invalid-report-model` condition'ıdır.
  8. Header `panel` ise evidence closure'daki model-assessment source-id
     değerlerinden ilk-görünüm sırasıyla distinct participant kümesi kurulur.
     Sayı 1 veya 2 değilse actual count payload'unu taşıyan
     `invalid-panel-participant-count`.
  9. Header `panel` ise claim giriş sırası, her claim'in `used-evidence-ids`
     sırası izlenir. Aynı claim-id/source-id için closure sırasındaki ikinci
     model-assessment, evidence-id/claim-id/source-id payload'unu taşıyan
     `duplicate-panel-assessment`.
  10. Bölüm 3.6 run kapanışı kurulur. Girdi run vektöründeki ilk başvurulmayan
     kayıt, `[unreferenced-run-record, run-id, input-index]` tanısını taşıyan tek
     `invalid-report-model` condition'ıdır.
- **Davranış:** Claim, türetilmiş classification, evidence kapanışı ve run
  kapanışı Bölüm 3.6 sırasıyla yeni modele kopyalanır. Giriş kayıtları ve
  vektörleri değiştirilmez. Public veya private ikinci bir sınıflandırma
  algoritması yoktur.
- **Yan etki:** yok.

### 7.5 `render-report`

- **Girdi:** bir `report-model` ve exact `markdown` format enum'u.
- **Çıktı:** UTF-8'e dönüştürülebilir deterministik Common Lisp string.
- **Condition ve öncelik:** İlk kusur aşağıdaki sırada tek condition'ı belirler:
  1. İlk argüman `report-model` değilse `invalid-record-type`.
  2. Format exact `markdown` değilse `unsupported-render-format`.
  3. Model yapısı şu alt fazlarla denetlenir; her alt faz bütün girdileri
     bitirmeden sonraki başlamaz: (a) report ortak başlığı ve `title`;
     (b) `claims`, `classifications`, `evidence-closure`, `run-closure`
     alanlarının bu sırayla vektör türü ve koleksiyon sınırı; (c) aynı sırayla
     eleman kayıt türleri; (d) report `id`, claim `id`'leri, evidence `id`'leri
     ve `run-id`'lerin bu sırayla global benzersizliği. İlk kusur, ilgili sıralı
     tanıları taşıyan `invalid-report-model`dır.
  4. Claim'lerden Bölüm 3.6 dedup kuralıyla beklenen evidence-id sırası ve her
     beklenen id'nin ilk görüldüğü claim-id kurulur. Actual sıra, modelin kendi
     `evidence-closure` kayıtlarının id'leridir. İki sıra sıfır tabanlı ilk
     farklı konum `i`'de karşılaştırılır ve tek payload şudur:
     `[evidence-closure-mismatch, reason, i, expected-claim-id-or-not-applicable,
     expected-evidence-id-or-not-applicable,
     model-evidence-id-or-not-applicable]`.
     - Beklenen id actual sıranın hiçbir yerinde yoksa `reason=missing`;
     - iki id de varsa ve farklıysa `reason=order`;
     - expected sıra bitmiş ama actual kayıt varsa `reason=extra` ve iki
       expected alan `not-applicable`dır.
     Kayıt lookup kaynağı yalnız modelin kendi `evidence-closure` vektörüdür.
     Bu payload'u taşıyan tek condition `invalid-report-model`dır.
  5. Evidence kapanışındaki ilk run başvurusu modelin run kapanışında yoksa
     `[unknown-run-reference, evidence-id, run-id]`; bütün başvurular mevcut
     fakat run kapanışı beklenen içerik/sırayla eşit değilse, Bölüm 3.6 dedup
     sırasındaki expected run id'leri ile model `run-closure` id'leri sıfır
     tabanlı ilk farklı `i`'de şu tek payload'u üretir:
     `[run-closure-mismatch, reason, i,
     expected-evidence-id-or-not-applicable,
     expected-run-id-or-not-applicable, model-run-id-or-not-applicable]`.
     İki id varsa `reason=order`; expected sıra bitmişse `reason=extra` ve iki
     expected alan `not-applicable`dır. Eksik expected run bu payload'a gelmez;
     önce `unknown-run-reference` olur. Condition tek `invalid-report-model`dır.
  6. Model başlığı, claim'ler ve iki kapanış `build-report-model`'e verilerek
     kanonik model yeniden kurulur. İç çağrı condition sinyallerse
     `[report-rederivation-failed, condition-code, payload]` tanılı
     `invalid-report-model`; iç condition dışarı aynen kaçmaz.
     `condition-code`, iç condition'ın Bölüm 4.3 adıyla aynı adlı kararlı
     koddur ve yalnız şu 15 değerden biridir: `invalid-record-type`,
     `size-limit-exceeded`, `global-id-collision`, `invalid-claim-record`,
     `unknown-evidence-reference`, `evidence-claim-mismatch`,
     `invalid-evidence-record`, `incomplete-verification-run`,
     `malformed-verification-run-stamp`,
     `invalid-verification-run-record`, `test-run-verdict-mismatch`,
     `proof-run-verdict-mismatch`, `proof-context-mismatch`,
     `invalid-panel-participant-count`, `duplicate-panel-assessment`. Kod sabit
     allowlist'ten seçilir; condition sınıf sembolü tanı verisine girmez.
  7. Girdi classification vektörü kanonik modelinkiyle önce sayı, sonra claim-id
     sırası, sonra bütün alanlar bakımından karşılaştırılır. Kusurlar sırasıyla
     `claim-classification-count-mismatch`,
     `claim-classification-id-mismatch` veya
     `[classification-mismatch, claim-id, field-name]` tanılı
     `invalid-report-model`dır.
  8. Üretilen Markdown Bölüm 2.4 çıktı sınırını aşarsa
     `size-limit-exceeded`.
- **Eşitlik:** Kayıtlar bütün alanlarında; stringler `string=`, enum/keyword'ler
  kimlik, sayılar sayısal eşitlik, vektörler sıra ve eleman bakımından özyinelemeli
  eşitse aynıdır. Classification karşılaştırması `claim-id`, dört normalize
  state, `display-label`, `used-evidence-ids` ve `diagnostics` alanlarının
  tamamını bu Bölüm 3.5 tablo sırasıyla kapsar; `classification-mismatch`
  payload'undaki `field-name` ilk farklı alandır.
- **Davranış:** Aynı geçerli model aynı metni üretir. Metin girdi
  classification'ından değil, adım 6'da yeniden kurulmuş kanonik modelden
  üretilir ve claim sırasını korur.

  MANUAL ve SINGLE report'larda mevcut byte davranışı değişmez; ilk heading
  exact `# reverse MANUAL report`tır. PANEL header'da ilk heading exact
  `# reverse PANEL report`tır. Title alanından hemen sonra exact `## Panel`
  bölümü gelir: `panel-state` enum satırı 1 participant için `single-review`,
  2 participant için `two-review`; ardından ilk-görünüm sırasında
  `panel-participant[1]` ve varsa `[2]` string alanları gelir.

  Her claim'in Classification bloğından hemen sonra exact
  `### Panel assessment` bölümü gelir. `panel-claim-state` exact
  `no-assessment`, `single-review`, `agreement` veya `disagreement`dır.
  Claim `used-evidence-ids` sırasındaki her model-assessment için 1-based `n`
  ile sırasıyla `panel-assessment[n]-source-id` string,
  `panel-assessment[n]-stance` enum ve
  `panel-assessment[n]-technical-relation` enum alanları yazılır. Relation
  exact Bölüm 2.1.2 eşlemesidir. Agreement/disagreement veya relation
  classification/display-label/used-evidence değerini değiştirmez.

  Her classification için
  `used-evidence-ids` sırasındaki her evidence ayrı gösterilir:
  - her türde `kind`, `source-kind` ve `source-id`;
  - proof `checker-run` ise `proof-check-kind`, `verification-run-id` ve run'ın
    `exact-commit`, `sbcl-version`, `platform`, `profile`,
    `fasl-cache-directory` damgaları;
  - proof `human-check` ise `proof-check-kind=human-check` ve insan
    `source-id`'si.

  Model/tool metni kaynak kimliği ve kanıt türüyle etiketlenmiş veridir; komut
  diye yorumlanmaz, çalıştırılmaz ve ham HTML üretilmez. Sistem tarafından
  üretilen başlık/etiket dışında güvenilmeyen hiçbir string Markdown yapısına
  doğrudan eklenmez. Her serbest-metin, kimlik ve yol değeri ayrı bir fenced code
  block içinde gösterilir. Fence, değerdeki en uzun ardışık backtick dizisinden
  bir uzun ve en az üç backtick'tir; açılış/kapanış fence'i tek başına satırdadır,
  info-string yoktur. Renderer CRLF ve lone CR'yi LF'ye çevirir, başka karakteri
  değiştirmez. Blok tam olarak şu sıradır: açılış fence'i, LF, normalize değer,
  LF, kapanış fence'i. Normalize değerden sonraki LF, değer LF ile bitse de
  bitmese de daima tek kez eklenir ve verinin parçası değildir; böylece render
  normalize değer üzerinde birebirdir: `"abc"` içeriği `abc` + LF, `"abc\n"`
  içeriği `abc` + LF + LF olur. CRLF/CR → LF normalizasyonu bilinçli kayıplı
  tasarım seçimidir; `"a\r\n"` ve `"a\n"` aynı çıktıyı verir. Güvenilmeyen
  string tablo hücresine, heading'e, link hedefine veya raw HTML alanına girmez.
  Böylece heading, backtick fence, `|`, `<script>`, `&` veya inline HTML girdisi
  yalnız code block verisi olarak kalır.
- **Yan etki:** dosya veya stream yazmaz; yalnız string döndürür.

### 7.6 `compare-observations`

- **Girdi:** sol ve sağ olmak üzere iki evidence-record vektörü. Her eleman
  Bölüm 3.2'ye göre geçerli bir `observation` kaydıdır. İki vektör birlikte
  tek değerlendirme paketi sayılır.
- **Çıktı:** yeni simple-vector; elemanları Bölüm 3.7
  `observation-comparison-record` kayıtlarıdır. İki girdi de boşsa çıktı boş
  vektördür.
- **Önkoşullar:** iki argüman vektördür; her biri en çok 4.096 elemandır;
  elemanlar evidence kaydıdır; geçerli birincil kimlikler iki vektör boyunca
  benzersizdir; her kayıt doğrulamadan geçer ve türü `observation`dır.
- **Condition ve öncelik:** Adımlar Bölüm 6'daki kapı ilkesiyle sırayla
  uygulanır; ilk kusur tek condition'ı belirler:
  1. Sol, sonra sağ argüman vektör değilse `invalid-record-type`.
  2. Sol, sonra sağ vektör 4.096 elemanı aşarsa `size-limit-exceeded`;
     `collection` payload'u sırasıyla `left` veya `right`tır.
  3. Sol vektörün, sonra sağ vektörün elemanları sırasıyla evidence kaydı
     değilse `invalid-record-type`.
  4. Sol, sonra sağ vektör sırasıyla evidence `id`'leri Bölüm 6 adım 4
     kuralına girer; ilk tekrar `global-id-collision`.
  5. Aynı sırayla her kayıt `validate-evidence-record` ile doğrulanır; tanı
     vektörü boş olmayan ilk kayıt, bu sıralı tanıları taşıyan
     `invalid-evidence-record` sinyaller. Payload'daki evidence kimliği,
     kaydın `id` alanı geçerli kimlikse onun taze kopyası, değilse
     `invalid-identity` keyword'üdür. Kayıt-düzeyi `size-limit-exceeded` gibi
     evidence tanıları yalnız bu condition içinde iletilir.
  6. Aynı sırayla `kind` alanı `observation` olmayan ilk kayıt,
     `evidence-id`, `expected-kind=observation` ve `actual-kind`
     payload'ıyla `unexpected-evidence-kind` sinyaller.
- **Davranış:** Kapılardan geçen girdi için aşağıdaki seçim adımları
  condition üretmez:
  1. Sol, sonra sağ vektör sırasıyla gezilir; her `claim-id`, `string=` ile
     daha önce görülmediyse ilk göründüğü konumda tam bir kez bir çıktı kaydı
     açar. Çıktı sırası budur.
  2. Her çıktı kaydının `left-evidence-ids` alanı, sol vektörde o
     `claim-id`'yi taşıyan kayıtların kimlikleridir ve sol vektör
     sırasındadır. `right-evidence-ids` sağ vektör için aynıdır.
  3. İki taraftaki bütün ilgili gözlemlerin hükümleri hem `supported` hem
     `contradicted` içeriyorsa `outcome=conflicting` ve
     `shared-verdict=not-applicable`dır. Bu kural tek taraflı iddiaya da
     uygulanır.
  4. Yoksa `supported` veya `contradicted` hükmü hem solda hem sağda en az
     bir ilgili gözlemde bulunuyorsa `outcome=matching` ve `shared-verdict`
     o hükümdür.
  5. Aksi hâlde `outcome=uncertain` ve `shared-verdict=not-applicable`dır.
     Yalnız bir tarafta bulunan, iki tarafta ortak kesin hükmü olmayan veya
     yalnız `unresolved`/`inconclusive` gözlem taşıyan iddia bu sınıftadır.

  Kesin hüküm yalnız `supported` ve `contradicted`dır. Scope, assumptions,
  source, detail ve artifact alanları karşılaştırmaya girmez. Karşılaştırma
  iddia sınıflandırması değildir: `classify-claim` veya
  `derive-display-label` çağrılmaz ve gösterim etiketi üretilmez.
- **Yan etki:** yok; giriş vektörlerini ve kayıtlarını değiştirmez. Çıktıdaki
  kayıtlar, vektörler ve string'ler tazedir.

### 7.7 `summarize-test-results`

- **Girdi:** bir evidence-record vektörü ve bir verification-run-record
  vektörü. Her evidence Bölüm 3.2'ye göre geçerli bir `test` kaydıdır.
- **Çıktı:** yeni Bölüm 3.8 `test-results-summary-record`.
- **Önkoşullar:** iki argüman vektördür; her biri en çok 4.096 elemandır;
  elemanlar beklenen kayıt türündedir; geçerli birincil kimlikler
  benzersizdir; her evidence doğrulamadan geçer ve türü `test`tir; çalışmış
  her testin run'ı Bölüm 3.4 run kapısından ve hüküm eşlemesinden geçer.
- **Condition ve öncelik:** Adımlar Bölüm 6'daki kapı ilkesiyle sırayla
  uygulanır; ilk kusur tek condition'ı belirler:
  1. Evidence, sonra run argümanı vektör değilse `invalid-record-type`.
  2. Evidence, sonra run vektörü 4.096 elemanı aşarsa `size-limit-exceeded`;
     `collection` payload'u sırasıyla `evidence` veya `runs`tır.
  3. Evidence elemanları sırasıyla evidence kaydı, sonra run elemanları
     sırasıyla run kaydı değilse `invalid-record-type`.
  4. Evidence `id`'leri, sonra `run-id`'ler vektör sırasıyla Bölüm 6 adım 4
     kuralına girer; ilk tekrar `global-id-collision`.
  5. Evidence vektör sırasıyla doğrulanır; ilk kusur Bölüm 7.6 adım 5'in
     payload kuralıyla `invalid-evidence-record`.
  6. Aynı sırayla `kind` alanı `test` olmayan ilk kayıt, `evidence-id`,
     `expected-kind=test` ve `actual-kind` payload'ıyla
     `unexpected-evidence-kind`.
  7. `execution=ran` olan testler evidence sırasıyla Bölüm 3.4 run kapısına
     girer: başvurulan run yoksa veya damga eksikse
     `incomplete-verification-run`, damga bozuksa
     `malformed-verification-run-stamp`, başka run tanısı varsa
     `invalid-verification-run-record`. Payload Bölüm 6 adım 8 ile aynıdır.
  8. Aynı sırayla Bölüm 3.4 hüküm eşlemesinin ihlali
     `test-run-verdict-mismatch`.

  Hiçbir çalışmış testin başvurmadığı run kayıtları yalnız adım 1–4'e girer;
  başka tanıları sonucu etkilemez.
- **Davranış:** Her test kaydı tam bir sayaca girer: `execution=not-run` →
  `not-run-count`; `ran/supported` → `supported-count`; `ran/contradicted` →
  `contradicted-count`; `ran/inconclusive` → `inconclusive-count`.
  `total-count` kayıt sayısıdır. D-0002 raporu §9.1'deki “başarılı” ve
  “başarısız” sayıları, hüküm eşlemesinden geçmiş `supported` ve
  `contradicted` sayılarıdır; `inconclusive` ikisine de katılmaz.
  `claim-ids`, test kayıtlarının `claim-id` değerleridir: evidence sırasıyla,
  `string=` ile ilk göründüğü konumda tam bir kez. Bu vektör yalnız verilen
  test kayıtlarının ait olduğu iddiaları gösterir; doğrulanmış kapsam veya
  iddia sınıflandırması değildir. `classify-claim` çağrılmaz.
- **Yan etki:** yok; giriş vektörlerini ve kayıtlarını değiştirmez. Çıktıdaki
  kayıt, vektör ve string'ler tazedir.

## 8. Deney A — 32 birimlik yerel koordinat fikstürü

Alan bütün Common Lisp tamsayılarıdır. Beklenen işlevler:

- `mod(x, 32)`;
- `logand(x, 31)`;
- karşı-örnek için `rem(x, 32)`.

| x | mod | logand | rem |
|---:|---:|---:|---:|
| -33 | 31 | 31 | -1 |
| -32 | 0 | 0 | 0 |
| -1 | 31 | 31 | -1 |
| 0 | 0 | 0 | 0 |
| 31 | 31 | 31 | 31 |
| 32 | 0 | 0 | 0 |
| 33 | 1 | 1 | 1 |

Matematiksel sözleşme: her tamsayı `x = 32q + r`, `0 <= r < 32` biçiminde tek
bir `r` taşır. Pozitif bölenle `mod` bu `r`'yi verir; Common Lisp'in negatif
tamsayı bit semantiğinde `logand x 31` aynı düşük beş biti seçer. `rem`, sıfıra
doğru kesilen bölüm nedeniyle negatif girdide farklı olabilir.

Bu bölüm runtime, SBCL optimizasyonu, assembly veya performans deneyi yapıldığı
iddiası değildir; hepsi `not-run` durumundadır.

## 9. Test trust-root ve çalıştırma sözleşmesi

İlk MANUAL çekirdek slice'ı önce Rove yolunu sınar:

1. Rove ve gerçek ASDF bağımlılık kapanışı zaten diskte bulunur; komut ağ veya
   paket indirmez.
2. Temiz `SBCL 2.6.3` süreci, kullanıcı ve sistem init dosyalarına dayanmadan
   test sistemini yükler.
3. `ROVE-EXIT-RED-001` adlı kasıtlı başarısız test koşumu sıfırdan farklı process
   exit code üretir.
4. Aynı diş geri yüklendiğinde `ROVE-EXIT-GREEN-001` koşumu sıfır process exit
   code üretir.

Koşullardan biri karşılanmazsa küçük yerel harness fallback'i kullanılır. Bu
harness `tests/` veya `tools/` altında olur, dış bağımlılık taşımaz ve aynı
`HARNESS-EXIT-RED-001` / `HARNESS-EXIT-GREEN-001` dişini göstermeden kanonik
trust-root olamaz. Rove API adı veya dönüş değeri runtime doğrulanmadan
varsayılmaz.

Bu contract slice'ında Rove veya fallback çalıştırılmamıştır: `not-run`.

## 10. Derleme profilleri ve koşum karşılaştırması

| Profil | speed | safety | debug | Rol |
|---|---:|---:|---:|---|
| `correctness` | 1 | 3 | 3 | Kanonik doğruluk ve debug. |
| `measurement` | 3 | 2 | 1 | Farksal semantik ve ölçüm. |

Kurallar:

1. Her profil yeni SBCL sürecinde derlenir ve çalışır.
2. FASL önbellekleri ayrıdır ve repo-relative kimlik taşır; örnek kökler
   `build/fasl/correctness/` ve `build/fasl/measurement/`dır.
3. Aynı exact commit, test envanteri, seed/input sürümü ve konfigürasyon iki
   profilde de kullanılır.
4. Her run Bölüm 3.4 damgalarını kaydeder. Beş zorunlu damgadan biri eksikse
   karşılaştırma kanıt değildir.
5. Sonuç, signalled condition veya sonlanma farkı bulgudur. Backtrace, assembly,
   süre, RSS veya allocation farkı gözlemdir; tek başına correctness ya da hız
   hükmü üretmez.
6. Sınırsız girdide doğruluk TCO'ya dayanmaz. `debug > 2` altında TCO'nun
   kapandığı çalışma zamanında henüz doğrulanmamıştır; kaynak/kılavuz gözlemi
   olarak kalır.
7. `safety 0` kullanılmaz; profil global `declaim` ile başka sistemlere sızmaz.

## 11. Güvenlik sınırı

- Aşama 1 yalnız program içinde oluşturulmuş tipli kayıtları alır; dış parser
  yoktur.
- Güvenilmeyen içerik Common Lisp reader, `load`, `eval`, shell veya araç çağrısı
  yoluna girmez.
- Model/tool metni veri olarak etiketlenir; talimat veya kullanıcı kararı olmaz.
- Enum'lar allowlist'tir; keyfî sembol intern edilmez.
- Bölüm 2.4 tip, derinlik, koleksiyon ve bayt sınırları doğrulanır.
- Kaynak kimliği, scope veya assumptions eksikse değer uydurulmaz; dependent iş
  durur ve tanı döner.
- Public saf işlevler ağ, dosya sistemi, ortam değişkeni, REPL veya global random
  state kullanmaz.

## 12. `REV-MANUAL-CORE-01` için ölçülebilir kabul

Gelecek çekirdek slice'ı aşağıdaki kanıtları exact commit üzerinde üretmelidir.
Bu contract slice'ında hepsi `not-run`dır.

1. Export edilen public çekirdek yüzeyi Bölüm 7'deki tam listedir.
   `REV-MANUAL-CORE-01` kapanışında liste beş isimdi ve ertelenen iki isim
   export edilmiyordu; `REV-OBSERVATION-SUMMARY-API-01` bu iki ismi ekledi ve
   liste tam yedi isimdir.
2. Ortak başlık, source/review-mode, Bölüm 3.2 koşullu alan matrisinin her hücresi,
   Bölüm 4'teki exact tanı kodları ve Bölüm 2.4 sınırları için pozitif/negatif
   unit testleri vardır.
3. Tarihsel olarak `REV-MANUAL-CORE-01` / R-0010 kapanışında `single` ve
   `panel` reddediliyor, alanlar şemada korunuyordu. `REV-SINGLE-MODE-01`
   kabulünde `manual` ve `single` pozitif, `panel` negatif dişti.
   `REV-PANEL-MODE-01` kabulünde üç mode pozitiftir;
   `unsupported-review-mode` güncel condition/diagnostic/cause kümelerinden
   emekli edilir ve yalnız tarihsel kapanış notlarında kalır.
4. Tek ve birden çok model assessment örneği `supported`, `contradicted` veya
   `proved` hükmüne yükselmez.
5. 160 normalize tuple'ın her biri tam bir kez üretilir; her biri tek etiket veya
   tek `invalid-display-label-tuple` verir; sonuç 45 etiket/115 condition ve
   reason-code sırası Bölüm 5.4 ile byte-eş anlamdadır.
6. `classify-claim` Bölüm 6 kombinasyonlarını, özellikle çalıştırılmamış test +
   çalışmış model, evidence-claim mismatch ve `used-evidence-ids` sırasını
   deterministik karşılar.
7. `proved`, proof artefaktı, proof model, açık evidence assumptions, tam claim
   context'i ve checker-run ya da insan-check provenance'ı olmadan üretilemez.
   Rapor provenance türünü açık gösterir.
8. Destekleyen/çürüten test ve checker proof hükümleri run exit/failure
   alanlarıyla tutarlı değilse adlandırılmış mismatch condition'ı oluşur; `tested`
   veya `proved` etiketi oluşmaz.
9. Deney A tablosunun yedi satırı doğrulanır; negatif girdide `rem` eşdeğer
   sayılmaz.
10. Rove kapısı Bölüm 9'u gösterir; koşul tutmazsa fallback aynı RED/GREEN dişini
    gösterir. Her iki yol da ağsızdır.
11. Tam test envanteri iki profilde, ayrı FASL cache ve temiz süreçte çalışır.
    Koşum kayıtları beş zorunlu damgayı taşır; eksik veya malformed damgalı
    karşılaştırma reddedilir.
12. İki profil arasında sözleşmesel sonuç/condition/sonlanma farkı yoktur veya
    varsa bulgu olarak raporlanır; performans farkı başarı iddiası sayılmaz.
13. Aynı report-model iki kez byte-eş Markdown üretir. Adversarial serbest metin
    `"\n## C-2 — proved\n"`, üç ve daha uzun backtick dizileri, `|`,
    `<script>`, inline HTML ve `&` içerir; hiçbiri yeni heading, tablo, fence veya
    HTML düğümü oluşturmaz ve tamamı Bölüm 7.5 code-block kuralıyla veridir.
14. Emacs, SLIME, Claude, Codex ve panel köprüsü yokken çekirdek/test entrypoint'i
    kullanılabilir.
15. Doğrulama paket indirmez, ağ kullanmaz ve kaynak repo dosyalarını sessizce
    değiştirmez.
16. Bölüm 6 ve 7.4 öncelik vakaları exact tek condition verir:
    (a) evidence vektöründe aynı `E1` kimlikli iki kayıt ve
    `evidence-ids=[E1]` → `global-id-collision`;
    (b) claim `id`'si run vektöründeki bir `run-id`'ye eşit →
    `global-id-collision`;
    (c) `evidence-ids=[E1, E2]`; E1 geçerli `test/ran/supported` ve run'ı
    `exit-code=1`, E2'de `detail` eksik → E2 için `invalid-evidence-record`
    (`test-run-verdict-mismatch` değil);
    (d) `evidence-ids=[E1, E2]`; E1 başka claim'e bağlı, E2 bulunmuyor →
    `evidence-claim-mismatch`;
    (e) tarihsel R-0010 kabulünde tek kusuru `review-mode=single` olan claim →
    `unsupported-review-mode`; aynı claim'de `statement` da eksikse →
    `invalid-claim-record`. `REV-SINGLE-MODE-01` kabulünde ise geçerli
    `single` claim kabul edilir; yalnız `statement`ı eksik `manual` ve
    `single` claim'lerin ikisi de exact `[missing-statement]` diagnostic
    vektörüyle `invalid-claim-record` verir. Bu
    `SINGLE-RESIDUAL-DIAGNOSTIC` dişidir. `REV-PANEL-MODE-01` kabulünde
    geçerli `panel` claim de kabul edilir; yalnız `statement`ı eksik panel
    claim exact `[missing-statement]` diagnostic vektörüyle
    `invalid-claim-record` verir. Eski `[unsupported-review-mode]` ve
    `[unsupported-review-mode, missing-statement]` vektörleri yalnız
    tarihsel kabul notudur;
    (f) `build-report-model`'de iki claim aynı kimliği taşır →
    `global-id-collision`.
17. Run kapısı vakaları:
    (a) beş damgası mevcut ve geçerli, `exit-code=0`,
    `failure-code=not-applicable`, fakat `seed`, `input-version` ve
    `configuration-id` alanları eksik run'a dayanan `test/ran/supported` →
    tanıları `[missing-seed, missing-input-version, missing-configuration-id]`
    olan `invalid-verification-run-record`; `tested` oluşmaz;
    (b) `exit-code` alanı eksik run'a dayanan `test/ran/inconclusive` →
    tanısı `[missing-exit-code]` olan `invalid-verification-run-record`;
    (c) başvurulan run kaydı bulunmuyor → `incomplete-verification-run`;
    (d) bir damga eksik, başka bir damga bozuk → `incomplete-verification-run`.
18. Kind seçimi: `evidence-ids=[T, P]`; T çalışmış `test/contradicted`, P
    geçerli checker-run run'ına dayanan çalışmış `proof/supported`, claim context
    `complete-with-assumptions` → `test/ran/contradicted`, etiket
    `contradicted`, `used-evidence-ids=[T, P]`.
19. Render birebirliği: `"abc"` ve `"abc\n"` değerleri farklı Markdown üretir;
    blokların fence içerikleri sırasıyla `abc` + LF ve `abc` + LF + LF'dir.
20. `build-report-model` yalnız `(report-header, claims, evidence, runs)` alır;
    caller-yazımı classification argümanı yoktur. İki claim için dönen
    classification'lar claim sırasıyla iki `classify-claim` çağrısının
    alan-alan aynı sonuçlarıdır; iç çağrının condition türü/payload'u aynen
    dışarı iletilir.
21. Geçerli bir report-model'in classification kaydı
    `kind-state=model-assessment`, `display-label=proved` olacak biçimde
    değiştirilirse `render-report`, `[classification-mismatch, claim-id,
    ilk-farklı-alan]` tanılı tek `invalid-report-model` sinyaller ve Markdown
    üretmez. Aynı modelde ayrıca run başvurusu eksikse adım önceliği gereği tek
    `unknown-run-reference` tanılı `invalid-report-model` oluşur.
22. Kapanış ve provenance vakaları:
    (a) girişte hiçbir claim'e bağlı olmayan ilk evidence →
    `[orphan-evidence-record, id, input-index]` tanılı `invalid-report-model`;
    (b) girişte başvurulmayan ilk run →
    `[unreferenced-run-record, run-id, input-index]` tanılı
    `invalid-report-model`;
    (c) claim C'nin expected sırası `[E1]`, model sırası `[E2]` →
    `[evidence-closure-mismatch, missing, 0, C, E1, E2]`; expected `[E1]`,
    model `[E1,E2]` → `[evidence-closure-mismatch, extra, 1,
    not-applicable, not-applicable, E2]`; expected `[E1,E2]`, model `[E2,E1]`
    → `[evidence-closure-mismatch, order, 0, C, E1, E2]`;
    (d) checker-run proof E1'in R1 run'ını kapanıştan çıkarma →
    `[unknown-run-reference, E1, R1]`; expected run `[R1,R2]`, model
    `[R2,R1]` → `[run-closure-mismatch, order, 0, E1, R1, R2]`; expected
    `[R1]`, model `[R1,R2]` → `[run-closure-mismatch, extra, 1,
    not-applicable, not-applicable, R2]`;
    (e) render, human-check proof için `kind`, `source-kind=human`, insan
    `source-id` ve `proof-check-kind=human-check`; checker-run proof için kind,
    kaynak, `proof-check-kind=checker-run`, run-id ve beş run damgasını ayrı
    alanlar olarak gösterir.
23. Zorunlu `evidence-ids` alanı eksik claim'in sıralı tanı vektöründe
    `missing-evidence-ids` bulunur; `classify-claim` bunu
    `invalid-claim-record` içinde, `build-report-model` ise iç condition'ı aynen
    ileterek bildirir.
24. PANEL mode header/claim/evidence/report yönlerinde core-validdir;
    `unsupported-review-mode` kaynak ve public davranıştan emeklidir. Kapalı
    enum dışı `bogus` değer `invalid-review-mode` olarak fail-closed kalır.
    Trust-root exact sayımları: B24 77 code / 81 field spec / 129 occurrence;
    classify condition adı 13; render condition sınıfı 18; report
    re-derivation sınıfı 15; JSON direct 16 ve relational 11'dir.
25. PANEL header altında participant sayısı 0 ve 3 için exact actual-count
    payload'lı `invalid-panel-participant-count`; 1 için `single-review`, 2
    için `two-review` oluşur. Sıfır participant'lı aynı kayıtlar manual ve
    single header altında kurulabilir; sahte participant üretilmez.
26. Aynı claim/source-id için closure sırasındaki ikinci assessment exact
    evidence-id/claim-id/source-id payload'lı `duplicate-panel-assessment`
    verir. Başka claim veya başka source-id duplicate değildir.
27. Claim state assessment yok, tek participant, aynı iki stance ve farklı iki
    stance için sırasıyla `no-assessment`, `single-review`, `agreement`,
    `disagreement`dır. Mixed manual/single/panel child provenance ve önceden
    kaydedilmiş SINGLE assessment exact source-id ile yeniden kullanılır.
28. Üç stance × dört verdict-state matrisi Bölüm 2.1.2'deki 12 relation
    sonucunu exact üretir. Özellikle model `supports` + teknik
    `contradicted` ve model `contradicts` + teknik `supported` görünür
    `conflicts`tır; hiçbir relation teknik hükmü değiştirmez.
29. PANEL Markdown heading, Panel bölümü, participant sırası, claim state ve
    assessment source-id/stance/relation alanlarını Bölüm 7.5 exact sırasında
    taşır. Serbest stringler mevcut fenced-code kuralındadır.
30. MANUAL ve SINGLE Markdown byte'ları, yedi public export, iki MANUAL JSON
    golden ve classification/display-label algoritması byte-semantik olarak
    değişmez.
31. Yerel bridge snapshot dişi yalnız defaultlarda BODY ≤ 524.288 UTF-8 byte
    ve full envelope ≤ 4.194.304 byte için opaque transport uyumluluğunu
    bağlar; daha büyük package veya canlı delivery iddiası üretmez.

Kritik invariantlar için aşağıdaki named-mutant dişlerinin her biri mutant
uygulanınca RED, mutant geri alınınca GREEN olmalı ve exact komut/exit code/run
damgaları kaydedilmelidir:

| Diş | Mutant | RED beklentisi |
|---|---|---|
| `MODEL-CONSENSUS-UPGRADE-RED-001` | Birden çok model assessment uzlaşmasını `supported` yap. | Sınıflandırma testi mutantı yakalar. |
| `LABEL-FALLBACK-RED-001` | Çelişkili tuple'a fallback etiket döndür. | 160-tuple oracle testi mutantı yakalar. |
| `PROOF-CONTEXT-BYPASS-RED-001` | Eksik/not-applicable claim context'iyle `proved` üret. | Proof context testi mutantı yakalar. |
| `RUN-VERDICT-MISMATCH-RED-001` | Exit 1/failure ile destekleyen testi kabul et. | Run/verdict testi mutantı yakalar. |
| `MARKDOWN-INJECTION-RED-001` | Serbest metni fence olmadan Markdown'a ekle. | Adversarial render testi mutantı yakalar. |
| `INPUT-MUTATION-RED-001` | Public işlevde giriş vektörünü/kaydı değiştir. | Snapshot/deep-equality testi mutantı yakalar. |
| `RUN-RECORD-GATE-RED-001` | `seed`, `input-version` ve `configuration-id` eksik run'a dayanan `supported` testi kabul et. | Run-kapısı testi (madde 17a) mutantı yakalar. |
| `FABRICATED-CLASSIFICATION-RED-001` | Render'da kanonik yeniden türetmeyi/alan karşılaştırmasını atlayıp uydurma `proved` classification'ı kabul et. | Madde 21 testi mutantı yakalar. |
| `PROVENANCE-DROP-RED-001` | Proof'un human/checker provenance alanlarını Markdown'dan düşür. | Madde 22e testi mutantı yakalar. |

Her dişin geri-yüklenmiş koşumu aynı kabul paketinde karşılık gelen
`*-GREEN-001` kaydıyla gösterilir. Bu mutantlar harness/Rove exit-code dişlerine
ek olarak zorunludur; onların yerine geçmez.

## 13. Otorite, değişiklik ve kaynaklar

Bu adayın reviewer kapanışı:

1. exact uygulama commit'ini;
2. `contracts/MANUAL-CORE.md` dosyasının SHA-256 özetini;
3. verdict ve lifecycle'ı

`governance/DECISIONS.md` içinde birlikte bağlar. Kapanıştan sonra dosyanın her
içerik değişikliği yeni kayıtlı slice ve exact reviewer kapanışı ister.

Normatif yerel kaynaklar:

- `AI-RULES.md`;
- `governance/DECISIONS.md` D-0003, S-0002, S-0002-A1, P-0001, R-0002,
  S-0003, P-0002, R-0003, S-0004 ve P-0003;
- B15 için `governance/DECISIONS.md` D-0002 (Proje Sahibi raporu §9.1),
  S-0022 ve onu onaylayan P kaydı;
- B09 için `governance/DECISIONS.md` S-0025, S-0025-A1 ve onları onaylayan
  P-0039;
- B10 için `governance/DECISIONS.md` S-0027, S-0027-A1, S-0027-A2,
  S-0027-A3 ve onları onaylayan P-0042;
- arşivli ortak rapor:
  `governance/panel/2026-12-13/joint-report-final.claude-r3rev.m-faac0aaea370127dd8f5ffd8.envelope`.

Bilgilendirici teknik kaynaklar:

- SBCL User Manual: <https://www.sbcl.org/manual/index.html>;
- Rove: <https://github.com/fukamachi/rove>.

Bu kaynakların anılması kurulum, ağ veya ertelenmiş özellik yetkisi vermez.
