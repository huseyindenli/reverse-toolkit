# Reverse JSON Data Adapter Sözleşmesi — Sürüm 1

- **Kimlik:** `REV-SBCL-DATA-ADAPTER-01-S2`
- **SINGLE düzeltmesi:** `REV-SINGLE-MODE-01-S1`; owner Codex, reviewer Claude
- **PANEL düzeltmesi:** `REV-PANEL-MODE-01-S1`; owner Codex, reviewer Claude
- **Tek literal eki:** `REV-JSON-BINUTILS-FAILURE-CODE-01` (S-0046), yalnız §4.4,
  §6.1 ve encode domain'indeki `failure-code` kümesi; owner Claude, reviewer Codex
- **Şema sürümleri:** `reverse-review-package/1`, `reverse-report-model/1`
- **Sistem / paket:** `reverse/json` / `REVERSE-JSON`
- **Normatif taban:** S-0013 + S-0013-A1 + S-0013-A2 + S-0013-A3,
  P-0016; S-0025 + S-0025-A1, P-0039; S-0027 + S-0027-A1 +
  S-0027-A2 + S-0027-A3, P-0042
- **Seçilen JSON kütüphanesi:** `shasht-20260101-git`
- **Düzeltme:** `REV-OBSERVATION-SUMMARY-API-01` (S-0022) yalnız §1.1 ve
  §12.1'deki `REVERSE` export ifadelerini `MANUAL-CORE.md` Bölüm 7'ye bağlar

Bu belge JSON adaptörünün public sözleşmesidir. Common Lisp temsili için
`MANUAL-CORE.md` bağlayıcıdır; bu belge dış byte şemasını, güvenlik kapılarını,
hata semantiğini ve kanonik çıktıyı ekler.

## 1. Amaç, kapsam ve kapsam dışı işler

### 1.1 Amaç

Adaptör iki sınır sağlar:

1. doğrulanmış review-package JSON byte'larından private `REVERSE` kayıtları
   kurmak;
2. geçerli review package veya report-model'i kanonik JSON byte'larıyla
   gözlemek.

Dış kayıt kurma yalnız doğrulanmış JSON import ile, dış gözlem yalnız kanonik
JSON export ile yapılır. Ham `defstruct` constructor, accessor, private
condition veya private sınıf export edilmez. Adaptör, `REVERSE` sisteminin
`MANUAL-CORE.md` Bölüm 7'deki exact public işlev listesini ve dependency
closure'ını değiştirmez.

### 1.2 Kapsam

- Review package iki yönlüdür: decode/read ve encode/write.
- Report-model yalnız dışa doğrudur: encode/write.
- Byte şeması, kaynak sınırları, Unicode, validation sırası, hata
  code/path/cause, canonical JSON ve file API bu belgededir.
- Adaptör `REVERSE` private constructor ve validator'larını kullanabilir; bir
  import kaydı doğrulanmadan caller'a dönemez.

### 1.3 Kapsam dışı

- JSON dışı Lisp client API: `REV-LISP-CLIENT-API-01` veya gerekçeli
  `not-applicable` kararı.
- JSON-file import/export dışındaki kalıcılık: `REV-EXTERNAL-PERSISTENCE-01`.
- SBCL trace/IR parsing: `REV-SBCL-TRACE-IR-ADAPTER-01`.
- Network fetch, package install, Emacs UI, canlı model API ve genel sandbox.
- S3 üretim kodu, testleri, ASDF/deps kaydı ve mutant trust-root'u; bunlar ayrı
  kayıt ister.

Adaptörün data-plane SINGLE görevi yalnız mevcut strict review-package JSON
byte'larını güvenilmeyen veri olarak taşımaktır. Prompt/protocol, canlı model
invocation, provider API/SDK, credential, ağ ve harcama ayrı
`REV-SINGLE-LIVE-INTEGRATION-01` (`needs-owner-input`) işidir.

Data-plane PANEL de strict review-package JSON içindeki attributed
model-assessment kayıtlarını güvenilmeyen veri olarak taşır; yeni key, format
veya canlı model çağrısı eklemez. Canlı participant/prompt/köprü teslimi
`REV-PANEL-LIVE-INTEGRATION-01` (`needs-owner-input`), SINGLE'dan ölçülebilir
fark iddiası `REV-PANEL-BENEFIT-01` (`deferred`) işidir.

Yerel bridge commit `9db66046…` snapshot'ında JSON metni yalnız opaque BODY
olarak taşınabilir; bridge JSON/Lisp olarak yorumlamaz. Snapshot defaultlarında
automatic BODY ≤ 524.288 UTF-8 byte ve bütün envelope ≤ 4.194.304 byte olmak
zorundadır. Header/baton byte'ları nedeniyle adapter'ın 4 MiB input tavanındaki
bir package'ın tek envelope'a sığacağı iddia edilmez. Chunking, defcustom veya
protokol değişikliği canlı entegrasyon işidir.

### 1.4 S1–S2 ara durumu ve `/1`

Bu B10 S1 sözleşmesi kapanırsa yalnız contract commit'i ile contract SHA'ları
bağlanır. B09 S2 ile `manual` ve `single` shipped runtime'da desteklenir.
Ayrı B10 S2 implementation kapanışına kadar shipped core `panel`i
`unsupported-review-mode`, JSON decode ise `"panel"`i D11 `invalid-value`
olarak reddeder; PANEL kullanılabilir diye sunulamaz. B10 S2 kapanışında bu
ara-durum tarihsel olur ve `unsupported-review-mode` emekli edilir. Kayıt
zamanında bilinen kayıtlı dış `/1` tüketicisi yoktur. İki format `/1` kalır;
S2 sonrasında `manual`/`single` byte semantiği ve mevcut iki MANUAL golden
değişmeden `panel` literal'i desteklenir.

## 2. Terimler ve ortak gösterim

- **Octet:** `(unsigned-byte 8)` değeri.
- **Octet offset:** input/output byte dizisinde sıfır tabanlı indeks.
- **JSON path:** object key string'leri ve sıfır tabanlı array indekslerinden
  oluşan fresh simple-vector. Root path `#()`dır.
- **Record-object path:** kayıt nesnesinin kendi path'i; core pseudo-field
  `:record` bu path'e yeni bir eleman eklemez.
- **Missing:** private `REVERSE` missing sentinel'i. JSON null ile aynı
  değildir; yalnız bu belgedeki `artifact-refs` istisnasında null'a eşlenir.
- **Not-applicable:** Lisp `:not-applicable`; izinli alanda tek JSON biçimi
  null'dır.
- **Canonical JSON:** Bölüm 10'daki tek byte gösterimi.
- **Core-valid:** ilgili `MANUAL-CORE` validator/build/render kapılarından
  geçen değer.
- **Adapter domain:** core-valid olup bu belgenin dış şemasında temsil
  edilebilen değerler.

Boyutlarda KiB/MiB ikili ölçüdür: 4 MiB = 4.194.304 octet. Bütün public
vektör/string çıktıları fresh ve simple'dır. Public işlevler caller girdisini
değiştirmez.

## 3. Public API

### 3.1 Exact export yüzeyi

`REVERSE-JSON` paketi exact şu on sembolü export eder; başka external sembol
yoktur:

1. `DECODE-REVIEW-PACKAGE`
2. `READ-REVIEW-PACKAGE-FILE`
3. `ENCODE-REVIEW-PACKAGE`
4. `WRITE-REVIEW-PACKAGE-FILE`
5. `ENCODE-REPORT-MODEL`
6. `WRITE-REPORT-MODEL-FILE`
7. `JSON-ADAPTER-ERROR`
8. `JSON-ADAPTER-ERROR-CODE`
9. `JSON-ADAPTER-ERROR-PATH`
10. `JSON-ADAPTER-ERROR-CAUSE`

### 3.2 İşlevler

#### `decode-review-package`

```lisp
(decode-review-package octets)
```

- `octets`, bir boyutlu `(unsigned-byte 8)` vektörüdür.
- Başarıda dört değer: `report-header`, fresh simple-vector claims, evidence,
  runs.
- Input'u değiştirmez.

#### `read-review-package-file`

```lisp
(read-review-package-file pathname-designator)
```

- Bölüm 13 file designator domain'ini binary okur.
- Başarıda `decode-review-package` ile aynı dört değeri döndürür.

#### `encode-review-package`

```lisp
(encode-review-package header claims evidence runs)
```

- Girdiler `MANUAL-CORE` review package kayıtlarıdır.
- Başarıda canonical UTF-8'i fresh simple `(unsigned-byte 8)` vektörü olarak
  döndürür.

#### `write-review-package-file`

```lisp
(write-review-package-file pathname-designator header claims evidence runs)
```

- Bölüm 3.3'teki saf designator/argüman kapısından sonra bütünüyle encode
  eder; encoding başarısızsa file open yapılmaz ve filesystem erişimi yalnız
  tam encode sonrasındadır.
- Yalnız var olmayan target'ı oluşturur.
- Başarıda `(values merged-physical-pathname octet-count)` döndürür.

#### `encode-report-model`

```lisp
(encode-report-model model)
```

- Girdi bir `report-model`dir.
- Başarıda canonical report-model JSON'unu fresh simple octet vektörü olarak
  döndürür.

#### `write-report-model-file`

```lisp
(write-report-model-file pathname-designator model)
```

- Bölüm 3.3'teki saf designator/argüman kapısından sonra bütünüyle encode
  eder; filesystem erişimi yalnız tam encode sonrasında Bölüm 13
  no-overwrite hattındadır.
- Başarıda `(values merged-physical-pathname octet-count)` döndürür.

### 3.3 Public argüman kapıları

