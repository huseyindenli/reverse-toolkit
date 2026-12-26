# `REV-TOOL-EVIDENCE-01` — araç adaptörü sonucundan core kanıtına sözleşme

Durum: v1 normatif sözleşme adayı. Bu belge `REV-TOOL-EVIDENCE-01-S1`
(S-0035 + A1 + A2, P-0058) kapsamındadır. Common Lisp uygulaması, ASDF
sistemi veya runtime kabulü değildir; S1 runtime sonucu `not-run`dır.

## 1. Amaç, otorite ve sınır

### 1.1 Amaç

Bu sözleşme first-party `reverse-sbcl-trace/1` ve
`reverse-binutils-cross-check/1` sonuçlarının MANUAL-CORE kayıtlarına tek,
deterministik ve runtime'da enforce edilebilir eşlemesini tanımlar. Bridge'in
gelecek sistemi `reverse/tool-evidence`, paketi `REVERSE-TOOL-EVIDENCE`dır.
Sistem exact `reverse`, `reverse/sbcl-trace` ve `reverse/binutils`
dependency'lerine sahiptir. Core, REVERSE-JSON ve iki adaptör bridge'e bağımlı
olmaz; mevcut sistem veya contract'lar değişmez.

Bridge yalnız caller'ın bellekte verdiği first-party octet girdileri üzerinde
çalışır. Dosya, stream, ağ, subprocess, capture, tool çalıştırma, `load`,
`eval`, reader, command dispatch, global mutable state veya persistence yoktur.
Artifact path'leri caller beyanıdır; bridge path'in varlığını veya byte'larını
okumaz. Üçüncü taraf materyal, Ghidra/ImHex/RenderDoc, performans ve Proje
Sahibi GO/NO-GO kapsam dışıdır.

### 1.2 Validation authority

Public API hazır adapter envelope'u **almaz**. Caller'ın “validated envelope”
beyanı otorite değildir. Bridge raw girdiyi, §3 context'indeki adapter
provenance'ıyla ilgili public adaptöre kendisi verir:

- trace yolu `REVERSE-SBCL-TRACE:PARSE-SBCL-TRACE`;
- binutils yolu `REVERSE-BINUTILS:ANALYZE-BINUTILS-BUNDLE`.

Başarı envelope'u bu exact çağrının fresh dönüşüdür ve dördüncü değer olarak
aynen döner. Bridge envelope'u plist'ten yeniden kurmaz, caller envelope'unu
kabul etmez ve adapter semantiğinin eksik ikinci doğrulayıcısını yazmaz.
Adapter condition'ı veya ANSI `program-error` aynen iletilir; sarılmaz.

### 1.3 Claim sınırı

Caller claim statement, evidence kind, verdict, execution, source-kind,
source-id, detail veya core run sonucu veremez. Bridge §5'teki üç canonical
statement'ı ve eşlemeyi kurar. Caller yalnız kimlikleri, ortak provenance
alanlarını, iki artifact ref'i ve gerçek verification-run olgularını verir.
Bu nedenle adapter sonucu arbitrary caller claim'ini destekleyemez.

Trace parse başarısı ile trace anomalisi iki ayrı claim/evidence'dır. Binutils
`:consistent` ve `:inconsistent` bir canonical tutarlılık testinin iki
sonucudur. Bir envelope iki farklı core anlamına sessizce dönüştürülemez.

## 2. Public yüzey, temsil ve terimler

### 2.1 Exact export'lar

`REVERSE-TOOL-EVIDENCE` exact beş external sembol taşır:

1. `MAP-SBCL-TRACE-EVIDENCE`
2. `MAP-BINUTILS-EVIDENCE`
3. `TOOL-EVIDENCE-ERROR`
4. `TOOL-EVIDENCE-ERROR-CODE`
5. `TOOL-EVIDENCE-ERROR-FIELD`

Exact lambda list'ler:

```lisp
(map-sbcl-trace-evidence octets context)

(map-binutils-evidence
 disassembly relocation-disassembly readelf-sections readelf-symbols
 nm-symbols raw-sections gcc-assembly context)
```

Public API private core constructor, reader veya type sembolü export etmez.
Bridge, REVERSE-JSON emsali gibi private core constructor'ları yalnız kendi
paket içinden çağırabilir. Dönen core kayıtları caller tarafından public core
işlevlerine verilir; ham temsil gözlenebilir sözleşme değildir.