Exact lambda-list'ten farklı argüman sayısı Common Lisp çağrı hatasıdır;
işlev gövdesine girmez ve `JSON-ADAPTER-ERROR`a çevrilmez. Doğru arity'de
her işlev, aşağıdaki shallow kapıları **public argüman indeksi sırasında**
uygular. İlk kusur `invalid-argument`, path
`#("argument" zero-based-index)` olur:

| İşlev | İndeks ve exact shallow koşul |
|---|---|
| `decode-review-package` | 0: `(typep value '(vector (unsigned-byte 8)))`; element-type'ı genel vector olup yalnız içeriği 0…255 olan değer kabul edilmez |
| `read-review-package-file` | 0: Bölüm 13.2 designator domain'i ve physical merged namestring üretimi |
| `encode-review-package` | 0: `reverse::report-header-p`; 1/2/3: sırasıyla `claims`/`evidence`/`runs` için `vectorp` |
| `write-review-package-file` | 0: Bölüm 13.2 designator; 1: `reverse::report-header-p`; 2/3/4: sırasıyla `claims`/`evidence`/`runs` için `vectorp` |
| `encode-report-model` | 0: `reverse::report-model-p` |
| `write-report-model-file` | 0: Bölüm 13.2 designator; 1: `reverse::report-model-p` |

Record/vector içeriğinin geçerliliği shallow argüman kapısına ait değildir;
E1/R1 core kapısına aittir. Örneğin vector içindeki yanlış record
`core-validation` olur. `(encode-review-package nil #() #() #())` ise
`invalid-argument`, `#("argument" 0)`, empty cause verir.

File işlevinde designator kapısı `pathname` dönüşümü, captured defaults ile
`merge-pathnames` ve physical namestring üretimini içerir; bu işlemlerin
herhangi bir kusuru argüman indeksinde `invalid-argument`dır. Bu saf kapı
filesystem'e erişmez. Writer, bütün shallow kapıları indeks sırasında
geçirdikten sonra E1–E3/R1–R3'ü tamamlar; ancak bundan sonra `open` yapar.
Dolayısıyla aynı çağrıda invalid designator ile invalid payload birlikteyse
designator; geçerli designator ile core-invalid payload birlikteyse payload
kazanır ve target açılmaz. Reader designator kapısından hemen sonra input
`open` hattına girer.

### 3.4 Public condition

`JSON-ADAPTER-ERROR`, `error` alt sınıfıdır. Üç reader her çağrıda caller'ın
değiştiremeyeceği internal durumdan fresh değer döndürür:

- `JSON-ADAPTER-ERROR-CODE`: Bölüm 9'daki keyword.
- `JSON-ADAPTER-ERROR-PATH`: fresh simple-vector.
- `JSON-ADAPTER-ERROR-CAUSE`: fresh simple-vector; non-core hatada exact
  `#()`.

## 4. Review-package şeması

Top-level object'in exact key kümesi ve canonical sırası:

`format`, `header`, `claims`, `evidence`, `runs`.

`format` non-null string ve exact `"reverse-review-package/1"`dır. `header`
object; diğer üç alan array'dir. Input object key sırası serbesttir. Her key
zorunludur; unknown, missing ve duplicate key reddedilir.

Alan tablolarındaki **Aşama** sütunu sıralı owner'ları gösterir:

- D10: object/array ve JSON primitive türü; tek istisna `metrics` değeridir:
  D10 parsed herhangi bir JSON değerini yalnız D11'e taşır;
- D11: null, literal enum, adapter sayı aralığı ve metrics;
- D12: `MANUAL-CORE` alan, byte ve cross-field doğrulaması.

### 4.1 Header — exact 7 alan

| JSON key | JSON type | Null? | Lisp mapping | Aşama |
|---|---|---|---|---|
| `id` | string | hayır | record id string | D10 → D12 |
| `source-kind` | enum string | hayır | `:human/:model/:tool/:system` | D10 → D11 → D12 |
| `source-id` | string | hayır | source identity string | D10 → D12 |
| `review-mode` | enum string | hayır | `:manual/:single/:panel` | D10 → D11 → D12 |
| `scope` | string | hayır | nonempty scope string | D10 → D12 |
| `assumptions` | null veya array<string> | evet | `:not-applicable` veya nonempty simple-vector | D10 → D11 → D12 |
| `title` | string | hayır | nonempty title string | D10 → D12 |

### 4.2 Claim — exact 8 alan

| JSON key | JSON type | Null? | Lisp mapping | Aşama |
|---|---|---|---|---|
| `id` | string | hayır | record id string | D10 → D12 |
| `source-kind` | enum string | hayır | source-kind keyword | D10 → D11 → D12 |
| `source-id` | string | hayır | source identity string | D10 → D12 |
| `review-mode` | enum string | hayır | `:manual/:single/:panel` | D10 → D11 → D12 |
| `scope` | string | hayır | nonempty scope string | D10 → D12 |
| `assumptions` | null veya array<string> | evet | `:not-applicable` veya nonempty simple-vector | D10 → D11 → D12 |
| `statement` | string | hayır | nonempty statement string | D10 → D12 |
| `evidence-ids` | array<string> | hayır | unique id simple-vector; empty izinli | D10 → D12 |

### 4.3 Evidence — exact 17 alan

| JSON key | JSON type | Null? | Lisp mapping | Aşama |
|---|---|---|---|---|
| `id` | string | hayır | record id string | D10 → D12 |
| `source-kind` | enum string | hayır | source-kind keyword | D10 → D11 → D12 |
| `source-id` | string | hayır | source identity string | D10 → D12 |
| `review-mode` | enum string | hayır | `:manual/:single/:panel` | D10 → D11 → D12 |
| `scope` | string | hayır | nonempty scope string | D10 → D12 |
| `assumptions` | null veya array<string> | evet | `:not-applicable` veya nonempty simple-vector | D10 → D11 → D12 |
| `claim-id` | string | hayır | referenced claim id | D10 → D12 |
| `kind` | enum string | hayır | evidence-kind keyword | D10 → D11 → D12 |
| `execution` | enum string | hayır | execution keyword | D10 → D11 → D12 |
| `verdict` | enum string | hayır | verdict keyword | D10 → D11 → D12 |
| `detail` | string | hayır | free-text string; empty izinli | D10 → D12 |
| `artifact-refs` | null veya array<string> | koşullu | private missing veya path/id simple-vector | D10 → D11 → D12 |
| `test-id` | null veya string | koşullu | `:not-applicable` veya id string | D10 → D11 → D12 |
| `verification-run-id` | null veya string | koşullu | `:not-applicable` veya run id | D10 → D11 → D12 |
| `proof-model` | null veya string | koşullu | `:not-applicable` veya proof-model string | D10 → D11 → D12 |
| `proof-check-kind` | null veya enum string | koşullu | `:not-applicable/:checker-run/:human-check` | D10 → D11 → D12 |
| `assessment-stance` | null veya enum string | koşullu | `:not-applicable/:supports/:contradicts/:uncertain` | D10 → D11 → D12 |

Koşullu nullability:

| Alan | observation | test | proof | model-assessment |
|---|---|---|---|---|
| `artifact-refs` | non-null, nonempty | null veya array; empty izinli | not-run: null/array; ran: non-null, nonempty | null veya array; empty izinli |
| `test-id` | null | non-null | null | null |
| `verification-run-id` | null | ran: non-null; not-run: null | checker-run+ran: non-null; diğer: null | null |
| `proof-model` | null | null | non-null | null |
| `proof-check-kind` | null | null | ran: non-null; not-run: null | null |
| `assessment-stance` | null | null | null | non-null |

Bu matrisin owner'ı **D11**'dir; D12'ye bırakılmaz. D11 her evidence kaydında
iki alt-geçişi bütünüyle bitirir, sonra bir sonraki evidence indeksine geçer:

1. Kanonik alan sırasında bütün broad değer kapıları çalışır: literal
   enum/range/metrics ve non-null `proof-check-kind` literal'i. Geçersiz
   `kind`, `execution` veya non-null `proof-check-kind` kendi alanında
   `invalid-value` ile durur; bu durumda bağımlı hücreler değerlendirilmez.
2. Discriminator'lar kurulunca matris exact bağımlılık sırasında çalışır:
   `artifact-refs`, `test-id`, `proof-model`, `proof-check-kind`,
   `assessment-stance`, `verification-run-id`. Yukarıdaki tablonun gösterim
   sırası kusur önceliği değildir.

Matrisin istediği non-null değerin null olması `wrong-type`; null olması
gereken hücrenin broad-type bakımından geçerli non-null değer taşıması
`invalid-value`dır. Nonempty gereken `artifact-refs` için empty array
`invalid-value`dır. Null/array serbest hücrede ikisi de geçerlidir; array
elemanlarının core path/id geçerliliği D12'ye aittir. Her D11 matrix kusurunun
path'i `#("evidence" i field)` ve cause'u `#()`dır. Örnek olarak test
`test-id:null` → `wrong-type`; observation `test-id:"T1"` →
`invalid-value` olur. Proof+ran'da null `proof-check-kind`, kendisine bağlı
`verification-run-id` incelenmeden önce `wrong-type` olur.

Dolayısıyla evidence 0'da test `test-id:null`, evidence 1'de invalid `kind`
birlikteyse per-record geçiş evidence 0 `wrong-type` path'inde durur; bütün
evidence üzerinde global “önce alt-geçiş 1” uygulanmaz.

Input'ta nullable NA alanının tek biçimi null'dır. String
`"not-applicable"` hiçbir enum tablosunda bulunmaz ve `invalid-value`dır.
`artifact-refs` null, yalnız bu alanda private missing'e dönüşür; empty array
fresh empty vector olarak kalır.

### 4.4 Run — exact 12 alan

| JSON key | JSON type | Null? | Lisp mapping | Aşama |
|---|---|---|---|---|
| `run-id` | string | hayır | unique run id | D10 → D12 |
| `exact-commit` | string | hayır | 40 lowercase-hex string | D10 → D12 |
| `sbcl-version` | string | hayır | nonempty string | D10 → D12 |
| `platform` | string | hayır | nonempty string | D10 → D12 |
| `profile` | enum string | hayır | `:correctness/:measurement` | D10 → D11 → D12 |
| `fasl-cache-directory` | string | hayır | safe repo-relative directory path | D10 → D12 |
| `seed` | null veya integer | evet | `:not-applicable` veya signed-64 integer | D10 → D11 → D12 |
| `input-version` | string | hayır | nonempty string | D10 → D12 |
| `configuration-id` | string | hayır | nonempty string | D10 → D12 |
| `metrics` | herhangi JSON value; yalnız null geçerli | yalnız null | null → `:not-applicable`; non-null → `unsupported-metrics` | D10 envelope → D11 |
| `exit-code` | integer | hayır | 0…2.147.483.647 | D10 → D11 → D12 |
| `failure-code` | null veya enum string | evet | `:not-applicable` veya sekiz literal keyword | D10 → D11 → D12 |

`metrics` tek D10 type istisnasıdır. Değer null ise D11
`:not-applicable`a çevirir; array, object, string, number, boolean dahil
**her** non-null parsed JSON değeri D10 type hatası olmadan D11'e gelir ve
`unsupported-metrics`, `#("runs" i "metrics")`, empty cause üretir. Nested
değerin D5 depth/member veya D7 duplicate kusuru varsa daha erken aşama yine
kazanır.

`claims`, `evidence` ve `runs` array sırası korunur. Kimlik, kapanış ve
run/verdict ilişkileri D12–D13 ile `MANUAL-CORE` sırasına göre doğrulanır.

## 5. Report-model şeması

Report-model yalnız encode edilir. Top-level exact iki alan:

1. `format`: exact `"reverse-report-model/1"`;
2. `report-model`: object.

### 5.1 Report-model — exact 11 alan

| JSON key | JSON type | Null? | Lisp mapping | Aşama |
|---|---|---|---|---|
| `id` | string | hayır | report id | R1 → R2 |
| `source-kind` | enum string | hayır | source-kind keyword | R1 → R2 |
| `source-id` | string | hayır | source identity | R1 → R2 |
| `review-mode` | enum string | hayır | `:manual/:single/:panel` | R1 → R2 |
| `scope` | string | hayır | nonempty scope | R1 → R2 |
| `assumptions` | null veya array<string> | evet | `:not-applicable` veya nonempty vector | R1 → R2 |
| `title` | string | hayır | nonempty title | R1 → R2 |
| `claims` | array<claim> | hayır | claim vector, sıra korunur | R1 → R2 |
| `classifications` | array<classification> | hayır | derived classification vector | R1 → R2 |
| `evidence-closure` | array<evidence> | hayır | canonical evidence closure | R1 → R2 |
| `run-closure` | array<run> | hayır | canonical run closure | R1 → R2 |

Claim/evidence/run nesneleri Bölüm 4 ile aynı key sırası ve mapping'i kullanır.

PANEL `panel-state`, per-claim state ve per-assessment `technical-relation`
türetilmiş görünüm değerleridir; report-model `/1` object'ine yeni key veya
alan eklemez. Raw attributed model-assessment kayıtları (`source-id`,
`assessment-stance`) ile classification `verdict-state` değeri bu görünümü
MANUAL §2.1.2/§3.6'ya göre exact yeniden üretmeye yeterlidir.

### 5.2 Classification — exact 8 alan

| JSON key | JSON type | Null? | Lisp mapping | Aşama |
|---|---|---|---|---|
| `claim-id` | string | hayır | claim id | R1 → R2 |
| `kind-state` | enum string | hayır | kind-state keyword | R1 → R2 |
| `execution-state` | enum string | hayır | execution-state keyword | R1 → R2 |
| `verdict-state` | enum string | hayır | verdict-state keyword | R1 → R2 |
| `context-state` | enum string | hayır | context-state keyword | R1 → R2 |
| `display-label` | enum string | hayır | display-label keyword | R1 → R2 |
| `used-evidence-ids` | array<string> | hayır | id vector | R1 → R2 |
| `diagnostics` | array<diagnostic> | hayır | diagnostic vector | R1 → R2 |

Diagnostic object key sırası `field`, `code`, `payload`dır. `field` ve `code`
trusted keyword'ün lowercase-hyphen string'idir. Payload recursive olarak
yalnız null (`:not-applicable`), string, signed-64 integer, trusted literal
keyword string'i veya bu değerlerin array'idir. Başka payload R2
`invalid-value`dır.

## 6. Değer eşleme ve kapalı değer kümeleri

### 6.1 Enum tabloları

| Alan | JSON string → Lisp keyword |
|---|---|
| `source-kind` | `human`, `model`, `tool`, `system` |
| `review-mode` | `manual`, `single`, `panel` |
| evidence `kind` | `observation`, `test`, `proof`, `model-assessment` |
| `execution` | `not-run`, `ran` |
| `verdict` | `unresolved`, `supported`, `contradicted`, `inconclusive` |
| `assessment-stance` | `supports`, `contradicts`, `uncertain` |
| `proof-check-kind` | `checker-run`, `human-check` |
| `profile` | `correctness`, `measurement` |
| `failure-code` | `bad-arguments`, `dirty-worktree`, `git-unavailable`, `load-failed`, `dependency-path-violation`, `policy-probe-failed`, `tests-failed`, `binutils-inconsistent` |
| `kind-state` | `claim-only`, `observation`, `test`, `proof`, `model-assessment` |
| `execution-state` | `not-run`, `ran` |
| `verdict-state` | `unresolved`, `supported`, `contradicted`, `inconclusive` |
| `context-state` | `complete-with-assumptions`, `complete-not-applicable`, `missing-scope`, `missing-assumptions` |
| `display-label` | `observed`, `hypothesis`, `tested`, `proved`, `contradicted`, `inconclusive`, `not-run` |

Input eşlemesi literal string→literal keyword tablosudur. `intern`,
`make-symbol`, `find-symbol`, CL reader, `load` veya `eval` kullanılmaz.

Header, claim ve evidence `manual`, `single` ve `panel`i bağımsız taşıyabilir; header
modundan child modu türetilmez veya ona eşitlenmez. `source-id` exact input
string'idir; uydurulmaz, varsayılanlanmaz, normalize edilmez veya başka
kayıttan kopyalanmaz. Yalnız `review-mode` alanı üç desteklenen mode arasında
değiştirilen her record-level girdide, modu yankılayan alanlar dışında diagnostic
kod/payload/sırası, condition türü/payload'u, JSON code/path/cause ve geçerli
girdinin classification/display-label sonucu aynıdır. Yalnız report header
`panel` olduğunda MANUAL-CORE §7.4 PANEL composition kapısı bilinçli
report-level farktır; child mode'u bu kapıyı açmaz.

### 6.2 Null, boolean, object ve array

- Null yalnız tablolarda nullable gösterilen alanda kabul edilir.
- NA değeri output'ta daima null'dır; string olarak yazılmaz.
- JSON true/false hiçbir v1 alanında geçerli değildir; `wrong-type`dır.
- JSON object shasht'tan alist olarak alınır; dışarı alist sızmaz.
- JSON array fresh simple-vector'a, string fresh simple-string'e kopyalanır.
- `{}` bir kayıt yerine geçmez; missing-field tanıları üretir.

### 6.3 Sayılar

Şema sayıları yalnız signed-64 integer'dır. JSON number token grameri exact:

```text
0 | -?[1-9][0-9]*
```

Plus, leading zero, fraction, exponent, `-0`, NaN ve Infinity geçersizdir.
Token en çok 20 octettir; signed-64 aralığı
−9.223.372.036.854.775.808…9.223.372.036.854.775.807'dir. `exit-code`
ayrıca 0…2.147.483.647 ile sınırlıdır.

### 6.4 Metrics v1

Metrics yalnız null'dır. Bunun üç gerekçesi:

1. current runner seed/metrics producer'ı ikisini de `not-applicable` basar;
2. hiçbir contract kapalı metric key kümesi tanımlamaz;
3. core metric değeri float/ratio dahil non-NaN real olabilir ve signed-64
   JSON kararından geniştir.

Literal allowlist sembol üretmeden mümkündür; R8 tek başına null-only nedeni
değildir. Gerçek producer ve kapalı key/value sözleşmesi ayrı panel kararıdır.

## 7. Limitler, UTF-8, Unicode ve yapısal JSON kapısı

### 7.1 Kaynak sınırları

| Sınır | Değer | İlk aşım |
|---|---:|---|
| input | 4.194.304 octet | `input-too-large`, byte 4.194.304 |
| output | 4.194.304 octet | `output-too-large`, output 4.194.304 |
| decoded string | 65.536 UTF-8 octet | `string-limit`, sınırı ilk aşıran scalar'ın source başlangıcı |
| number token | 20 octet | Bölüm 7.4 önceliği |
| container depth | 16 | 17'nci container path'i |
| array/object member | 4.096 | 4.097'nci index/key path'i |

Kimlik, path, record aggregate ve collection sınırları ayrıca
`MANUAL-CORE`dadır.

### 7.2 Strict UTF-8 ve BOM

Input önce octet olarak sınırlandırılır. Decode:

```lisp
(sb-ext:octets-to-string octets :external-format :utf-8)
```

Replacement verilmez. Condition ilk geçersiz octette `invalid-utf8` olur.
Başarılı decode tekrar UTF-8'e encode edilir; byte dizisi input ile birebir
eşit değilse input parser'a verilmez ve `invalid-utf8` olur; path ilk farklı
octettir, yalnız uzunluk farklıysa iki dizinin ortak uzunluğudur. Başlangıç
U+FEFF/BOM `bom-forbidden` byte 0'dır; BOM strip edilmez.

UTF-8 ile doğrudan encode edilmiş surrogate strict decoder'da reddedilir.
String escape içindeki lone, inverted veya yanlış high/low surrogate çifti
`invalid-unicode-escape`tır. `\u0000` `nul-forbidden`dır. Raw U+0000…U+001F
string karakteri JSON grammar kusuru olarak `invalid-json`dır.

### 7.3 Tam yapısal recognizer

D5, decoded source'u recursion kullanmadan explicit stack ile tanır:

```text
json-text = ws value ws EOF
value     = object | array | string | number | true | false | null
array     = "[" ws [ value *(ws "," ws value) ] ws "]"
object    = "{" ws [ string ws ":" ws value
                      *(ws "," ws string ws ":" ws value) ] ws "}"
ws        = *(SP | TAB | LF | CR)
```

Stack frame container türü, JSON path, array next-index ve object member
sayısını taşır. Object key yalnız string olabilir. Key escape'i çözülür; key
kimliği decoded Unicode scalar string üzerinde `string=`dir. `"\u0069d"` ve
`"id"` aynı key'dir.

Structural hata kuralları:

1. Beklenen terminal/value yerine ilk uyumsuz karakter:
   `invalid-json`, karakterin UTF-8 başlangıç offset'i. String içindeki
   malformed escape bunun istisnasıdır: path daima escape'i başlatan `\`
   octet'indedir; uyumsuz escape karakterinde değildir.
2. Value sonrası container'da yalnız comma/doğru closer; root'ta yalnız
   whitespace+EOF.
3. Beklenen token/closer gelmeden EOF: `invalid-json`, input octet length.
   Empty input offset 0, üç SP offset 3.
4. Unterminated ordinary string veya EOF'ta kesilmiş escape input octet
   length, yani EOF offset'ini kullanır. Tam okunmuş malformed escape kendi
   backslash offset'ini kullanır. Tam okunmuş high-surrogate escape'inden
   sonra ardıl source unit'i sınıflandırmaya yetecek byte yoksa bu bir “tam
   okunmuş surrogate kusuru” değildir: doğrudan EOF veya EOF'ta kesilmiş
   ardıl escape, EOF kuralını kullanır. Ardıl source unit tamamen okunmuş
   fakat exact low-surrogate escape değilse surrogate kusuru belirlenmiştir
   ve high-surrogate escape'inin backslash offset'i kullanılır.
5. Structural hata daha sonraki token/string kusurundan önce kazanır.

Normatif structural vakalar:

| Input | Code | Path |
|---|---|---|
| empty | `invalid-json` | `#("byte" 0)` |
| üç SP | `invalid-json` | `#("byte" 3)` |
| `[1 2]` | `invalid-json` | `#("byte" 3)` |
| `{"a" 1}` | `invalid-json` | `#("byte" 5)` |
| `{1:2}` | `invalid-json` | `#("byte" 1)` |
| `[1,]` | `invalid-json` | `#("byte" 3)` |
| `]` | `invalid-json` | `#("byte" 0)` |
| `{}[]` | `invalid-json` | `#("byte" 2)` |
| `["a"` | `invalid-json` | `#("byte" 4)` |
| `[1 2,"\u0000"]` | `invalid-json` | `#("byte" 3)` |

Escape alt-önceliğinin normatif örneği `["\x","\uDC00"]` input'udur:
ilk escape generic malformed olduğu için `invalid-json`, ilk
backslash byte 2 kazanır; sonraki surrogate kusuru değerlendirilmez.

High-surrogate ardıl önceliğinin exact vakaları:

| Input | Code | Path | Gerekçe |
|---|---|---|---|
| `["\uD800` + EOF | `invalid-json` | `#("byte" 8)` | ardıl source unit yok; pair EOF'ta eksik |
| `["\uD800\u12` + EOF | `invalid-json` | `#("byte" 12)` | ardıl escape EOF'ta kesik |
| `["\uD800\x"]` | `invalid-unicode-escape` | `#("byte" 2)` | ardıl malformed escape tamamen okunmuş; exact low surrogate değil |

Root container depth 1'dir. 17'nci opener parse edilmeden `depth-limit` ve
açılacak value path'i verilir. Array 4.097'nci value başlamadan path index
4096; object 4.097'nci geçerli decoded key'de colon/value öncesi o key path'i
ile `collection-limit` verir.

### 7.4 Token kuralları ve sayı önceliği

- Punctuation: `{ } [ ] : ,`.
- Whitespace: yalnız SP, TAB, LF, CR.
- String escape yalnız `\"`, `\\`, `\/`, `\b`, `\f`, `\n`, `\r`, `\t`
  veya dört ASCII hex haneli `\uXXXX`dır.
- Tam okunmuş malformed escape `invalid-json` ve path escape'in ilk backslash
  octet'idir; `\u0000` ve surrogate kuralları aynı backslash konumunda Bölüm
  7.2 önceliğindedir. `\x` ve `\u12G4` uyumsuz karakteri değil kendi
  backslash'ını raporlar. EOF'ta kesilmiş escape, örneğin kapanış quote'u ve
  devam byte'ları olmayan `["\u12`, input octet length'i raporlar.
- Tam okunmuş high surrogate'tan sonra EOF veya EOF'ta kesilmiş ardıl escape,
  Bölüm 7.3'teki EOF sonucunu verir. Ardıl source unit tamamen okunmuşsa ve
  exact `\uDC00`…`\uDFFF` low-surrogate escape değilse önceki high surrogate
  `invalid-unicode-escape` olur; path high escape'in backslash'ıdır. Böylece
  tamamlanmış ardıl `\x` kendi generic malformed-escape sonucuna ulaşmaz.
- Literal yalnız exact `true`, `false`, `null`; ardından EOF, whitespace,
  comma, `]` veya `}` gelir.
- String dışında token başlatmayan ASCII (`#`, `x`, raw control dahil)
  `invalid-json`dır.

Number adayı value konumunda `-` veya ASCII digit ile başlar; EOF ya da
whitespace/comma/`]`/`}` gelene kadar extent taranır. Condition 21'inci
octette hemen sinyallenmez. Extent tamamlanınca:

1. herhangi bir non-ASCII scalar varsa `non-ascii-token`, ilk non-ASCII UTF-8
   octet offset'i;
2. bütünüyle ASCII ve 20 octet üstündeyse `number-token-too-long`, token'ın
   21'inci octet offset'i;
3. aksi halde grammar/range kusuru `invalid-number`, token başlangıcı.

Array içinde 21 ASCII `1` + Arabic-Indic `١`, `non-ascii-token` byte 22;
yalnız 21 ASCII `1`, `number-token-too-long` byte 21'dir. `[1١]` ve `[-١]`
`non-ascii-token` byte 2'dir. Doğrudan non-ASCII value başlangıcı da
`non-ascii-token`dır.

Decoded string bütçesi scalar'ların yeniden UTF-8'e kodlandığındaki octet
uzunluklarının toplamıdır. Toplamı ilk kez 65.536'nın üstüne çıkaran scalar
`string-limit` kusurudur. Path bu scalar raw yazılmışsa ilk UTF-8 source
octet'i; short escape veya tek `\uXXXX` ile yazılmışsa escape backslash'ı;
surrogate pair ile yazılmışsa high-surrogate escape'inin backslash'ıdır.
Bir scalar bütçeye bütünüyle eklenir; scalar ortasındaki source octet path
olamaz.

### 7.5 String output domain'i

Normal record/header alanında UTF-8'e kodlanamayan surrogate veya core byte
sınırı aşımı önce core-validation'dır. Core-valid NUL taşıyan string E2/R2
`invalid-value`dır. R1'i geçen diagnostic payload adapter recursive domain,
signed-64 veya string politikasına sığmazsa R2 `invalid-value` verir.

## 8. Validation ve encode önceliği

### 8.1 Decode D1–D13

İlk kusur kazanır:

1. **D1 argument/file acquisition:** octet-vector veya Bölüm 13 file
   designator.
2. **D2 input cap.**
3. **D3 strict UTF-8 ve byte round-trip.**
4. **D4 BOM.**
5. **D5 Bölüm 7 tam structural/lexical recognizer; depth/member.**
6. **D6 shasht parse:** Bölüm 8.2 exact ayarı.
7. **D7 duplicate key:** bütün object'ler depth-first/input encounter order;
   ikinci decoded-equal key.
8. **D8 root type:** object değilse root `wrong-type`.
9. **D9 format:** key varlığı, string türü, exact değer.
10. **D10 schema:** top-level header, claims, evidence, runs. Her node'da önce
    container/record türü; sonra unknown key input order, missing key canonical
    order, field canonical order; array index artar.
11. **D11 adapter value:** node sırası header → claims artan indeks → evidence
    artan indeks → runs artan indeks'tir. Her node'un D11-owned alanları
    kanonik alan sırasında bitirilmeden sonraki node'a geçilmez. Evidence
    node'unda Bölüm 4.3'ün alt-geçiş 1'i ve sonra alt-geçiş 2'si aynı kayıt
    için tamamlanır; ancak sonra sonraki evidence indeksine geçilir. Enum,
    signed range ve metrics de bu traversal içindedir.