### 2.2 Context ve entry

Context, fill pointer'ı olmayan fresh veya caller-owned `simple-vector`dür.
Her eleman exact iki elemanlı `simple-vector` entry'sidir:

```lisp
#(:field value)
```

Alan keyword'ü ve sıra §3 tablolarıyla exacttır. Alist/plist/hash-table,
duplicate, eksik, fazladan, sıra dışı veya bilinmeyen alan geçersizdir.
Context `:format` değeri ayrı v1 discriminator'ıdır; adapter envelope formatı
değildir. Context input'tur ve değiştirilmez.

### 2.3 Dört dönüş değeri

Başarıda exact dört değer döner:

1. fresh `simple-vector` claim-record;
2. fresh `simple-vector` evidence-record;
3. fresh `simple-vector` verification-run-record;
4. ilgili public adapter'ın fresh envelope'u.

Trace ilk üç vektörde sırasıyla 2, 2 ve 1 eleman; binutils 1, 1 ve 1 eleman
taşır. Core record'ları ve envelope aynı çağrının tek composite sonucudur.

### 2.4 Ortak gramer

- `id`: MANUAL-CORE `id-p`, 1–256 UTF-8 byte.
- `text+`: 1–65.536 UTF-8 byte.
- `path`: MANUAL-CORE güvenli repo-relative path, 1–4.096 UTF-8 byte.
- `assumptions`: exact `:not-applicable` veya 1–4.096 elemanlı fresh/simple
  string vector; her eleman `text+`.
- `artifact-refs`: exact iki farklı `path` string'inden oluşan simple-vector.
  İlk yol raw caller-captured input bundle'ına, ikinci yol authoritative
  adapter envelope artifact'ına işaret eder. Bridge ikisini de okumaz/yazmaz.
- `review-mode`: `:manual`, `:single` veya `:panel`.
- `profile`: `:correctness` veya `:measurement`.
- `exact-commit`: 40 küçük-hex.
- `failure-code`: trace için exact `:not-applicable`; binutils için exact
  `:not-applicable` veya `:binutils-inconsistent`. Durumla eşleşme K6'dadır.
- Context'teki her string domain'li alan K3'te **strict UTF-8 encode
  edilebilir** olmalıdır. Burada encode edilebilirlik Unicode scalar
  değerlerinin UTF-8'idir; `U+D800`–`U+DFFF` surrogate code point'i içeren
  string encode edilemez. Böyle bir değer toplam-boyut hesabına girmez:
  şema sırasındaki kendi alanında `invalid-context-field` olur. Boş string
  yalnız ilgili alanın ayrıca izin verdiği yerde encode edilebilir ve
  geçerlidir.

Bir context'teki claim/evidence primary kimlikleri ve `test-id` değerleri
`string=` bakımından pairwise distincttir. Trace'te bu küme indeks 1–5'teki
beş, binutils'te indeks 1–3'teki üç kimliktir. Her run-id ayrıca bu kümeye
göre distincttir; iki run-id'nin birbirine eşitliği K4'te zorunludur.
Context'in toplam string UTF-8 boyutu 1.048.576 byte'ı aşamaz.

## 3. Exact context şemaları

### 3.1 Trace context — 31 entry

| İndeks | Alan | Exact domain |
|---:|---|---|
| 0 | `:format` | string `"reverse-tool-evidence-sbcl-trace-context/1"` |
| 1 | `:claim-id` | parse claim `id` |
| 2 | `:evidence-id` | parse test evidence `id` |
| 3 | `:anomaly-claim-id` | anomaly claim `id` |
| 4 | `:anomaly-evidence-id` | anomaly observation `id` |
| 5 | `:test-id` | parse test `id` |
| 6 | `:review-mode` | §2.4 enum |
| 7 | `:scope` | `text+` |
| 8 | `:assumptions` | §2.4 |
| 9 | `:artifact-refs` | §2.4 exact iki path |
| 10 | `:adapter-run-id` | adapter `id` |
| 11 | `:verification-run-id` | core run `id`; §4.2 madde 4'te eşitlik kapısı |
| 12 | `:exact-commit` | 40 küçük-hex |
| 13 | `:sbcl-version` | `text+` |
| 14 | `:platform` | `text+` |
| 15 | `:profile` | §2.4 enum; adapter'a da aynen verilir |
| 16 | `:fasl-cache-directory` | MANUAL-CORE directory-path |
| 17 | `:seed` | tamsayı veya `:not-applicable` |
| 18 | `:input-version` | exact string `"reverse-sbcl-trace/1"` |
| 19 | `:configuration-id` | exact string `"reverse-tool-evidence-sbcl-trace/1"` |
| 20 | `:metrics` | exact `:not-applicable` |
| 21 | `:exit-code` | exact tamsayı `0` |
| 22 | `:failure-code` | exact `:not-applicable` |
| 23 | `:source-sha256` | adapter §5 küçük-hex64 |
| 24 | `:implementation` | adapter §5 `stringp`, strict UTF-8 encode edilebilir (boş dahil); supported producer literal K5'te |
| 25 | `:implementation-version` | adapter §5 `stringp`, strict UTF-8 encode edilebilir (boş dahil); supported producer literal K5'te |
| 26 | `:machine` | adapter §5 `stringp`, strict UTF-8 encode edilebilir (boş dahil); supported producer literal K5'te |
| 27 | `:software` | adapter §5 `stringp`, strict UTF-8 encode edilebilir (boş dahil); supported producer literal K5'te |
| 28 | `:compile-warnings-p` | exact boolean |
| 29 | `:compile-failure-p` | exact boolean |
| 30 | `:reserved` | exact `:not-applicable`; v1 extension noktası değildir |

`:reserved` alanının bulunması ve NA olması bilinmeyen alan kabulü değildir;
31-entry şemanın exact son alanıdır. v2 bu alanı başka anlama çeviremez.

### 3.2 Binutils context — 29 entry

| İndeks | Alan | Exact domain |
|---:|---|---|
| 0 | `:format` | string `"reverse-tool-evidence-binutils-context/1"` |
| 1 | `:claim-id` | `id` |
| 2 | `:evidence-id` | `id` |
| 3 | `:test-id` | `id` |
| 4 | `:review-mode` | §2.4 enum |
| 5 | `:scope` | `text+` |
| 6 | `:assumptions` | §2.4 |
| 7 | `:artifact-refs` | §2.4 exact iki path |
| 8 | `:adapter-run-id` | adapter `id` |
| 9 | `:verification-run-id` | core run `id`; §4.2 madde 4'te eşitlik kapısı |
| 10 | `:exact-commit` | 40 küçük-hex |
| 11 | `:sbcl-version` | `text+` |
| 12 | `:platform` | `text+` |
| 13 | `:profile` | §2.4 enum |
| 14 | `:fasl-cache-directory` | MANUAL-CORE directory-path |
| 15 | `:seed` | tamsayı veya `:not-applicable` |
| 16 | `:input-version` | exact string `"reverse-binutils-cross-check/1"` |
| 17 | `:configuration-id` | exact string `"reverse-tool-evidence-binutils/1"` |
| 18 | `:metrics` | exact `:not-applicable` |
| 19 | `:exit-code` | §5.2'den türeyen exact `0` veya `1` |
| 20 | `:failure-code` | exact `:not-applicable` veya `:binutils-inconsistent`; §5.2 eşleşmesi K6'da |
| 21 | `:source-id` | binutils §3 first-party `id` |
| 22 | `:source-sha256` | binutils §3 küçük-hex64 |
| 23 | `:object-name` | binutils §3 |
| 24 | `:object-sha256` | binutils §3 küçük-hex64 |
| 25 | `:optimization` | exact `:o0` veya `:o2` |
| 26 | `:material-origin` | exact `:first-party` |
| 27 | `:toolchain-id` | binutils §3 exact literal |
| 28 | `:reserved` | exact `:not-applicable` |

Binutils `:material-origin` ve `:toolchain-id` domain'leri bridge'in yalnız
first-party, sealed-v1 kapsamı nedeniyle bilerek adapter gramerinden daha
dardır. Bu iki alandaki başka fakat adapter-gramerce geçerli değer K5'e
iletilmez; K3'te ilgili field ile `invalid-context-field` olur.

## 4. Condition ve exact kapı sırası

### 4.1 Bridge condition

`TOOL-EVIDENCE-ERROR`, `error` alt sınıfıdır. Reader'lar:

- `TOOL-EVIDENCE-ERROR-CODE`: aşağıdaki kapalı keyword;
- `TOOL-EVIDENCE-ERROR-FIELD`: ilgili context keyword'ü veya `nil`.

Kapalı code kümesi ve anlamı:

| Kod | Anlam |
|---|---|
| `:invalid-context` | context/simple entry shallow şekli yanlış |
| `:missing-context-field` | beklenen indekste entry yok |
| `:context-field-order` | beklenen indekste başka keyword var |
| `:extra-context-field` | exact uzunluktan fazla entry var |
| `:invalid-context-field` | alan §2–§3 domain'i dışında |
| `:context-size` | toplam text sınırı aşıldı |
| `:run-id-mismatch` | iki geçerli run-id `string/=` |
| `:run-verdict-mismatch` | adapter sonucu ile exit/failure uyuşmuyor |
| `:internal-core-rejection` | bridge'in kurduğu kayıt public core kapısından geçmedi; implementation bug |

`field`, ilk kusurlu/eksik/fazla alan keyword'üdür; shallow context kusurunda
`nil`dir. Birden çok kusur tek condition'a indirgenir.

### 4.2 K1–K7

1. **K1 — ANSI arity.** Yanlış positional argüman sayısı `program-error`;
   bridge condition'ına çevrilmez.
2. **K2 — context shallow shape.** Context simple-vector değilse
   `invalid-context/nil` olur. Sonra şema indeksleri 0'dan son indekse doğru
   tek geçişte taranır. Her indekste sırasıyla: entry yoksa
   `missing-context-field` ve `field` beklenen keyword; mevcut entry exact iki
   elemanlı simple-vector değilse veya ilk elemanı keyword değilse
   `invalid-context/nil`; keyword beklenenden farklıysa
   `context-field-order` ve `field` **beklenen** keyword olur. Şema indeksleri
   kusursuz bittikten sonra ilk fazla entry `extra-context-field`dır; `field`,
   entry exact ve ilk elemanı keyword ise bulunan keyword, aksi halde `nil`dir.
   Dolayısıyla kısa bir context'teki daha erken yanlış keyword, daha sonraki
   missing alandan önce raporlanır. Format dahil unknown/extra alan kabul
   edilmez.
3. **K3 — alan grameri.** §3 sırasıyla ilk domain kusuru
   `invalid-context-field`; `field` o indeksin keyword'üdür. Bir kimlik
   doğrulandıktan sonra şema sırasındaki daha önce doğrulanmış primary/test
   kimlikleriyle karşılaştırılır; ilk duplicate'te `field` **sonraki**
   kimliğin keyword'üdür. `:adapter-run-id` ve `:verification-run-id` de ayrı
   ayrı primary/test kümesine göre aynı noktada sınanır, fakat birbirleriyle
   eşitlikleri K4'e bırakılır. Artifact path distinct kapısı
   `:artifact-refs` alanında uygulanır. Bütün alanlar geçmeden toplam text
   sınırı denenmez. String alanında §2.4 strict UTF-8 encode edilebilirlik
   aynı alanın domain kapısıdır; kodlanamayan string kendi field'ında
   `invalid-context-field` verir ve toplam hesabı yapılmaz. Bütün alanlar
   geçtikten sonraki aşım `context-size/nil`dır.
4. **K4 — explicit run binding.** İki run ID ayrı alan olarak doğrulandıktan
   sonra `string=` değilse `run-id-mismatch` ve field exact
   `:verification-run-id`dır. Adapter run-id'nin core run-id olduğu
   varsayılmaz; eşitlik bu kapıyla kanıtlanır.
5. **K5 — authoritative adapter.** §1.2'deki public adapter raw girdiler ve
   context provenance'ıyla çağrılır. Trace `:implementation`,
   `:implementation-version`, `:machine` ve `:software` alanları K3'te
   adapter §5'in `stringp` grameri ile §2.4 strict UTF-8 kapısına göre (boş
   string dahil) sınanır;
   v1 producer literal'i (ör. `"SBCL"`) K5'in authoritative
   `:unsupported-producer` kapısındadır.
   Böylece `"CCL"` K3 bridge condition'ı değildir. Adapter envelope formatı
   caller girdisi değildir ve yalnız K5'te authoritative adapter tarafından
   üretilir. Adapter/ANSI condition aynen iletilir.