12. **D12 core record validation:** header; claims; evidence; runs, array index
    artar. İlk core diagnostic cause/path olur.
13. **D13 package-global build:** `MANUAL-CORE` §7.4 exact sıra.

`claims` object ise D10 `wrong-type`; iç key incelenmez. Duplicate bütün schema
hatalarından önce gelir.

D9'da format missing ise `missing-field`, non-string ise `wrong-type`, string
olup exact değer değilse `unknown-format`; path her durumda `#("format")`dır.

D11 örnek önceliği: invalid `header/source-kind` ile non-null
`runs/0/metrics` birlikteyse header `invalid-value` kazanır. Evidence 0
matrix kusuru ile evidence 1 discriminator kusuru birlikteyse evidence 0'ın
iki alt-geçişi evidence 1'e geçmeden tamamlanır.

### 8.2 Exact shasht çağrısı ve defense mapping

D6 çağrısı:

```lisp
(shasht:read-json* :stream input :eof-error t :single-value t
                   :object-format :alist :array-format :vector
                   :true-value :true :false-value :false :null-value :null
                   :float-format 'double-float :level 16 :length 4097)
```

D5'in kabul ettiği input'ta aşağıdakiler normalde erişilemez; mapping yine
totaldir:

| Condition | Code | Path |
|---|---|---|
| `SHASHT-READ-LEVEL-EXCEEDED` | `depth-limit` | root `#()` |
| `SHASHT-READ-LENGTH-EXCEEDED` | `collection-limit` | root `#()` |
| `SHASHT-INVALID-CHAR`, `END-OF-FILE` | `invalid-json` | `#("byte" 0)` |
| shasht dynamic extent'inde başka input-reachable `error` | `invalid-json` | `#("byte" 0)` |

Her defense hit'i S3 invariant-breach sayacında görünür. Raw condition
public'e sızmaz. `storage-condition`, process corruption/termination ve shasht
çağrısı dışındaki programming error input reddine çevrilmez.

S1'de TYPE-ERROR üreten high-surrogate+non-low girdi D5
`invalid-unicode-escape`; float overflow girdileri D5 `invalid-number` olmalı
ve shasht'a ulaşmamalıdır.

### 8.3 Encode-review E1–E4

E1'den önce Bölüm 3.3 public argüman kapısı çalışır. File writer bütün public
argümanları indeks sırasında shallow doğrular ve merged target'ı salt hesaplar;
payload geçerliyse E1–E3'ü bitirir, filesystem `open` yalnız E4'tedir.

1. **E1 core:** `build-report-model`, `MANUAL-CORE` §7.4 exact sıra. Core
   kusuru Bölüm 9 cause/path olur.
2. **E2 adapter domain:** header, claims, evidence, runs; array indeks ve field
   canonical sıra.
3. **E3 canonical byte ve output cap.**
4. **E4 file:** yalnız writer'da Bölüm 13.

### 8.4 Encode-report R1–R4

R1'den önce Bölüm 3.3 public argüman kapısı çalışır. File writer'ın designator,
encode-before-open ve argüman önceliği E hattıyla aynıdır.

1. **R1 core:** `render-report` §7.5 adım 1–7; Markdown üretilmez.
2. **R2 adapter domain:** report-model fields canonical sıra.
3. **R3 canonical byte ve output cap.**
4. **R4 file:** yalnız writer'da Bölüm 13.

### 8.5 Encode domain

`manual`, `single` ve `panel` core-valid ve encodable'dır. Input literal
mapping exact `"manual"↔:manual`, `"single"↔:single`, `"panel"↔:panel`dır;
encode generic enum yolunu kullanır. `unsupported-review-mode` güncel
condition/diagnostic/cause kümelerinde yoktur. Unknown literal D11
`invalid-value`, unknown keyword ise E1/R1 core validation'dır.

Review-mode ilgili bütün yollar mevcut **ilk kusur kazanır** sırasına tabidir.
Örneğin orphan PANEL evidence, composition veya evidence validation'a
ulaşmadan `orphan-evidence-record` verir. PANEL header ancak record-level
validation, claim classification ve evidence closure tamamlandıktan sonra
participant count/duplicate composition kapısına girer. Header manual/single
ise aynı child kayıtları composition kapısına girmez.

| Core-valid değer | Adapter sonucu |
|---|---|
| O-hücresi `artifact-refs` private missing | JSON null |
| signed-64 dışı seed | `invalid-value`, `seed` path |
| negatif veya signed-31 dışı exit-code | `invalid-value`, `exit-code` path |
| sekiz literal dışı failure keyword | `invalid-value`, `failure-code` path |
| non-null metrics | `unsupported-metrics`, `metrics` path |
| core-valid string içinde NUL | `invalid-value`, field path |
| R1'i geçen fakat recursive diagnostic domain dışı payload | `invalid-value`, payload path |

Review-mode, unencodable/surrogate normal field ve core field-byte aşımı E2/R2
değildir; E1/R1 actual core cause/path'inde biter. Invalid review-mode
diagnostic'i header/claim/evidence konumuna göre
`invalid-report-header`/`invalid-claim-record`/`invalid-evidence-record`
cause'una girer; R1 claim/evidence kusuru re-derivation cause'una girer.

Adapter domain dışı encode hiçbir octet döndürmez ve file aşamasına ulaşmaz.
`decode(encode(x)) = x` yalnız E1+E2 veya R1+R2 domain'indeki `x` için
geçerlidir.

## 9. Condition code, path ve cause

### 9.1 Kapalı 25-code kümesi

| Code | Producer | Tek path biçimi | En az bir normatif kusur örneği |
|---|---|---|---|
| `invalid-argument` | D1/public arg gate | `#("argument" arg-index)` | `decode-review-package` argümanı specialized olmayan `#(123 125)` |
| `file-not-found` | file input open | `#("file" merged-namestring)` | var olmayan input target |
| `file-exists` | output open EEXIST | `#("file" merged-namestring)` | önceden var olan output target |
| `file-io` | file/stream I/O | `#("file" merged-namestring)` | input open sırasında EACCES veya write-sequence I/O hatası |
| `input-too-large` | D2 | `#("byte" 4194304)` | 4.194.305 octet input |
| `output-too-large` | E3/R3 | `#("output" 4194304)` | canonical output'un 4.194.305'inci octeti |
| `invalid-utf8` | D3 | `#("byte" first-invalid)` | tek `FF` octet |
| `bom-forbidden` | D4 | `#("byte" 0)` | başlangıç `EF BB BF` |
| `non-ascii-token` | D5 | `#("byte" first-non-ascii)` | `[1١]` |
| `invalid-unicode-escape` | D5 | `#("byte" first-backslash)` | `["\uDC00"]` |
| `nul-forbidden` | D5 | `#("byte" escape-backslash)` | `["\u0000"]` |
| `string-limit` | D5 | `#("byte" overflow-scalar-start)` | decoded UTF-8 toplamını 65.537'ye çıkaran scalar |
| `number-token-too-long` | D5 | `#("byte" token-octet-21)` | array içinde 21 ASCII digit |
| `invalid-number` | D5 | `#("byte" token-start)` | `[-0]` |
| `invalid-json` | D5/D6 | offending octet; D6 fallback `#("byte" 0)` | `[1 2]` |
| `depth-limit` | D5/D6 | 17'nci container path; D6 fallback root | depth 17 nested array |
| `collection-limit` | D5/D6 | 4.097'nci member path; D6 fallback root | 4.097 elemanlı array |
| `duplicate-key` | D7 | ikinci decoded-equal key path | aynı object'te `"id"` ve `"\u0069d"` |
| `unknown-format` | D9 | `#("format")` | `"reverse-review-package/2"` |
| `unknown-field` | D10 | input'taki unknown key path | header içinde `"extra"` |
| `missing-field` | D10 | missing canonical field path | claim'de `"statement"` yok |
| `wrong-type` | D8/D10/D11 | kusurlu field/root path | `"claims"` object veya test `"test-id":null` |
| `invalid-value` | D11/E2/R2 | kusurlu field path | observation `"test-id":"T1"` |
| `unsupported-metrics` | D11/E2/R2 | metrics field path | non-null `"metrics":[]` |
| `core-validation` | D12/D13/E1/R1 | Bölüm 9.3–9.5 core path | boş claim `scope` veya global id collision |

Her non-core cause `#()`dır.

### 9.2 Core cause biçimleri

`core-validation` cause exact üç biçimden biridir:

1. Direct core condition veya record-validator mapping:
   `#(<condition-code>)`.
2. `invalid-report-model` relational/shape diagnostic:
   `#(<diagnostic-code>)`.
3. Report re-derivation:
   `#(:report-rederivation-failed <condition-code>)`.

`report-rederivation-failed` form 2'de kullanılmaz; tek-element cause hiçbir
public durumda üretilmez.

Direct condition-code kapalı kümesi (16):

`invalid-record-type`, `size-limit-exceeded`, `global-id-collision`,
`invalid-report-header`, `invalid-claim-record`,
`unknown-evidence-reference`, `evidence-claim-mismatch`,
`invalid-evidence-record`, `incomplete-verification-run`,
`malformed-verification-run-stamp`, `invalid-verification-run-record`,
`test-run-verdict-mismatch`, `proof-run-verdict-mismatch`,
`proof-context-mismatch`, `invalid-panel-participant-count`,
`duplicate-panel-assessment`.

Relational/shape one-element diagnostic kümesi (11):

`invalid-record-type`, `size-limit-exceeded`, `global-id-collision`,
`claim-classification-count-mismatch`,
`claim-classification-id-mismatch`, `evidence-closure-mismatch`,
`orphan-evidence-record`, `unknown-run-reference`, `run-closure-mismatch`,
`unreferenced-run-record`, `classification-mismatch`.