6. **K6 — semantic mapping.** Trace'te exit/failure exact `0`/NA olmalıdır.
   Binutils `:status` sonucuna göre §5.2 exact çifti zorunludur. Aksi
   `run-verdict-mismatch`, sırasıyla önce `:exit-code`, sonra
   `:failure-code` field'ındadır.
7. **K7 — build ve self-gate.** §5 kayıtları private core constructor'larla
   fresh kurulur. Her evidence public `validate-evidence-record` ile; her
   claim/run private shape validator emsaliyle doğrulanır. Sonra her claim
   public `classify-claim` ve bütün composite public `build-report-model`
   için §7'deki reachability'yi sağlar. Bridge'in kendi kurduğu değerin
   reddi `internal-core-rejection`dır; başka sonuca coercion yoktur.

K2–K4 bitmeden adapter çağrılmaz. K5 başarı vermeden core record kurulmaz.

## 5. Canonical claim ve core eşlemesi

### 5.1 Trace — iki claim, iki evidence, bir run

Claim vektörü sırası parse, anomaly'dir.

**Parse claim**

- `id`: context `:claim-id`.
- common: `source-kind=:tool`, `source-id="reverse-sbcl-trace/1"`, context
  review-mode/scope/assumptions.
- statement exact:
  `The caller-captured trace is parseable under reverse-sbcl-trace/1.`
- evidence-ids: yalnız context `:evidence-id`.

**Parse evidence**

- common aynı; `id=:evidence-id`, `claim-id=:claim-id`.
- `kind=:test`, `execution=:ran`, `verdict=:supported`.
- detail exact ASCII:
  `format=reverse-sbcl-trace/1;parse=supported;trace-octets=N;trace-sha256=H`
  (`N` canonical decimal; `H` envelope değeri).
- artifact-refs context'in iki path'inin fresh kopyasıdır.
- `test-id` context; `verification-run-id` context core run-id.
- proof/assessment alanları exact `:not-applicable`.

**Anomaly claim**

- `id=:anomaly-claim-id`, common aynı.
- statement exact:
  `The caller-captured trace has no reverse-sbcl-trace/1 structural anomalies.`
- evidence-ids yalnız `:anomaly-evidence-id`.

**Anomaly evidence**

- common aynı; `id=:anomaly-evidence-id`, claim-id anomaly claim'dir.
- `kind=:observation`, `execution=:ran`.
- anomaly vektörü boşsa `verdict=:supported`, değilse `:contradicted`.
- detail exact ASCII, bu sırada:
  `format=reverse-sbcl-trace/1;structure=S;anomalies=N;leading-text=A;empty-page=B;unknown-section=C;component-name-not-available=D;ungrouped-page=E;missing-final-newline=F`
  Burada `S` `complete|irregular`; N toplam ve A–F authoritative envelope
  anomali kodlarının canonical decimal sayımlarıdır. N = A+B+C+D+E+F
  invariant'ı zorunludur. Hiçbir anomaly sessizce düşmez: bütün elemanlar
  dördüncü dönüş envelope'unda aynen kalır, core detail her kapalı kodun
  sayısını ve toplamı taşır.
- artifact-refs fresh kopya; test/run/proof/assessment alanları exact NA.

**Run**

Tek run context alanlarının fresh core kaydıdır. `run-id` core run-id;
`exit-code=0`, `failure-code=:not-applicable`; diğer alanlar context'tir.
Bu run yalnız parse test evidence tarafından referanslanır. Anomaly observation
structured run-id taşımaz.

### 5.2 Binutils — tek claim, evidence ve run

Claim common source'u `:tool` / `"reverse-binutils-cross-check/1"`dır;
statement exact:

`The caller-captured bundle is suite-internally consistent under reverse-binutils-cross-check/1.`

Claim evidence-ids yalnız context `:evidence-id`dir. Evidence `kind=:test`,
`execution=:ran`, `test-id` ve verification-run-id context'tendir.

- envelope `:status=:consistent` ise evidence `verdict=:supported`, run
  `exit-code=0`, `failure-code=:not-applicable`;
- envelope `:status=:inconsistent` ise evidence `verdict=:contradicted`, run
  `exit-code=1`, `failure-code=:binutils-inconsistent`.

Başka exit/failure çifti kabul edilmez. Detail exact ASCII:

`format=reverse-binutils-cross-check/1;status=S;failed-gates=G;findings=F`

S `consistent|inconsistent`; G, role `:gate` ve status `:fail` olan check
sayısı; F findings vector uzunluğudur. `consistent` için G=F=0;
`inconsistent` için G≥1 ve contract'ın normal envelope invariant'ı gereği
F≥1'dir. Report-only C12 G'ye girmez.

### 5.3 Common record freshness ve aliasing

Her common string/vector her record konumuna ayrı fresh kopyalanır. Claim,
evidence, run, output vektörleri, context, raw inputs ve envelope arasında
mutable `eq` paylaşımı yoktur. Aynı string değeri birden çok alanda bulunsa da
nesneler distincttir. Adapter envelope'un kendi daha güçlü freshness kuralı
korunur. Keyword, tamsayı, `t`, `nil` ve NA mutable sayılmaz. Bir çıktı
mutasyonu başka çıktıyı, input'u veya sonraki çağrıyı değiştiremez.

## 6. Hata ve sınır vektörleri

### 6.1 Context ve adapter provenance

Missing/invalid context K2/K3 sonucudur. Adapter provenance alanları önce
bridge gramerinden, sonra authoritative adapter'ın kendi daha dar
missing/invalid/unsupported kapısından geçer. Trace ve binutils adapter
condition code/field/offset payload'u değiştirilmez.

Forged envelope için public parametre yoktur. Bir envelope'u ek positional
argüman yapmak ANSI `program-error`; context'e `:envelope` eklemek K2
`extra-context-field`/`context-field-order`; envelope formatını context formatı
yerine vermek K3 `invalid-context-field/:format`tır.

### 6.2 Limit ±1

Contract vector'ları en az şu bridge sınırlarını exact kapsar:

- `scope`: 65.535 ve 65.536 UTF-8 byte GREEN; 65.537
  `invalid-context-field/:scope` RED;
- context total text: 1.048.576 GREEN; 1.048.577 `context-size` RED;
- adapter raw sınırları bu bridge vektörlerinde yeniden üretilmez: raw sınır
  caller context'inden önce authoritative K5 adapter'ına aittir ve bridge
  sonucu değiştirmez. Trace için `SBCL-TRACE-ADAPTER.md` §13.3 B1/B2/B3,
  binutils için `BINUTILS-ADAPTER.md` §4.2 ve mühürlü S2 limit vektörleri
  authoritative −1/at/+1 kaynağıdır. S1 bridge envanteri bunların hash'ini
  kaynak tablosunda bağlar; ayrı public bridge row'u şart değildir.

Artifact sayısı v1'de genel 4.096 sınırı değil exact iki olduğundan 1 veya 3
eleman `invalid-context-field/:artifact-refs`tir.

### 6.3 Stale version ve extension

Context format, input-version ve configuration-id exact `/1`dir. Herhangi
birinin `/0`, `/2` veya başka değeri K3'te kabul edilmez. Adapter envelope
formatı caller'ın seçebileceği public girdi değildir: K5'in mevcut adapter
formatı authoritative'dir; stale adapter contract/hash yalnız `$adapter-case`
ref ve trust-root dişiyle RED olur, ayrı public input row'u yoktur.
`:reserved` yalnız NA'dır. Unknown/extra field forward-compatible sayılmaz.

## 7. Core reachability ve tüketiciler

1. Her evidence `validate-evidence-record` için `(t, #())` verir.
2. Her claim, kendi evidence'ı ve gerekli run vektörüyle `classify-claim`
   kapısından geçer. Trace parse etiketi `tested`; anomaly etiketi anomaly
   yoksa `observed`, varsa `contradicted`; binutils etiketi consistent ise
   `tested`, inconsistent ise `contradicted`dır.
3. Caller geçerli bir report header sağlayınca claim/evidence/run vektörleri
   `build-report-model`e doğrudan verilebilir; orphan evidence/run yoktur.
4. Trace anomaly observation tek başına/observation kümesi içinde
   `compare-observations`a uygundur. Trace parse test ve binutils test
   `summarize-test-results`a, ilgili run vektörüyle uygundur.
5. `compare-observations` test kabul etmez; `summarize-test-results`
   observation kabul etmez. “Bütün bridge çıktıları iki consumer'a da gider”
   genellemesi yasaktır.