Header'dan gelen report diagnostic'i `invalid-report-header` direct cause'una
normalize edilir. Re-derivation ikinci elemanı `MANUAL-CORE` §7.5 exact 15
condition-code allowlist'indendir.

### 9.3 Package ve report path sözlükleri

| Mantıksal yer | Package path prefix | Report path prefix |
|---|---|---|
| header field | `#("header" field)` | `#("report-model" field)` |
| claim i | `#("claims" i …)` | `#("report-model" "claims" i …)` |
| evidence i | `#("evidence" i …)` | `#("report-model" "evidence-closure" i …)` |
| run i | `#("runs" i …)` | `#("report-model" "run-closure" i …)` |
| classification i | not-applicable | `#("report-model" "classifications" i …)` |

Report path'te `header`, `evidence`, `runs` diye var olmayan ara key yoktur.
Global-id order report'ta inline header → claims → evidence-closure →
run-closure'dur.

### 9.4 Core path kuralları

| Cause | Mantıksal path |
|---|---|
| invalid header | header + varsa ilk diagnostic field |
| invalid PANEL participant count | package `#("header" "review-mode")`; report `#("report-model" "review-mode")` |
| duplicate PANEL assessment | ikinci assessment'ın package/report source-id path'i |
| invalid claim | claims, ilk index, ilk diagnostic field |
| unknown evidence / evidence-claim mismatch | ilk claim index, `evidence-ids`, id index |
| invalid evidence | evidence, ilk ilgili index, ilk diagnostic field |
| incomplete run, diagnostics boş | ilgili evidence, `verification-run-id` |
| incomplete run, diagnostics dolu | eşleşen run, ilk diagnostic field |
| malformed/invalid run | eşleşen run, ilk diagnostic field |
| test/proof verdict mismatch | ilgili evidence, `verification-run-id` |
| proof-context mismatch | ilgili evidence record path |
| collection size | named collection path |
| global-id-collision | header→claims→evidence→runs sırasında ikinci id path |
| orphan evidence / unreferenced run | payload input index'i |
| evidence/run closure mismatch | payload ilk mismatch index'i |
| unknown-run-reference | payload evidence `verification-run-id` path'i |
| classification count | classifications collection path |
| classification id | ilk mismatch classification `claim-id` path'i |
| classification mismatch | claim-id ile bulunan classification field path'i |
| report re-derivation | nested condition path'i, report sözlüğüyle |
| invalid record type | ilk beklenen record/collection path'i |

`duplicate-panel-assessment` seçimi closure sırasındaki ikinci aynı
claim-id/source-id model-assessment'tır. Condition payload'u index taşımaz.
Package E1 path'indeki index, bu ikinci kaydın evidence-id'siyle orijinal input
`evidence` vektöründe `string=` eşleşen tek elemanın 0-based index'idir:
`#("evidence" <input-index> "source-id")`. Global-id kapısı lookup'ı tekil
kılar. Report R1 path'indeki index aynı evidence-id'nin report-model
`evidence-closure` vektöründeki 0-based index'idir:
`#("report-model" "evidence-closure" <closure-index> "source-id")`.
Lookup fail-closed'dur; ilk duplicate'a veya başka kayda fallback yoktur.

`invalid-panel-participant-count` E1 cause'u
`#(:invalid-panel-participant-count)`, R1 cause'u
`#(:report-rederivation-failed :invalid-panel-participant-count)`dır.
Duplicate cause'ları aynı biçimlerde `duplicate-panel-assessment` kullanır.

Core diagnostic field `:record` pseudo-field'dır. Field `:record` ise path
record-object prefix'inde biter; `"record"` eklenmez. Field gerçekse key
eklenir. Bu kural D12, diagnostics taşıyan E1 condition'ları ve R1 nested
condition'larında aynıdır. Input'taki gerçek unknown key `"record"` için
`unknown-field` path'i bu kuralla yasaklanmaz.

Record-object path'leri:

| Record | Package | Report |
|---|---|---|
| header | `#("header")` | `#("report-model")` |
| claim i | `#("claims" i)` | `#("report-model" "claims" i)` |
| evidence i | `#("evidence" i)` | `#("report-model" "evidence-closure" i)` |
| run i | `#("runs" i)` | `#("report-model" "run-closure" i)` |
| classification i | not-applicable | `#("report-model" "classifications" i)` |

Record aggregate `:record/:size-limit-exceeded` record path'inde biter;
collection-size condition'ı named collection path'ini korur.

### 9.5 Run cause seçimi

- Decode D12: `validate-run-record` diagnostics nonempty ise cause daima
  `#(:invalid-verification-run-record)`; path `runs/i/first-field`.
- E1 core run gate: herhangi missing-stamp code →
  `incomplete-verification-run`; yoksa herhangi malformed-stamp code →
  `malformed-verification-run-stamp`; yoksa nonempty →
  `invalid-verification-run-record`.
- R1 aynı whole-vector seçimini report sözlüğüyle kullanır.
- Empty incomplete path evidence `verification-run-id`; nonempty condition
  path eşleşen run'ın canonical ilk diagnostic field'ıdır.

Cause whole-vector membership'ten, path canonical ilk diagnostic'ten gelir.

## 10. Kanonik JSON byte sözleşmesi

1. Output strict UTF-8, BOM'suz, tek JSON value; trailing newline/whitespace
   yoktur.
2. Object key sırası Bölüm 4–5 tablolarıdır. Array/closure sırası
   `MANUAL-CORE`dur.
3. Key/value arasında `:`, üyeler arasında `,`; başka whitespace yoktur.
4. `"` ve `\` escape edilir. BS/TAB/LF/FF/CR kısa escape kullanır. Diğer
   U+0001…U+001F `\u00XX`, uppercase hex olur. `/` escape edilmez.
5. Diğer Unicode scalar'lar doğrudan UTF-8'dir.
6. Integer leading zero/plus olmadan decimal; zero yalnız `0`dır.
7. Trusted enum/keyword lowercase-hyphen string'dir. Input sembol lookup veya
   generation kullanmaz.
8. NA nullable alanda daima null; `artifact-refs` missing de kendi alanında
   null; empty vector `[]`dır.
9. Aynı semantic package/model her çağrıda byte-eş output verir.

## 11. Normatif golden byte belgeleri

Her golden, fence içindeki **tek JSON satırının byte'larıdır**. Markdown'ın
satır sonu ve fence byte'lara dahil değildir. Golden output sonunda LF yoktur.

### 11.1 Review-package golden

<!-- GOLDEN-REVIEW-BEGIN -->
```json
{"format":"reverse-review-package/1","header":{"id":"RPT","source-kind":"human","source-id":"owner","review-mode":"manual","scope":"demo","assumptions":null,"title":"Demo"},"claims":[{"id":"C1","source-kind":"human","source-id":"owner","review-mode":"manual","scope":"demo","assumptions":null,"statement":"Claim","evidence-ids":["E1"]}],"evidence":[{"id":"E1","source-kind":"tool","source-id":"runner","review-mode":"manual","scope":"demo","assumptions":null,"claim-id":"C1","kind":"test","execution":"ran","verdict":"supported","detail":"ok","artifact-refs":[],"test-id":"T1","verification-run-id":"RUN1","proof-model":null,"proof-check-kind":null,"assessment-stance":null}],"runs":[{"run-id":"RUN1","exact-commit":"0000000000000000000000000000000000000001","sbcl-version":"2.6.3","platform":"x86-64-linux","profile":"correctness","fasl-cache-directory":"build/fasl/","seed":null,"input-version":"v1","configuration-id":"cfg","metrics":null,"exit-code":0,"failure-code":null}]}
```
<!-- GOLDEN-REVIEW-END -->

- Octet count: **978**
- SHA-256: `274071785025143207e0e77b22b301db591fdcc287aab3ddca2026d0045afe2e`

### 11.2 Report-model golden

<!-- GOLDEN-REPORT-BEGIN -->
```json
{"format":"reverse-report-model/1","report-model":{"id":"RPT","source-kind":"human","source-id":"owner","review-mode":"manual","scope":"demo","assumptions":null,"title":"Demo","claims":[{"id":"C1","source-kind":"human","source-id":"owner","review-mode":"manual","scope":"demo","assumptions":null,"statement":"Claim","evidence-ids":["E1"]}],"classifications":[{"claim-id":"C1","kind-state":"test","execution-state":"ran","verdict-state":"supported","context-state":"complete-not-applicable","display-label":"tested","used-evidence-ids":["E1"],"diagnostics":[]}],"evidence-closure":[{"id":"E1","source-kind":"tool","source-id":"runner","review-mode":"manual","scope":"demo","assumptions":null,"claim-id":"C1","kind":"test","execution":"ran","verdict":"supported","detail":"ok","artifact-refs":[],"test-id":"T1","verification-run-id":"RUN1","proof-model":null,"proof-check-kind":null,"assessment-stance":null}],"run-closure":[{"run-id":"RUN1","exact-commit":"0000000000000000000000000000000000000001","sbcl-version":"2.6.3","platform":"x86-64-linux","profile":"correctness","fasl-cache-directory":"build/fasl/","seed":null,"input-version":"v1","configuration-id":"cfg","metrics":null,"exit-code":0,"failure-code":null}]}}
```
<!-- GOLDEN-REPORT-END -->

- Octet count: **1218**
- SHA-256: `dec752abb5d6b77ae629b42881a148a8fcd0177fc279afe9e3f9a010ebad1b12`

İki belge aynı report/claim/evidence/run kimliklerini ve bağlarını taşır.
Report classification, `test/ran/supported/complete-not-applicable/tested`
olarak core'dan türetilmiştir. `assumptions`, `seed`, `metrics`,
`failure-code` ve NA evidence alanları null; optional-present
`artifact-refs` empty array'dir.

### 11.3 Bağımsız yeniden hesaplama

Repo kökünde exact komutlar:

```sh
sed -n '/^<!-- GOLDEN-REVIEW-BEGIN -->$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\n' | wc -c
sed -n '/^<!-- GOLDEN-REVIEW-BEGIN -->$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\n' | sha256sum
sed -n '/^<!-- GOLDEN-REVIEW-BEGIN -->$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\n' | jq -e . >/dev/null
sed -n '/^<!-- GOLDEN-REPORT-BEGIN -->$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\n' | wc -c
sed -n '/^<!-- GOLDEN-REPORT-BEGIN -->$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\n' | sha256sum
sed -n '/^<!-- GOLDEN-REPORT-BEGIN -->$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\n' | jq -e . >/dev/null
```

Normatif count/hash literal byte hesabıdır; adaptör veya contract parser'ı
golden üreticisi değildir. `jq` yalnız bağımsız JSON syntax kontrolüdür.

## 12. Dependency ve yükleme sınırı

### 12.1 Sistemler

`reverse/json`, yalnız şu sistemlere dayanır:

- `reverse`;
- `shasht-20260101-git`;
- `closer-mop-20260101-git`;
- `trivial-do-20220331-git`.

`reverse` dependency closure'ı değişmez; adaptör `REVERSE` paketinin
`MANUAL-CORE.md` Bölüm 7'deki exact export listesini değiştirmez. Adaptör
bağımlılıkları yalnız `reverse/json` tarafındadır.

S1'de doğrulanan archive SHA-256 değerleri:

| Release | SHA-256 |
|---|---|
| shasht | `5d13061220e194ed760ede433d981c7f633ff849cd774e673f239eba9817ba44` |
| closer-mop | `bea987c69b906d9a94b5e19e6d3f1665a1646d511f080076637195ed4bc7089f` |
| trivial-do | `3027adc493afca402ac56f9cb46cda8889b1ddc9aee1073e68de8624481a8da0` |

Üç release MIT'tir. closer-mop lisans gövdesi yalnız typographic quote
farkıyla aynı MIT metnidir.

### 12.2 Görünürlük

S3 runner:

1. exact release dizinlerini versioned deps kaydına ekler;
2. `--deps-root` altında explicit source registry üretir;
3. inherited configuration'ı ignore eder;
4. mevcut runner'ın profile-bazlı `build/fasl/<profile>/` FASL ayrımını
   korur; gereken exact runner hunk'ı S3 registration'ında donar;
5. `classify-systems` ile dependency path'lerini doğrular.

`quicklisp/setup.lisp`, Quicklisp system lookup, implicit discovery ve network
kullanılmaz. `shasht/test` yüklenmez.

S1 clean-process gözlemi:

- loaded systems: `asdf`, `asdf-package-system`, `closer-mop`, `shasht`,
  `trivial-do`, `uiop`;
- eklenen packages: `CLOSER-COMMON-LISP`, `CLOSER-COMMON-LISP-USER`,
  `CLOSER-MOP`, `SHASHT`, `TRIVIAL-DO`;
- eklenen feature: `:CLOSER-MOP`.

S3 bu delta'yı exact fixture ile korur; beklenmeyen package, feature veya
system drift'i kabul edilmez.

## 13. Güvenlik ve file API

### 13.1 Veri güvenliği

- Input reader/eval/load yolu yoktur; data-derived function coercion,
  `funcall` veya `apply` yoktur.
- Input key/enum hiçbir symbol yaratmaz.
- D5 explicit stack, 4 MiB input altında unbounded call-stack'e dayanmaz.
- Parser raw shasht alist/vector/string'ini caller'a vermez.
- API filesystem veya network yetkisi genişletmez.

### 13.2 File designator

Yalnız string veya physical pathname kabul edilir. Stream,
`logical-pathname`, wild pathname ve name component'i olmayan directory-form
`invalid-argument`dır. Çağrı başında `*default-pathname-defaults*` bir kez
yakalanır:

```lisp
(merge-pathnames (pathname designator) captured-defaults)
```

Sonuç physical namestring üretmelidir. Return pathname ve error path aynı
merged target'tır. `truename` ve ön `probe-file` yoktur.

Reader exact open:

```lisp
(open target :direction :input
             :element-type '(unsigned-byte 8)
             :if-does-not-exist :error)
```

`SB-EXT:FILE-DOES-NOT-EXIST` → `file-not-found`; başka file/stream I/O →
`file-io`. Reader cap+1 octette durur.

Writer önce bütün bytes'ı bellekte üretir, sonra exact:

```lisp
(open target :direction :output
             :element-type '(unsigned-byte 8)
             :if-exists :error
             :if-does-not-exist :create)