Bridge report header kurmaz ve Markdown render etmez. Claim/evidence/run
üretimi dışındaki classification/report sonuçlarını cache'lemez veya caller'dan
kabul etmez.

## 8. Canonical JSON mirror ve vector şeması

### 8.1 Mirror domain'i

S1 statik vektör dosyası formatı `reverse-tool-evidence-vectors/1`dir.
JSON UTF-8, son LF, anahtarlar bu sözleşmedeki sıra ve boşluksuz canonical
encoding kullanır. JSON object key sırası normatiftir; duplicate key yoktur.

Lisp değerleri injective şu tag'lerle aynalanır:

- keyword: `{ "$keyword": "lowercase-hyphen" }`;
- octet vector: `{ "$octets": "lowercase-even-hex" }`;
- uzun sentetik ASCII string: `{ "$ascii-repeat": {"char":"x","count":N} }`;
  yalnız vector input/output'unda exact `x` tekrarını kısaltır; N ≥ 1'dir ve
  Lisp anlamı N karakterli string'dir;
- simple-vector: `{ "$vector": [ ... ] }`;
- core record: `{ "$record": "claim|evidence|run", "fields": [[tagged-keyword,value],...] }`;
- adapter oracle ref: `{ "$adapter-case": {"contract-sha256":H,"case-id":ID,"case-sha256":H} }`.

`$adapter-case` byte ve hash kuralı kapalıdır. Trace'te byte aralığı exact
ASCII `#### <case-id> ` marker'ının ilk byte'ından, bir sonraki `\n#### `
marker'ının hemen öncesine (son case ise EOF'a) kadardır; `case-sha256` bu
aralığın SHA-256'sıdır. Binutils'te seçilen sealed S2 row, sealed JSON'daki
member sırası korunup boşluksuz UTF-8 canonical JSON olarak yazılır ve exact
bir LF eklenir; `case-sha256` bu byte'ların SHA-256'sıdır. Contract hash ve
case ID de exact eşleşmeden ref çözülmez. Sıfır hash/sentinel yoktur.

String, integer, boolean JSON primitive'dir. Lisp list/plist mirror domain'ine
girmez. NA keyword tag'idir; JSON null kullanılmaz. Record field sırası
MANUAL-CORE constructor sırasıdır. Adapter envelope yeniden aynalanmaz:
authoritative adapter contract içindeki exact case byte aralığı veya sealed
binutils S2 vector row'u üçlü ref ile tekil bağlanır. Bu gerekçeli dar mirror,
adapter envelope semantiğini kopyalamadan bridge'e özgü composite sonucu
injective kılar.

### 8.2 Vector row

Her row exact şu key sırasındadır:

```text
id, adapter, oracle, public-input, context, expect
```

`public-input` raw octetlerin `$octets` değeri veya contract/sealed-oracle
recipe ref'idir; `envelope` alanı yoktur. Her row'da `public-input.raw`,
`oracle` ile byte/eşdeğer ref olarak exact aynıdır ve validator ref'i
authoritative kaynak byte'larından yeniden çözer. `expect` ya
`{"result":"values",...}` ve dört dönüş mirror'ı + identity assertions,
ya `{"result":"condition","type":...,"code":...,"field":...}`dir.
Condition `field` bir context keyword adı string'idir; §4.2'nin
`context-size/nil` ve `invalid-context/nil` sonuçlarında Lisp `nil`, bu
alanın kapalı boolean konumu nedeniyle JSON `false` olarak aynalanır.
Identity assertions bütün input/output distinctlik sınıflarını listeler;
`input-output-shared` yalnız `false` olabilir.

Minimum GREEN inventory:

- trace E01 complete;
- altı anomaly kodunun her birini içeren E03/E08/E10/E12/E15/E16 row'ları;
- binutils sealed S2 `all-pass` ve `c01-fail` row'ları;
- scope 65.535/65.536 ve context-total exact sınır GREEN'leri.

Minimum condition inventory: missing ve invalid provenance; run mismatch;
incomplete/malformed run; forged envelope şekli; stale context/input ve
configuration version; context-total +1; scope +1; unknown/extra field.
Missing provenance row'u `:source-sha256` indeksinden önce biten context ile
bu alanı gerçekten eksik bırakır. Forged envelope row'u context'e exact
`:envelope` entry'si ekler. Adapter formatı caller girdisi olmadığı için
public condition row'u değil, aşağıdaki stale-authority dişidir. Alias ise
condition row'u değil identity assertion dişidir. Her condition row gerçek,
çözülebilir E01 (veya ilgili adapter) ref'ini taşır; K2→K3→K4 algoritması
context'ten yeniden çalıştırılıp exact ilk condition elde edilir.