```

Ön existence probu yoktur. Exact SBCL 2.6.3 source hattında bu
`O_CREAT|O_EXCL` kullanır; open'ın EEXIST sonucu `SB-EXT:FILE-EXISTS` →
`file-exists` olur. Writer dizin oluşturmaz; mevcut normal file, directory veya
final symlink target'ını değiştirmez.

### 13.3 Writer state machine

1. Open EEXIST: `file-exists`, pre-existing target değişmez.
2. Başka open error: `file-io`; adapter yeni target oluşturmuş sayılmaz.
3. Open success: `write-sequence`, `finish-output`, normal `close`, exact sıra.
4. Write/finish/normal-close error: primary condition tutulur. Stream hâlâ
   açıksa yalnız bir `(close stream :abort t)` denenir. `delete-file` ve
   `probe-file` çağrılmaz. Public code `file-io` kalır.

| Failure point | Public sonuç | Target postcondition |
|---|---|---|
| open EEXIST | `file-exists` | mevcut target değişmez |
| open başka error | `file-io` | yeni target yok; mevcut nesne değişmez |
| write/finish + abort success | `file-io` | çağrının target'ı yok |
| write/finish + abort error | `file-io` | partial target kalabilir |
| normal close error, stream açık, abort success | `file-io` | target yok |
| normal close + abort error | `file-io` | partial target kalabilir |
| normal close error, stream zaten kapalı | `file-io` | target kalabilir; bütünlük garantisi yok |
| process kill/corruption | adapter sonucu yok | target yok veya partial olabilir |

Canonical output trailing whitespace'siz tek object'tir; kısa prefix geçersiz
JSON'dur fakat bu atomic commit garantisi değildir. SBCL abort close pathname
ile unlink eder. Başka process open ile abort arasında rename/replace yaparsa
yabancı file unlink riski vardır. V1 writer aynı target için
**single-writer/no-adversarial-rename** önkoşuluna sahiptir; untrusted shared
directory için atomic persistence API'si değildir.

### 13.4 SBCL kaynak sınırı

File ve surrogate davranışı yerel SBCL 2.6.3 source tree statik okumasına
dayanır. Kurulu SBCL binary'sinin bu tree'den build edildiği doğrulanmamıştır.
S3 installed-binary clean-process dişi bu sınırı kapatmadan file writer kabulü
vermez.

## 14. S3 için ölçülebilir kabul

S3 ayrı kayıt ve reviewer onayı ister. En az şu acceptance vardır:

1. Export yüzeyi exact 10; core `REVERSE` exact 5 ve dependency closure boş.
2. Alan kapsama kapısı header 7, claim 8, evidence 17, run 12,
   classification 8, report-model 11 satırın her birini JSON type,
   nullability, Lisp mapping ve owning stage ile tam bir kez sayar.
3. Her 25 adapter code için çalıştırılmış fixture code+path-kind+cause'u exact
   assert eder; gate kendi expectation tablosunu saymaz.
4. Direct 16 cause, relational 11 cause ve 15 re-derivation condition-code
   ayrı çalıştırılmış fixture'larla korunur.
5. Bölüm 7.3'teki on structural vaka; empty/whitespace/EOF; wrong closer;
   trailing second value ve `["\x","\uDC00"]` escape önceliği
   exact code+offset verir. Tam okunmuş `\u12G4` kendi backslash offset'ini;
   EOF'ta kesilen `["\u12` input octet length'ini verir. Bölüm 7.3'teki üç
   high-surrogate ardıl vakası exact `invalid-json`@8,
   `invalid-json`@12 ve `invalid-unicode-escape`@2 sonuçlarını verir.
6. Depth 16/17, member 4096/4097, input/output 4 MiB−1/equal/+1, string
   65.536/+1 ve number 20/+1 sınırları iki yönde korunur. String +1 path'i
   raw multi-octet scalar, tek escape ve surrogate-pair source biçimlerinde
   Bölüm 7.4'teki scalar-start kuralını ayrı ayrı doğrular.
7. `[1١]`, `[-١]`, doğrudan Arabic-Indic value, 21 ASCII digit + `١` ve
   yalnız 21 ASCII digit exact code/offset verir; hiçbiri shasht'a ulaşmaz.
8. Invalid UTF-8, BOM, raw/escaped NUL, low/high/inverted surrogate doğru
   aşamada durur. S1 TYPE-ERROR vakası D5 `invalid-unicode-escape`, S1
   FLOATING-POINT-OVERFLOW vakaları D5 `invalid-number` olur; shasht'a
   ulaşmadıkları ayrıca sayılır. High surrogate + direct EOF, EOF-cut ardıl
   escape ve fully-read malformed ardıl escape, Bölüm 7.3 exact üçlüsüyle
   ayrı fixture'lardır.
9. Duplicate escaped key, unknown/missing field, wrong type, nullability ve
   string `"not-applicable"` reddi; `{}`/false/null ayrımı korunur.
10. Her evidence kind ve execution için conditional nullability matrisi
    çalıştırılır; Bölüm 4.3 D11 alt-sırası, required-null/non-null/empty
    code+path'leri ve controller kusuru önceliği exact assert edilir. D11'in
    header→claims→evidence→runs node sırası, artan indeksleri ve evidence
    başına alt-geçiş 1→2 kuralı; contract'taki iki combined counterexample ile
    korunur. Missing `artifact-refs` ile empty vector ayrılır.
11. Signed-64 edges kabul; `-0`, fraction, exponent, plus, leading zero,
    overflow ve bignum reddedilir. Metrics için null kabul edilir; array,
    object, string, number ve boolean temsilcilerinin her biri D10'u geçip
    D11 `unsupported-metrics` verir.
12. Decode/encode valid package round-trip; report encode; canonical
    key/order/escape ve iki golden exact count/hash verir.
13. Encode-domain tablosunun her satırı fail-closed; out-of-domain hiçbir byte
    ve file üretmez. Caller input mutation yoktur. Ayrıca review-mode'un
    actual core cause'u; core-rejected string ile core-valid NUL ayrımı; ve
    E1/R1'in E2/R2'den önce kazanması exact code/path/cause fixture'larıdır.
14. D12 ve E1/R1 run cause farkı, combined diagnostics ve canonical ilk-field
    path'i exact fixture'dır.
15. Package/report path sözlükleri aynı mantıksal kusurda gerçek key'leri
    kullanır; report'ta sahte `header/evidence/runs` key'i yoktur.
16. Core `:record` cross-field ve record-size fixture'ları hem package hem
    report yönünde record-object path'inde biter; collection-size collection
    path'inde kalır. Core fixture path gate'i pseudo-field kaynaklı `"record"`
    elemanını yasaklar.
17. `report-rederivation-failed` yalnız iki-element cause'dur; tek-element
    form hiçbir fixture'da geçmez.
18. D6 defense condition'ları exact fallback path ve invariant-breach sayacı
    üretir; raw condition sızmaz.
19. File reader için başarılı binary read'in direct decode ile eşliği,
    missing target, open/read `file-io` ve stream'de cap+1 octette
    `input-too-large` exact fixture'dır. Writer için open EEXIST,
    other-open-error, write+abort-success, abort-unlink-error,
    normal-close-success/error ve partial-file outcomes clean-process fault
    teeth'leridir; no-overwrite ayrıca korunur.
20. `shasht/test` yok; source registry/dependency path exact; package/feature/
    loaded-system delta Bölüm 12 ile aynı; input key symbol yaratmaz.
21. Golden producer literal byte hesabıdır; implementation veya contract
    parser'ı değildir. Reviewer iki golden'ı bağımsız hesaplar ve `jq` ile
    parse eder.
22. Altı public işlevin her shallow argüman kapısı ve exact argüman indeksi
    çalıştırılır. Writer'da invalid designator + invalid payload birlikteyken
    designator; geçerli designator + core-invalid payload birlikteyken core
    kusuru kazanır ve her iki durumda da filesystem `open` edilmediği dişle
    gösterilir. General vector içindeki byte değerleri specialized octet-vector
    yerine kabul edilmez.

Trust-root, fixture reachability gate ve adlandırılmış mutantlar S3
registration'ında implementation öncesi dondurulur.

### 14.1 `REV-SINGLE-MODE-01` kabul deltası

Bu bölümün tarihsel S3 kabulü değişmez. Ayrı B09 S2 kaydı en az şu dişleri
exact test adları ve mutant locus/failing-name kümeleriyle dondurur:

1. Header, claim, evidence ve report-model yönlerinde `single` package
   decode/encode ve report encode pozitiftir. B09 kapanışında `panel`
   input/encode negatifti; B10 bu tarihsel dişi aşağıdaki §14.2 ile değiştirir.
2. Aynı package/model içinde karışık `manual`/`single` kayıtlar round-trip'te
   korunur; header-child eşitliği, miras veya coercion eklenmez.
3. `source-id` byte-exact korunur, uydurulmaz/normalize edilmez; output kayıt,
   vektör ve string'leri tazedir, input değişmez.
4. Geçerli ve geçersiz bütün girdilerde `manual` ↔ `single` değişimi,
   review-mode'u yankılayan alanlar dışında diagnostic, condition,
   code/path/cause, classification ve display-label sonucunu değiştirmez.
   `SINGLE-RESIDUAL-DIAGNOSTIC` dişi, statement'ı eksik `single` claim'in
   exact `[missing-statement]` vektörüyle `invalid-claim-record` verdiğini ve
   residual `unsupported-review-mode` taşımadığını gösterir.
5. B09 kapanışındaki Bölüm 8.5 `:panel` negatif tablosu ilk-kusur sırasına
   bağlı exact code/path/cause fixture'larıyla korunuyordu; B10'da bu ad
   `PANEL-COMPOSITION-LOCATION-FIRST-DEFECT` olur ve composition kusurlarını
   bağlar.
6. Negatif yollar octet veya file üretmez. Mevcut iki MANUAL golden byte
   belgesi ve hash/count'ları değişmez.

### 14.2 `REV-PANEL-MODE-01` kabul deltası

Bu bölüm B09'un tarihsel kabulünü silmez. Ayrı B10 S2 kaydı exact test adları,
M1–M11 loci/failing-name kümeleri ve 57-pair acceptance map ile en az şu sekiz
item'ı dondurur:

1. `:c1 PANEL-REVIEW-MODES-AND-RETIRED-CAUSE-ARE-EXACT`: header, claim,
   evidence ve report-model yönlerinde üç mode pozitiftir;
   `unsupported-review-mode` emeklidir, unknown enum fail-closed'dur.
2. `:c2 PANEL-PARTICIPANT-COUNTS-AND-NO-MODEL-RESILIENCE`: PANEL header
   altında 0/1/2/3 participant sonuçları ve aynı sıfır-participant kayıtların
   manual/single header altında kurulması exacttır; sahte participant yoktur.
3. `:c3 PANEL-DUPLICATE-ASSESSMENT-PATHS-ARE-EXACT`: aynı claim/source-id
   ikinci assessment E1 input index'i ve R1 closure index'iyle exact
   cause/path verir.
4. `:c4 PANEL-CLAIM-STATES-ARE-EXACT`: no-assessment, single-review,
   agreement ve disagreement closure/stance girdilerinden exact türetilir.
5. `:c5 PANEL-TECHNICAL-RELATION-MATRIX-IS-EXACT`: üç stance × dört teknik
   verdict-state Bölüm MANUAL §2.1.2'deki 12 relation değerini verir ve
   classification/display-label'ı değiştirmez.
6. `:c6 PANEL-MIXED-REUSE-ATTRIBUTION-AND-NO-FABRICATION`: mixed
   manual/single/panel child kayıtları, exact source-id, SINGLE assessment
   reuse ve tek participant'ta no-fabrication korunur.
7. `:c7 PANEL-DIRECT-AND-REDERIVATION-CAUSES-ARE-EXACT`: direct 16,
   relational 11, re-derivation 15; count/duplicate cause/path ve ilk-kusur
   sırası exacttır; negatif yollar octet/file üretmez.
8. `:c8 MANUAL-SINGLE-BYTES-AND-GOLDENS-UNCHANGED`: MANUAL/SINGLE package,
   report ve Markdown byte davranışı ile iki MANUAL golden değişmez.

Mevcut 49 acceptance çifti içindeki dört rename 1:1'dir; sekiz distinct `:c`
çiftiyle final map 57'dir. Her yeni `:c` testi yalnız kendi item'ı için exact
bir `note-acceptance` çağrısı yapar; mevcut `:a05` + `:x2` çift çağrıları
değişmez. `acceptance-map-violations` yalnız `:not-executed`, `:unmapped-id`,
`:unmapped-pair` sınıflarını kullanır. SINGLE coverage gate değişmeden kalır;
PANEL coverage gate `:c1`–`:c8` için named iki RED ve bir GREEN taşır.

## 15. Otorite ve kaynaklar

Öncelik:

1. Proje Sahibinin exact kararları ve `governance/DECISIONS.md`;
2. yalnız B10 deltaları için S-0027 + S-0027-A1 + S-0027-A2 +
   S-0027-A3, onay P-0042;
3. yalnız B09 deltaları için S-0025 + S-0025-A1, onay P-0039;
4. S-0013 + A1 + A2 + A3, onay P-0016;
5. bu belge;
6. `MANUAL-CORE.md` core semantiği;
7. implementation/test.

Kaynaklar:

- `contracts/MANUAL-CORE.md` §2–4, §7.4–7.5, §11;
- `src/records.lisp`, `src/classify.lisp`, `src/report.lisp`;
- S1 I-0011 + I-0011-A1, kapanış R-0012;
- B09 S-0025 + S-0025-A1, onay P-0039;
- B10 S-0027 + S-0027-A1 + S-0027-A2 + S-0027-A3, onay P-0042;
- S1 sealed R2 condition/package/feature gözlemleri;
- shasht `src/read.lisp`, `src/utils.lisp`;
- yerel SBCL 2.6.3 `fd-stream.lisp`, `filesys.lisp`, `target-error.lisp`,
  `enc-basic.lisp`, `cold/exports.lisp` (installed-build identity not
  verified).

Bu belge yalnız reviewer kapanışıyla S2 `closed` olur. S2 kapanışı S3
production yetkisi veya Proje Sahibi GO/NO-GO kararı değildir.