### 8.3 On sekiz zorunlu diş

Her diş, adı verilen GREEN row'un canonical JSON'unda exact bir JSON değer
değişikliği/ekleme/silmedir. Base validator exit 0; mutant validator exit 1 ve
exact failure-code verir:

| ID | Single fault | Failure code |
|---|---|---|
| `TE-RED-01` | public input'a forged envelope alanı ekle | `forged-envelope` |
| `TE-RED-02` | fixed statement'ı arbitrary caller statement yap | `claim-statement` |
| `TE-RED-03` | inconsistent binutils verdict'ünü supported yap | `status-verdict` |
| `TE-RED-04` | anomaly toplamını sıfırla | `anomaly-count` |
| `TE-RED-05` | observation verification-run-id alanını doldur | `observation-run-id` |
| `TE-RED-06` | testin tek run kaydını sil | `test-run-missing` |
| `TE-RED-07` | supported run exit-code'unu 1 yap | `run-verdict` |
| `TE-RED-08` | core run-id'yi adapter run-id'den ayır | `run-id-mismatch` |
| `TE-RED-09` | context formatını `/0` yap | `stale-format` |
| `TE-RED-10` | identity'de input/output shared=true yap | `alias` |
| `TE-RED-11` | context'e unknown extra entry ekle | `extra-field` |
| `TE-RED-12` | scope'u 65.537 ASCII byte yap | `limit-plus-one` |
| `TE-RED-13` | `public-input.raw` ref'ini başka geçerli case ref'i yap | `public-input-oracle` |
| `TE-RED-14` | condition row'una kayıtlı condition'dan önce bir domain kusuru ekle | `condition-first-fault` |
| `TE-RED-15` | kısa context'te missing'den önceki keyword'ü değiştir | `condition-first-fault` |
| `TE-RED-16` | trace context profile'ını authoritative asserted profile'dan ayır | `oracle-provenance` |
| `TE-RED-17` | adapter ref contract hash'ini stale değer yap | `oracle-ref` |
| `TE-RED-18` | trace implementation-version'ı boş string yap | `oracle-provenance` |

Producer mutant üretmez. Ayrı mutator yalnız bu tabloyu uygular. Bağımsız
validator producer veya mutator'ı import etmez ve onların ortak parser/helper
kodunu kullanmaz.

## 9. S1 statik kanıt ve runtime sonucu

S1 producer/validator yalnız P-0058'in `/usr/bin/python3 -I -B`, Python
3.12.3, env-i-4 ve stdlib-only sınırında kısa statik işlemdir. Repo contract
hash'lerini ve frozen external oracle hash'lerini okur; adapter/core/SBCL
çağırmaz, subprocess veya ağ kullanmaz, repo'yu değiştirmez.

Owner kökü en az contract kopyası/hash'i, producer, producer'ı import etmeyen
validator, mutator, canonical vector, on sekiz mutant, GREEN/RED receipt'leri,
manifest ve secret scan taşır. Runtime sonucu exact `not-run`dır; statik
vector/checker sonucu runtime acceptance değildir.

## 10. Version, STOPPED ve sonraki slice

Bu v1 yalnız iki first-party adapter formatı ve mevcut MANUAL-CORE şemasıdır.
Core/adapter contract değişikliği, yeni dependency, üçüncü taraf materyal,
başka tool domain'i, public schema genişlemesi veya burada ifade edilemeyen
anlam S1 içinde uydurulmaz. Hash/version sapması `stale-format` veya STOPPED;
semantik mevcut core ile ifade edilemezse lifecycle
`blocked-by-core-contract-choice` olur ve S2 yetkisi doğmaz.

S1 kapanışı yalnız reviewer R-kaydıyla `closed / S2-registration-permitted`
olabilir. S2 ayrıca kaydedilmeden ASDF, package, production, test veya mevcut
dosya değişikliği yapılamaz. Bu sözleşme performans, ürün kabulü veya Proje
Sahibi GO/NO-GO kararı değildir.
