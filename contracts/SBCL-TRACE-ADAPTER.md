# SBCL Trace Zarf Adaptörü Sözleşmesi — Sürüm 1

- **Kimlik:** `REV-SBCL-TRACE-IR-ADAPTER-01-S2`
- **Format:** `reverse-sbcl-trace/1`
- **Sistem / paket (S3):** `reverse/sbcl-trace` / `REVERSE-SBCL-TRACE`
- **Normatif taban:** S-0016 + S-0016-A1 + S-0016-A2 (P-0020, P-0021)
- **Kanıt tabanı:** S1 R3 kökü
  `/home/reverseusr/reverse-owner-sbcl-trace-ir-s1-r3/` (`SHA256SUMS`
  `a448cc523b6b2e7a011b9544f4664af7967c9b83761e91b376db31ab6c187585`),
  I-0014-A1, R-0015
- **Golden/örnek üretimi:** I-0015; repo-dışı mühürlü kök
  `/home/reverseusr/reverse-owner-sbcl-trace-ir-s2/`
- **Runtime:** Bu sözleşme için SBCL koşulmadı (`not-run`). Beklenen
  değerler kurallardan ve sealed R3 byte'larından owner üreticisiyle
  hesaplandı.

Bu belge SBCL compiler trace zarf adaptörünün public sözleşmesidir. Kayıt
metniyle uyuşmazlıkta S-0016 + A1 + A2 bağlayıcıdır; bu belge o kararları
exact örnek ve golden'larla sabitler. Belge yeni karar eklemez.

## 1. Amaç, kapsam ve kapsam dışı

### 1.1 Amaç

Adaptör, SBCL 2.6.3 / X86-64 / Linux'un varsayılan trace hedefleriyle
ürettiği bir compiler trace'inin byte'larını ve caller'ın beyan ettiği
provenance'ı alır. Tek bir değer döndürür: `reverse-sbcl-trace/1`
envelope'u.

### 1.2 Kapsam

Kapsam yalnız trace **zarfıdır** (S-0016 §2.2):

- octet sınırları ve strict UTF-8;
- form-feed page'leri ve heading sınıflandırması;
- component adı/adresi heading grameri;
- dört page'lik component grupları;
- kapalı anomaliler;
- hesaplanan hash'ler;
- caller'ın beyan ettiği provenance.

### 1.3 Opak gövdeler

Page gövdeleri opaktır. IR1, IR2, VOP, assembly ve disassembly gövdeleri
ayrıştırılmaz ve string olarak dışarı verilmez; envelope raw trace'e
offset, uzunluk ve SHA-256 ile başvurur. Code size, instruction, boxing,
allocation veya optimizer gözlemi v1'de yoktur.

### 1.4 Core ile ilişki

- Core record'ları (`evidence-record`, `verification-run-record`) değişmez
  ve genişlemez. Envelope core'dan bağımsız bir değerdir.
- `:run-id` yalnız bir core run kimliğine yapılan referanstır; varlığı
  doğrulanmaz.
- Core eşlemesi ileride ayrı slice ve panel kararı ister.
- `MANUAL-CORE.md` §1, SBCL trace/IR parser'ını core kapsamı dışında tutar;
  bu adaptör ayrı sistemdir.

### 1.5 Kapsam dışı

- trace üretimi/capture (trusted tooling'de kalır, S-0015 §6.4);
- dosya okuma;
- normalization;
- karşılaştırma veya eşdeğerlik işlevi;
- varsayılan dışı trace hedefleri;
- SBCL 2.6.3/X86-64/Linux dışı üreticiler;
- Emacs/SINGLE/PANEL/Ghidra.

## 2. Dayanak olgular

Bu olgular kuralların dayanağıdır; S3 kabul kanıtı değildir (S-0016 §1).

1. **S1 runtime (R3, R2 ve reviewer `/tmp` yoklamaları).**
   - Üretici SBCL 2.6.3, `X86-64`, `Linux`'tur; iki profil × iki tekrar
     koşuldu.
   - Her trace strict UTF-8 ve ASCII'dir, NUL içermez ve LF ile biter.
   - Her trace 16 form-feed (0x0C) ve 17 page taşır. Page 0 sıfır
     byte'tır; page 1–16'nın her biri LF ile başlar.
   - Page'ler dört kez sırasıyla `ir1, ir2, assembly, disassembly`dır.
   - Component adları sırasıyla `"<unknown>"`,
     `"DEFUN REVERSE-TRACE-S1-MOD32"`, `"DEFUN REVERSE-TRACE-S1-MASK32"`
     ve `"top level form"`dur.
   - En uzun satır 126 byte'tır.

   I-0015 üreticisi bu olguları iki golden trace'te yeniden denetledi
   (§17).
2. **Heading basımı.** Kaynak:
   `/home/reverseusr/tmp/sbcl-build/sbcl-2.6.3/src/`.
   - `compiler/main.lisp:796`: `"~|~%;;;; component: ~S~2%"` component
     adını basar.
   - `main.lisp:802`: `"~%~|~%;;;; IR2 component: ~S~2%"`.
   - `compiler/codegen.lisp:246–249`: `*print-pretty* nil` ("force 1
     line") altında `"~|~%assembly code for ~S~2%"` component nesnesini
     basar.
   - `main.lisp:626–635`: `*print-pretty*` bağlanmadan
     `"~|~%Disassembly of code for ~S~2%"` component nesnesini basar.

   R3'te MOD32 ve MASK32 disassembly heading'leri iki satıra kırılmıştır:
   `#<SB-C:COMPONENT` + LF + 26 boşluk + `:NAME "…" {…}>`. Assembly
   heading'leri tek satırdır.
3. **Sıra ve hedefler.**
   - `main.lisp:612–637`: `:ir1` ve `:ir2` hedefleri describe sayfalarını,
     `:vop` hedefi assembly'yi, `:disassemble` hedefi disassembly'yi açar.
   - Varsayılan hedef kümesi `compiler/early-c.lisp:94`
     `(:ir1 :ir2 :vop :symbolic-asm :disassemble)`dir.
   - Varsayılan olmayan `:checkgen` (`main.lisp:505–507`) ek
     `;;;; component:` sayfası basar. `:constraints` ve `:pre-ir2-optimize`
     başka içerik ekler. S1 yalnız varsayılan kümeyi gözlemiştir.
4. **Component adı.**
   - `compiler/node.lisp:634`: `(name "<unknown>" :type t)`.
   - Ad string olabilir (`dfo.lisp:374,380`; `ir1report.lisp:520–533`);
     sembol (`ir1tran.lisp:540`) veya `leaf-debug-name` listesi
     (`main.lisp:1289`) de olabilir.
   - String'i `~S` ile basan `code/print.lisp:1103–1121` `quote-string`,
     yalnız `\` ve `"` önüne `\` koyar.
5. **Trace hedefi.** Pathname hedefi `main.lisp:1746–1752`'de
   `:external-format` verilmeden açılır. S1 harness caller stream'ini UTF-8
   açmıştır. Encoding caller'ın sorumluluğudur.
6. **Konum duyarlılığı (R-0015 notları 1–2).**
   - Pretty-printer yerleşimi path uzunluğuna bağlıdır.
   - `{…}` adresleri kökler arasında değişir, aynı kökte tekrar eder.
   - Aynı kökteki tekrarlar raw byte-eştir; bu iki profil için de
     geçerlidir.
7. **Repo.**
   - Repoda SHA-256 uygulaması yoktur.
   - `src/records.lisp:142` `+profiles+` değeri
     `(:correctness :measurement)`dır.
   - `id-p` (`:168–169`), 1–256 UTF-8 byte'lık encode edilebilir
     string'tir. Core testi `non-utf8-string-is-invalid`,
     `(string (code-char #xD800))`'ü geçersiz sayar.
8. **ANSI anahtar argümanları.** CLHS 3.4.1.4, 3.4.1.4.1, 3.5.1.4 ve
   3.5.1.6 (A2 §5):
   - true `:allow-other-keys` o çağrıda anahtar denetimini bastırır;
   - yinelenen anahtarda en soldaki çift kullanılır;
   - safe call'da bastırılmamış bilinmeyen anahtar ve tek sayıda keyword
     argümanı `program-error`dır.

## 3. Gösterim

1. **Byte dizisi.** `b"…"` bir byte dizisidir. Kurallar:
   - `"` ve `\` dışındaki basılabilir ASCII (0x20–0x7E) kendini temsil
     eder;
   - `\"` 0x22, `\\` 0x5C, `\n` 0x0A, `\t` 0x09, `\r` 0x0D, `\xHH`
     onaltılık HH byte'ıdır;
   - `+` birleştirir; `b"…" * k`, diziyi k kez tekrarlar; `*`, `+`'dan önce
     bağlanır.

   Satır başındaki `+` önceki satırla birleştirmedir. Örnek girdileri
   okunabilirlik için her 0x0C'den önce bölünür. Bir örneğin `octets`
   argümanı şunlardan biridir:
   - `b"…"` ifadesi veya `T0`: bu byte'ları taşıyan fresh bir
     `(simple-array (unsigned-byte 8) (*))`;
   - başka bir Lisp formu (`"abc"`, `'(1 2)`, `(make-array …)`): çağrıda
     olduğu gibi değerlendirilir.

   `P0[:k v]` içindeki `v` de çağrıda değerlendirilen bir Lisp formudur.
2. **T0.** Küçük tam trace (172 octet):

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

3. **P0.** Standart anahtar argümanları, bu sırayla:

```lisp
:run-id "s2-example" :profile :correctness
:source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
:implementation "SBCL" :implementation-version "2.6.3"
:machine "X86-64" :software "Linux"
:compile-warnings-p nil :compile-failure-p nil
```

   - `P0[:k v]`: `:k`'nin değeri `v` olur; konumu değişmez.
   - `P0[−:k]`: `:k` ve değeri çıkarılır.
   - Birden çok değişiklik `;` ile ayrılır.
4. **Beklenen hata.** `(code field octet-offset)`. Üç değer sırasıyla
   `sbcl-trace-error-code`, `sbcl-trace-error-field` ve
   `sbcl-trace-error-octet-offset` reader'larının döndürdüğü değerlerdir.
   Condition tipi `sbcl-trace-error`dır.
5. **Beklenen envelope.** Lisp basılı gösterimidir; boşluk ve satır sonu
   anlamsızdır.
   - `"…"` fresh bir `(simple-array character (*))`'dir; içinde `\\` ve
     `\"` kaçıştır.
   - `#(…)` fresh bir `simple-vector`, `(…)` fresh bir proper list'tir.
   - `:x` keyword'dür; `t`, `nil` ve tamsayılar ondalık olarak basılır.

   Eşitlik şöyle tanımlanır:
   - aynı anahtar sırası ve aynı uzunluk;
   - string'ler `string=`;
   - tamsayılar `=`;
   - keyword, `t` ve `nil` `eq`;
   - liste ve vektör tipleri gösterildiği gibi.

   “E01 envelope'u”, §16'daki E01'in exact envelope'udur.
6. **Kimlikler.**
   - X: tek kapı hata örneği;
   - V: geçerli provenance ve octet görünümü örneği;
   - Y: anahtar argüman denetimi;
   - C: A1 §2.2 çakışması;
   - U: UTF-8 vektörü;
   - E: sentetik envelope;
   - B: sınır;
   - G: R3 golden'ı.

## 4. Public API

### 4.1 Export'lar

Paket `REVERSE-SBCL-TRACE` exact beş sembol export eder:

- `PARSE-SBCL-TRACE`
- `SBCL-TRACE-ERROR`
- `SBCL-TRACE-ERROR-CODE`
- `SBCL-TRACE-ERROR-FIELD`
- `SBCL-TRACE-ERROR-OCTET-OFFSET`

### 4.2 Lambda list ve anahtar denetimi

```lisp
(parse-sbcl-trace octets &key run-id profile source-sha256 implementation
                              implementation-version machine software
                              compile-warnings-p compile-failure-p)
```

- Dokuz anahtarın hepsi zorunludur. Verilmeyen anahtar private bir
  sentinel ile ayırt edilir; varsayılan değer uydurulmaz.
- `&allow-other-keys`, `&rest` veya elle anahtar ayrıştırma yoktur. Anahtar
  denetimi değişmeden ANSI'dir (A2 §5):
  - safe call'da, true `:allow-other-keys` yokken bilinmeyen anahtar ve tek
    sayıda keyword argümanı `program-error`dır;
  - `:allow-other-keys` true ise bilinmeyen anahtarlar yok sayılır ve çağrı
    K1–K7 ile sürer;
  - aynı anahtar birden çok verilirse en soldaki kullanılır.
- `program-error` kapalı kod kümesine girmez; `sbcl-trace-error` değildir.

| ID | Çağrı | Beklenen |
|---|---|---|
| Y01 | `(parse-sbcl-trace T0 P0 :extra 1)` | `program-error` |
| Y02 | `(parse-sbcl-trace T0 P0 :extra)` | `program-error` (19 keyword argümanı) |
| Y03 | `(parse-sbcl-trace T0 P0 :allow-other-keys t :extra 1)` | E01 envelope'u |
| Y04 | `(parse-sbcl-trace T0 P0 :allow-other-keys nil :extra 1)` | `program-error` |
| Y05 | `(parse-sbcl-trace T0 P0 :run-id "")` | E01 envelope'u; en soldaki `:run-id` kullanılır |
| Y06 | `(parse-sbcl-trace T0)` | `(:missing-provenance :run-id nil)` |

### 4.3 Dönüş değeri

Başarıda tek değer döner: §11'deki fresh envelope. `octets` ve caller
değerleri değiştirilmez. Çıktı input ile veya önceki çağrılarla hiçbir
mutable yapı (cons, vector, string) paylaşmaz. `:format` string'i ve
`:asserted` string'leri de her çağrıda fresh kopyadır.

### 4.4 Condition

`sbcl-trace-error`, `error`'ün alt sınıfıdır.

| Reader | Değer |
|---|---|
| `sbcl-trace-error-code` | §6.1'deki sekiz keyword'den biri |
| `sbcl-trace-error-field` | `:missing-provenance`, `:invalid-provenance` ve `:unsupported-producer` için §5 anahtar keyword'ü; diğer kodlarda `nil` |
| `sbcl-trace-error-octet-offset` | `:trace-not-utf8` için tamsayı; diğer kodlarda `nil` |

Kapalı kod kümesi exact sekizdir: `:invalid-octets`,
`:missing-provenance`, `:invalid-provenance`, `:unsupported-producer`,
`:empty-trace`, `:trace-too-large`, `:trace-not-utf8`, `:too-many-pages`.

### 4.5 Saf bellek-içi ayrıştırma

v1 yalnız saf bellek-içi ayrıştırmadır. Dosya, stream, ağ, subprocess,
global state veya SBCL-private sembol yoktur. Yeni dış dependency yoktur;
S3 `:depends-on`'u exact dondurur.

## 5. Provenance ve üretici matrisi

Alanlar şu sabit sıradadır. Her biri caller **beyanıdır**; adapter
doğrulayamadığı olguyu hesaplanmış gibi göstermez. Bu tabloda “string”
`stringp` demektir (A2 §4).

| Anahtar | Gramer |
|---|---|
| `:run-id` | string; strict UTF-8 encode edilebilir; 1–256 byte (core `id-p` ile aynı anlam) |
| `:profile` | `:correctness` veya `:measurement` |
| `:source-sha256` | string; uzunluk exact 64; her karakter `0123456789abcdef` |
| `:implementation` | string |
| `:implementation-version` | string |
| `:machine` | string |
| `:software` | string |
| `:compile-warnings-p` | exact `t` veya `nil` |
| `:compile-failure-p` | exact `t` veya `nil` |

- **Üretici matrisi** v1'de tek satırdır ve S1 receipt'lerinden alınmıştır:
  `"SBCL"`, `"2.6.3"`, `"X86-64"`, `"Linux"` (`string=`). Dört alanın
  string grameri geçerli olup değer farklıysa sonuç
  `:unsupported-producer`dır.
- `:compile-failure-p t` veya `:compile-warnings-p t` reddedilmez.
  Envelope'a aynen yazılır ve yapısal sonucu etkilemez; S-0015 §5.1 gereği
  gizlenmez (V04).

## 6. Kapı algoritması ve hata örnekleri

### 6.1 K1–K7 (A1 §2.1)

```text
K1  octets (vector (unsigned-byte 8)) değil            → invalid-octets
K2  f ∈ (:run-id :profile :source-sha256 :implementation
         :implementation-version :machine :software
         :compile-warnings-p :compile-failure-p), bu sırayla:
      f verilmemiş                                      → missing-provenance, field f
      f verilmiş ama §5 grameri dışında                 → invalid-provenance, field f
K3  f ∈ (:implementation :implementation-version :machine :software),
    bu sırayla: (string/= değer matris(f))               → unsupported-producer, field f
K4  n = (length octets) = 0                             → empty-trace
K5  n > 4194304                                         → trace-too-large
K6  ilk kusurlu UTF-8 dizisi (§6.3)                     → trace-not-utf8, octet-offset
K7  (count 12 octets) + 1 > 4096                        → too-many-pages
```

- İlk tutan satır tek condition üretir ve algoritma durur.
- Her K2 alanında “verilmemiş” denetimi gramer denetiminden önce gelir.
- K2, dokuz alanın tamamını bitirmeden K3 başlamaz. Bu yüzden sonraki bir
  alandaki gramer kusuru, önceki bir alandaki desteklenmeyen değerden önce
  gelir (C5).
- Diğer kodlarda `field` ve `octet-offset` `nil`dir.

### 6.2 Octet görünümü (A2 §6)

Uzunluk `length`'tir; fill-pointer'a uyulur. K4–K7, SHA-256, page'ler ve
envelope yalnız `(subseq octets 0 (length octets))` octet'lerine bakar
(X27, V05).

### 6.3 Strict UTF-8 (S-0016 §5.1)

Byte'lar soldan sağa taranır. Unicode Table 3-7'deki iyi biçimli diziler
kabul edilir:

| Uzunluk | Byte'lar |
|---|---|
| 1 | `00–7F` |
| 2 | `C2–DF` `80–BF` |
| 3 | `E0` `A0–BF` `80–BF`; `E1–EC` `80–BF` `80–BF`; `ED` `80–9F` `80–BF`; `EE–EF` `80–BF` `80–BF` |
| 4 | `F0` `90–BF` `80–BF` `80–BF`; `F1–F3` `80–BF` ×3; `F4` `80–8F` `80–BF` `80–BF` |

- Başka her dizi kusurludur: overlong, surrogate, U+10FFFF üstü, yalnız
  devam byte'ı, geçersiz lead, sonda kesik dizi.
- Offset, kusurun bulunduğu dizinin lead byte'ının offset'idir. Lead
  byte'ın kendisi geçersizse offset o byte'tır.
- BOM özel kural değildir: geçerli UTF-8'dir ve page 0'ı boş olmaktan
  çıkarır (E05).
- 0x0C hiçbir çok-byte'lı UTF-8 dizisinin içinde bulunamaz.

### 6.4 Çakışmalar (A1 §2.2–§2.3)

Çakışma, aynı girdinin iki farklı kapı predicate'ini birlikte ihlal
etmesidir. Gerçekleştirilebilir çakışmaların kapalı listesi:

| ID | `octets` | Anahtar argümanları | İhlal edilen predicate'ler (üretici hesabı) | Beklenen |
|---|---|---|---|---|
| C1 | `"abc"` | `P0[−:run-id]` | K1, K2-missing(:run-id) | `(:invalid-octets nil nil)` |
| C2 | `'(1 2)` | `P0[:implementation-version "2.6.4"]` | K1, K3(:implementation-version) | `(:invalid-octets nil nil)` |
| C3 | `T0` | `P0[−:run-id; :profile :fast]` | K2-missing(:run-id), K2-invalid(:profile) | `(:missing-provenance :run-id nil)` |
| C4 | `T0` | `P0[−:compile-failure-p; :run-id ""]` | K2-invalid(:run-id), K2-missing(:compile-failure-p) | `(:invalid-provenance :run-id nil)` |
| C5 | `T0` | `P0[:implementation-version "2.6.4"; :compile-failure-p :yes]` | K2-invalid(:compile-failure-p), K3(:implementation-version) | `(:invalid-provenance :compile-failure-p nil)` |
| C6 | `T0` | `P0[:implementation "CCL"; :machine "ARM64"]` | K3(:implementation), K3(:machine) | `(:unsupported-producer :implementation nil)` |
| C7 | `(make-array 0 :element-type '(unsigned-byte 8))` | `P0[−:run-id]` | K2-missing(:run-id), K4 | `(:missing-provenance :run-id nil)` |
| C8 | `(make-array 0 :element-type '(unsigned-byte 8))` | `P0[:software "Darwin"]` | K3(:software), K4 | `(:unsupported-producer :software nil)` |
| C9 | `b"\xff" * 4194305` | `P0` | K5, K6 | `(:trace-too-large nil nil)` |
| C10 | `b"\x0c" * 4194305` | `P0` | K5, K7 | `(:trace-too-large nil nil)` |
| C11 | `b"\x0c" * 4096 + b"\xff"` | `P0` | K6, K7 | `(:trace-not-utf8 nil 4096)` |

“İhlal edilen predicate'ler” sütunu, I-0015 üreticisinin her predicate'i
ayrı değerlendirmesiyle hesaplanmıştır. Her satırda tam iki predicate
ihlal edilir.

**Gerçekleştirilemez çiftler** (örnek yoktur):

- K4 + K5: uzunluk hem 0 hem > 4.194.304 olamaz.
- K4 + K6: boş girdide dizi yoktur.
- K4 + K7: sıfır `0C` tek page verir.
- K1 + K4…K7: içerik predicate'leri yalnız octet vektöründe tanımlıdır.
- Aynı alanda missing + invalid: alan ya verilmiştir ya verilmemiştir.
- Aynı alanda K2 invalid + K3: K3 geçerli grameri önkoşul alır.

K2 ile K3'ün K5–K7 ile birleşimleri C7–C8 ile aynı sınıftadır. Üç veya daha
fazla kusurun birleşimi algoritmayla belirlenir. Aynı trace'te birden çok
anomali bulunması çakışma değildir; §10.3 sırasıyla listelenir.

### 6.5 Tek kapı örnekleri

Her satırda üretici hesabıyla tek predicate ihlal edilir:

| ID | `octets` | Anahtar argümanları | Beklenen `(code field octet-offset)` | Not |
|---|---|---|---|---|
| X01 | `"abc"` | `P0` | `(:invalid-octets nil nil)` | string octet vektörü değildir |
| X02 | `'(1 2)` | `P0` | `(:invalid-octets nil nil)` | liste |
| X03 | `(vector 1 2)` | `P0` | `(:invalid-octets nil nil)` | element tipi T olan vektör |
| X04 | `T0` | `P0[−:run-id]` | `(:missing-provenance :run-id nil)` | ilk alan verilmemiş |
| X05 | `T0` | `P0[−:compile-failure-p]` | `(:missing-provenance :compile-failure-p nil)` | son alan verilmemiş |
| X06 | `T0` | `P0[:run-id ""]` | `(:invalid-provenance :run-id nil)` | 0 byte |
| X07 | `T0` | `P0[:run-id (make-string 257 :initial-element #\a)]` | `(:invalid-provenance :run-id nil)` | 257 byte |
| X08 | `T0` | `P0[:run-id (make-string 129 :initial-element (code-char #xE9))]` | `(:invalid-provenance :run-id nil)` | 129 karakter, 258 UTF-8 byte |
| X09 | `T0` | `P0[:run-id (string (code-char #xD800))]` | `(:invalid-provenance :run-id nil)` | UTF-8'e kodlanamaz (core `non-utf8-string-is-invalid` emsali) |
| X10 | `T0` | `P0[:run-id 'abc]` | `(:invalid-provenance :run-id nil)` | string değil |
| X11 | `T0` | `P0[:profile :fast]` | `(:invalid-provenance :profile nil)` | küme dışı keyword |
| X12 | `T0` | `P0[:profile "correctness"]` | `(:invalid-provenance :profile nil)` | string, keyword değil |
| X13 | `T0` | `P0[:source-sha256 "9D0667A221D8D4CAA175486C913608C6EA983FD0D413D575750ED91C68C783AF"]` | `(:invalid-provenance :source-sha256 nil)` | büyük harf hex |
| X14 | `T0` | `P0[:source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783a"]` | `(:invalid-provenance :source-sha256 nil)` | 63 karakter |
| X15 | `T0` | `P0[:source-sha256 (make-array 64 :initial-element #\a)]` | `(:invalid-provenance :source-sha256 nil)` | string olmayan 64 elemanlı vektör (A2 §4) |
| X16 | `T0` | `P0[:implementation :sbcl]` | `(:invalid-provenance :implementation nil)` | keyword, string değil |
| X17 | `T0` | `P0[:implementation-version 263]` | `(:invalid-provenance :implementation-version nil)` | tamsayı |
| X18 | `T0` | `P0[:machine nil]` | `(:invalid-provenance :machine nil)` | nil string değil |
| X19 | `T0` | `P0[:software 'linux]` | `(:invalid-provenance :software nil)` | sembol |
| X20 | `T0` | `P0[:compile-warnings-p :yes]` | `(:invalid-provenance :compile-warnings-p nil)` | t/nil değil |
| X21 | `T0` | `P0[:compile-failure-p 1]` | `(:invalid-provenance :compile-failure-p nil)` | t/nil değil |
| X22 | `T0` | `P0[:implementation "sbcl"]` | `(:unsupported-producer :implementation nil)` | `string=` büyük/küçük harf duyarlı |
| X23 | `T0` | `P0[:implementation-version ""]` | `(:unsupported-producer :implementation-version nil)` | boş string gramere uyar, matrise uymaz |
| X24 | `T0` | `P0[:machine "ARM64"]` | `(:unsupported-producer :machine nil)` |  |
| X25 | `T0` | `P0[:software "Darwin"]` | `(:unsupported-producer :software nil)` |  |
| X26 | `(make-array 0 :element-type '(unsigned-byte 8))` | `P0` | `(:empty-trace nil nil)` |  |
| X27 | `(make-array 4 :element-type '(unsigned-byte 8) :initial-element 255 :fill-pointer 0)` | `P0` | `(:empty-trace nil nil)` | fill-pointer 0; aktif öğe yok (A2 §6) |
| X28 | `b"\x0c" + b"a" * 4194303 + b"\n"` | `P0` | `(:trace-too-large nil nil)` | 4.194.305 byte |
| X29 | `b"\x0cA\xc0\x80\n"` | `P0` | `(:trace-not-utf8 nil 2)` | overlong |
| X30 | `b"\x0c" * 4096` | `P0` | `(:too-many-pages nil nil)` | 4.096 × 0C = 4.097 page |

Geçerli sınır ve görünüm örnekleri:

| ID | `octets` | Anahtar argümanları | Beklenen | Not |
|---|---|---|---|---|
| V01 | `T0` | `P0[:run-id (make-string 256 :initial-element #\a)]` | E01 envelope'u; yalnız `:asserted` içindeki `:run-id` caller değeridir | 256 byte `:run-id` geçerlidir |
| V02 | `T0` | `P0[:run-id (make-string 128 :initial-element (code-char #xE9))]` | E01 envelope'u; yalnız `:asserted` içindeki `:run-id` caller değeridir | 128 karakter, 256 UTF-8 byte |
| V03 | `T0` | `P0[:profile :measurement]` | E01 envelope'u; yalnız `:asserted` içindeki `:profile` caller değeridir | ikinci profil |
| V04 | `T0` | `P0[:compile-warnings-p t; :compile-failure-p t]` | E01 envelope'u; yalnız `:asserted` içindeki `:compile-warnings-p`, `:compile-failure-p` caller değeridir | bayraklar reddedilmez, aynen yazılır (S-0016 §4.3) |
| V05 | `(make-array 174 :element-type '(unsigned-byte 8) :fill-pointer 172 :initial-contents (concatenate 'list T0 '(255 255)))` | `P0` | E01 envelope'unun tamamı | fill-pointer'ın ötesindeki `FF FF` görünmez (A2 §6) |

### 6.6 UTF-8 vektörleri

Her `V` iki biçimde verilir: tek başına ve `b"\x0cA"` önekiyle. Önekli
biçimde page 0 boş, kusurun offset'i 2'dir. “Zorunlu” satırlar S-0016
§10.1(d) listesidir; “ek” satırlar Table 3-7 sınırlarını tamamlar.

| Vektör | Durum | `V` tek başına | `b"\x0cA"` + `V` |
|---|---|---|---|
| `C0 80` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `E0 80 80` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `ED A0 80` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `F4 90 80 80` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `F5` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `80` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `E2 82` | zorunlu | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `F0 9F 98 80` | zorunlu, geçerli | U₀(V) | U(V) |
| `C1 BF` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `E0 9F BF` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `ED BF BF` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `F0 8F BF BF` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `F4 8F BF` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `E2 82 41` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `FE` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `FF` | ek | `(:trace-not-utf8 nil 0)` | `(:trace-not-utf8 nil 2)` |
| `C2 80` | ek, geçerli | U₀(V) | U(V) |
| `DF BF` | ek, geçerli | U₀(V) | U(V) |
| `E0 A0 80` | ek, geçerli | U₀(V) | U(V) |
| `ED 9F BF` | ek, geçerli | U₀(V) | U(V) |
| `EE 80 80` | ek, geçerli | U₀(V) | U(V) |
| `EF BF BF` | ek, geçerli | U₀(V) | U(V) |
| `F0 90 80 80` | ek, geçerli | U₀(V) | U(V) |
| `F4 8F BF BF` | ek, geçerli | U₀(V) | U(V) |

Geçerli vektörlerin sonucu şu iki şablondan biridir. `k = (length V)`dir;
`:asserted` P0'ın değerleridir (E01 ile aynı).

- **U(V)** — girdi `b"\x0cA" + V`:
  - `:trace-octets` `2 + k`; `:structure :irregular`; `:groups #()`;
  - page 0:
    `(:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" :kind :empty)`;
    dört heading/ad/adres alanı `:not-applicable`;
  - page 1:
    `(:index 1 :octet-offset 1 :octet-length 1+k :sha256 H1 :kind :unknown :heading-octet-offset 1 :heading-octet-length 1+k)`;
    ad ve adres `:not-applicable`;
  - `:trace-sha256` ve H1 aşağıdaki U(V) tablosundadır;
  - `:anomalies`: `(:code :unknown-section :page-index 1)`,
    `(:code :missing-final-newline :page-index :not-applicable)`.
- **U₀(V)** — girdi yalnız `V`:
  - `:trace-octets` `k`; `:structure :irregular`; `:groups #()`;
  - tek page:
    `(:index 0 :octet-offset 0 :octet-length k :sha256 H0 :kind :unknown :heading-octet-offset 0 :heading-octet-length k)`;
    ad ve adres `:not-applicable`; `H0` = `:trace-sha256`; değer U₀(V)
    tablosundadır;
  - `:anomalies`: `(:code :leading-text :page-index 0)`,
    `(:code :unknown-section :page-index 0)`,
    `(:code :missing-final-newline :page-index :not-applicable)`.

U(V) değerleri:

| Vektör | `:trace-octets` | `:trace-sha256` | page 1 `:sha256` |
|---|---|---|---|
| `F0 9F 98 80` | 6 | `457a597b31cb9f75c89a4a44e5a03bf146565e99810107a0ad56344665cdb629` | `3c94a0388b52318853918f13698b0677f047c0f298aba9732f8f3f637f652084` |
| `C2 80` | 4 | `c724602625b6c7861306aa7e46a7f20b2108a8ffc0aef5da1c77e948bdad7716` | `7f01699f5f94d1d245fc13a1bc1153a228ca456d11ffde38e88f430741bc0bbe` |
| `DF BF` | 4 | `2c0651dca16c016d3e6e1834a03211d05ea0c3e4cbebd6a0f7b57b213665b1ee` | `0f298eb4c6e8eaa95f24ba6548d5f482330867814453880770970a5399bcff95` |
| `E0 A0 80` | 5 | `029ce37055c9c7fb4da52910d57e5c6ee445649477e7e7b941120f577c826ec6` | `a05cf35a4207d9b2d541e9f3a3b2202688f198ac8ee7787d7cacb872d73ae120` |
| `ED 9F BF` | 5 | `0bbfa402002500c84e0e6cabb6d22fe0f390f577c29e6f55e3be4d03db5c1d0d` | `a588071674ebf4dfcb5208c64c26968b04ca661015f7e49dc01f39264b5a0884` |
| `EE 80 80` | 5 | `ef7d0aef81158e9e3feec56fdd659a9abd335e93b8cf41c755c93f0b389c4a56` | `0ca28ec7a91c52273341e4b8fb7395a5634d6a8fc65532d6126950b537684d5a` |
| `EF BF BF` | 5 | `47f02568f0ff1033ea34cf992491bb18c2dc301c708eff357a00b5955ef9df70` | `f7406ce17f484c4270839537ea27ac32e3610276bbce9bb0fe67cd835d05ca61` |
| `F0 90 80 80` | 6 | `248dca11c48f891244758a9c42f2b62e420eb64bac7a154b119e0bb3fe56d7f8` | `feb95c4f39b42750b061f81d65caee209bcb1dcf2a645979186fd1134a0d2292` |
| `F4 8F BF BF` | 6 | `57452436ba90640632387b3273a0252469cf93034ccf18288ad81cb69214519c` | `f4921cc09777fc22684f72c6eb749c8539927c05021a70b92b2a359c8f5d45c8` |

U₀(V) değerleri:

| Vektör | `:trace-octets` | `:trace-sha256` |
|---|---|---|
| `F0 9F 98 80` | 4 | `f0443a342c5ef54783a111b51ba56c938e474c32324d90c3a60c9c8e3a37e2d9` |
| `C2 80` | 2 | `ea0add9a514e94de9abd0ba721eed15b15aa0b3a0f09ebee5e54a9dfae943153` |
| `DF BF` | 2 | `c57c6175c9087b0c1f7f849c840c8d1ab5b0c32163ffac03fb9f1913f222516d` |
| `E0 A0 80` | 3 | `a36ae1af6063cc9281d4010e979a1e3fd3d9ee3e804b7093d2b00f6ee6388bec` |
| `ED 9F BF` | 3 | `4ebbb7b74dcc9b0b81efbbcf4991f2c57244312fc919377648906b6ea93f7c81` |
| `EE 80 80` | 3 | `d3bff2f46df9d97c71c9e1e2b066cfaa50b64c37ac41e9e2ec77bf49ccc79a8b` |
| `EF BF BF` | 3 | `2c34e62119d9c5fc3aa11640bd7945d6bf309acc6e99d8054f54ae5110e343f6` |
| `F0 90 80 80` | 4 | `31237b174ba6047a15db0d343ad9550da611b7b7bce867a23522f81a05df3eda` |
| `F4 8F BF BF` | 4 | `708b8add9f6b5b556a07b72973b10ff9a3ec30e002034ef24aa076fab4b40e50` |

## 7. Page ve heading

### 7.1 Page (S-0016 §6.1, A1 §3.3)

Raw byte'lar her 0x0C'de bölünür (`bytes.split(b"\x0c")` eşdeğeri).
Baştaki ve sondaki boş segmentler dahil her segment bir page'dir. Page
sayısı `(count 12 octets) + 1`'dir. Offset'ler o₀ = 0 ve
oₖ₊₁ = oₖ + lₖ + 1 ile verilir; sondaki boş page'in offset'i n'dir (E08).

### 7.2 Heading (S-0016 §6.2)

- Page LF (0x0A) ile satırlara bölünür.
- Baştan ve sondan SP/HT/CR (0x20, 0x09, 0x0D) kırpıldıktan sonra boş
  olmayan ilk satır heading'dir.
- `:heading-octet-offset` ile `:heading-octet-length`, kırpılmış satırın
  trace içindeki konumudur. Wrap edilmiş disassembly heading'inde bu yalnız
  ilk satırdır (E02, G1 page 8).
- Böyle satır yoksa page `:empty`dır ve heading değerleri
  `:not-applicable`dır (E09).

### 7.3 Tür (S-0016 §6.3)

Kırpılmış heading şu öneklerden biriyle başlayıp en az bir byte daha
taşıyorsa türü belirlenir; aksi halde tür `:unknown`dır (E10, E29). Bu,
S-0015-A1 §2.3 regex'inin byte eşdeğeridir.

| Önek | Tür |
|---|---|
| `;;;; component: ` | `:ir1` |
| `;;;; IR2 component: ` | `:ir2` |
| `assembly code for ` | `:assembly` |
| `Disassembly of code for ` | `:disassembly` |

`:ir1`, `:ir2`, `:assembly` ve `:disassembly` “sınıflı” türlerdir.

## 8. Ad ve adres grameri

### 8.1 Terminaller

```text
LIT  = '"' ( C | '\\' '\\' | '\\' '"' )* '"'
C    = '"' (U+0022) ve '\' (U+005C) dışındaki herhangi bir karakter
ADDR = '{' + 1–16 adet [0-9A-F] + '}>'
WS   = tek SP | LF + bir veya daha fazla SP
```

- LIT çözümü `\\` → `\` ve `\"` → `"` ile yapılır. Backslash'tan sonra başka
  bir karakter gelirse veya literal kapanmamışsa aday LIT değildir (A1 §4;
  E16–E18).
- Dayanak: SBCL `quote-string` backslash'ı yalnız `\` ve `"` önüne yazar.
- Trace strict UTF-8 olduğundan çözülmüş ad, LIT içeriğinin UTF-8
  karakterleridir (E21).

### 8.2 Tür başına kural (S-0016 §6.4, A2 §2)

| Tür | Kural |
|---|---|
| `:ir1` / `:ir2` | Kırpılmış heading'de, önekten hemen sonraki byte'tan heading sonuna kadar olan kalan, ek kırpma yapılmadan exact tek LIT'tir. |
| `:assembly` | Kırpılmış heading exact `assembly code for #<SB-C:COMPONENT :NAME` + SP + LIT + SP + ADDR'dir (SP tek 0x20). |
| `:disassembly` | Heading başlangıcından itibaren page byte'ları exact `Disassembly of code for #<SB-C:COMPONENT` WS `:NAME` WS LIT WS ADDR'dir; ardından LF gelir veya page biter. |

Bu kuralların sonuçları:

- Önekten sonra ek SP veya HT varsa `:ir1`/`:ir2` adı `:not-available`dır
  (E25, E26).
- Heading sonu kırpıldığından, LIT veya ADDR'den sonra aynı satırdaki
  SP/HT/CR `:ir1`, `:ir2` ve `:assembly` eşleşmesini bozmaz (E27; E28'de
  assembly).
- `:disassembly` ADDR'den hemen sonra LF veya page sonu ister. ADDR'den
  sonra CR veya SP gelirse disassembly adı ve adresi `:not-available`dır.
  CRLF satır sonlu bir trace'te assembly eşleşir, disassembly eşleşmez ve
  grup oluşmaz (A2 §2.3; E28).

### 8.3 Sentinel tablosu (A1 §3.3)

| `:kind` | Gramer sonucu | heading offset/uzunluk | ad | adres |
|---|---|---|---|---|
| `:empty` | — | `:not-applicable` | `:not-applicable` | `:not-applicable` |
| `:unknown` | — | tamsayı | `:not-applicable` | `:not-applicable` |
| `:ir1`, `:ir2` | eşleşti | tamsayı | string | `:not-applicable` |
| `:ir1`, `:ir2` | eşleşmedi | tamsayı | `:not-available` | `:not-applicable` |
| `:assembly`, `:disassembly` | eşleşti | tamsayı | string | string |
| `:assembly`, `:disassembly` | eşleşmedi | tamsayı | `:not-available` | `:not-available` |

Kısmi değer verilmez. `:component-name-not-available` anomalisi yalnız ad
`:not-available` olduğunda üretilir.

## 9. Gruplar (S-0016 §6.5, A1 §3.4)

`i = 1`'den başlanır ve `i` page sayısından küçükken:

- Page `i..i+3` şu koşulları sağlarsa bir grup oluşur ve `i += 4` olur:
  - dördü de mevcuttur;
  - türleri sırasıyla `:ir1, :ir2, :assembly, :disassembly`dır;
  - dört ad string'tir ve `string=`dir;
  - assembly ve disassembly adresleri `string=`dir.
- Aksi halde page `i` sınıflıysa `:ungrouped-page` anomalisi alır;
  `:empty`/`:unknown` page kendi anomalisini zaten taşır. Her iki durumda
  `i += 1` olur (E30, E33).

Ek kurallar:

- Page 0 hiçbir zaman gruplanmaz (E06).
- Grup sırası page sırasıdır.
- Adların ve adreslerin trace içinde benzersiz olduğu varsayılmaz (E32).
- Gruptaki adres yalnız aynı trace içinde assembly ile disassembly
  sayfalarını bağlayan run-özel bir tanıktır. Trace'ler arasında
  karşılaştırma anahtarı değildir (§13).

## 10. Anomaliler ve yapı

### 10.1 Kapalı anomali kodları (S-0016 §7.2)

| Kod | Koşul |
|---|---|
| `:leading-text` | page 0'ın uzunluğu > 0 |
| `:empty-page` | index > 0 olan `:empty` page |
| `:unknown-section` | `:unknown` page |
| `:component-name-not-available` | adı `:not-available` olan sınıflı page (page 0 dahil) |
| `:ungrouped-page` | §9 döngüsünde gruplanmayan sınıflı page |
| `:missing-final-newline` | son byte LF değil; `:page-index` `:not-applicable` |

### 10.2 Page 0 (A2 §3)

| Kod | Page 0'a uygulanır mı? |
|---|---|
| `:leading-text` | `:octet-length` > 0 ise |
| `:empty-page` | hiçbir zaman |
| `:unknown-section` | `:kind :unknown` ise (E03, E05) |
| `:component-name-not-available` | page sınıflıysa ve ad `:not-available` ise (E07) |
| `:ungrouped-page` | hiçbir zaman; page 0 grup döngüsüne girmez (E06) |

### 10.3 Sıra

Sıra artan page index'tir. Aynı page'te kod sırası §10.1 tablosunun
sırasıdır. `:missing-final-newline` en sondadır.

### 10.4 Yapı

- `:structure`, anomali vektörü boşsa `:complete`, değilse `:irregular`dır.
- **`:complete` en az bir grup içerir.** Gerekçe:
  - anomali yoksa page 0 boştur (`:leading-text` yok);
  - n ≥ 1 olduğundan ilk byte 0x0C'dir ve en az iki page vardır;
  - index ≥ 1 olan her page sınıflıdır (`:empty-page` ve
    `:unknown-section` yok);
  - `:ungrouped-page` yoksa §9 döngüsünün her adımı bir grup kurmuştur;
  - index ≥ 1 olan en az bir page bulunduğundan en az bir adım vardır.
- `:complete` sonucu kesilmemişlik, deterministiklik, doğruluk veya
  performans iddiası değildir.

### 10.5 Atılan page yoktur

Bilinmeyen, boş veya gruplanmamış page asla atılmaz: page tablosunda kalır
ve anomaliyle işaretlenir (S-0015 §2.2). Kesik trace v1'de ancak yapısal
anomali olarak görünür; ayrıca tespit edildiği iddia edilmez.

## 11. Envelope şeması

### 11.1 Biçim (S-0016 §7.1)

Envelope, exact anahtar sırasıyla fresh bir plist'tir. Vektörler fresh
`simple-vector`dür.

```text
(:format "reverse-sbcl-trace/1" :trace-octets N :trace-sha256 H
 :asserted (:run-id … :profile … :source-sha256 … :implementation …
            :implementation-version … :machine … :software …
            :compile-warnings-p … :compile-failure-p …)
 :structure :complete|:irregular
 :pages #((:index :octet-offset :octet-length :sha256 :kind
           :heading-octet-offset :heading-octet-length
           :component-name :component-address) …)
 :groups #((:index :component-name :component-address
            :pages #(ir1 ir2 assembly disassembly)) …)
 :anomalies #((:code :page-index) …))
```

`:trace-octets`, `:trace-sha256`, `:structure`, `:pages`, `:groups` ve
`:anomalies` adapter tarafından hesaplanır; `:asserted` caller beyanıdır.
SHA-256 değerleri 64 karakter küçük hex'tir. Bütün index'ler ve octet
offset'leri 0 tabanlıdır.

### 11.2 Envelope değerleri (A1 §3.2)

| Anahtar | Değer |
|---|---|
| `:format` | fresh string `"reverse-sbcl-trace/1"` |
| `:trace-octets` | tamsayı `n = (length octets)`, 1 ≤ n ≤ 4.194.304 |
| `:trace-sha256` | n octet'in SHA-256'sı; fresh 64 karakter küçük hex string |
| `:asserted` | fresh 18 elemanlı plist; §5 anahtar sırası |
| `:structure` | `:complete` veya `:irregular` |
| `:pages` | fresh `simple-vector`; uzunluk page sayısı (1–4.096) |
| `:groups` | fresh `simple-vector`; boş olabilir |
| `:anomalies` | fresh `simple-vector`; boş olabilir |

`:asserted` değerleri:

- `:run-id` ve `:source-sha256`: caller değeriyle `string=` fresh string;
- dört üretici alanı: matris değeriyle `string=` fresh string;
- `:profile`: caller keyword'ü;
- iki bayrak: `t` veya `nil`.

Çıktıdaki her string fresh bir `(simple-array character (*))`dir.

### 11.3 Page (A1 §3.3)

| Anahtar | Değer |
|---|---|
| `:index` | page'in `:pages` içindeki konumu |
| `:octet-offset` | o₀ = 0; oₖ₊₁ = oₖ + lₖ + 1. Sondaki boş page için n'dir. |
| `:octet-length` | lₖ ≥ 0; `0C` hariç |
| `:sha256` | page byte'larının SHA-256'sı; boş page için `e3b0c442…b855` |
| `:kind` | `:empty`, `:ir1`, `:ir2`, `:assembly`, `:disassembly`, `:unknown` |
| `:heading-octet-offset` | heading'in girdideki ilk byte offset'i veya `:not-applicable` |
| `:heading-octet-length` | ≥ 1 tamsayı veya `:not-applicable` |
| `:component-name` | çözülmüş LIT (tırnaksız) string, `:not-available` veya `:not-applicable` |
| `:component-address` | 1–16 karakter `0-9A-F` string (`{`, `}`, `>` hariç), `:not-available` veya `:not-applicable` |

### 11.4 Grup (A1 §3.4)

| Anahtar | Değer |
|---|---|
| `:index` | grubun `:groups` içindeki konumu (grup sırası); page index'i değildir |
| `:component-name` | dört page adıyla `string=` fresh string |
| `:component-address` | assembly ve disassembly page adresleriyle `string=` fresh string |
| `:pages` | fresh `simple-vector`, tam 4 tamsayı: ir1, ir2, assembly ve disassembly page'lerinin `:index` değerleri bu sırayla; p ≥ 1 için `#(p p+1 p+2 p+3)` |

### 11.5 Anomali (A1 §3.5)

- `:code`: §10.1'deki altı keyword'den biri.
- `:page-index`: ilgili page'in `:index` değeri. Değer `:not-applicable`
  ise, ve yalnız bu durumda, `:code` `:missing-final-newline`dır.

### 11.6 Tazelik ve aliasing (A1 §3.6)

- Tek bir envelope içinde her cons, vector ve string, başka her konumdaki
  her nesneden farklıdır (`eq` paylaşımı yoktur). Bu kural grup
  ad/adresi ile ilgili page ad/adresi için de geçerlidir.
- Bu nesneler input octets'ten, caller string'lerinden ve önceki
  çağrıların çıktılarından da farklıdır.
- Keyword, tamsayı, `t` ve `nil` mutable nesne değildir; kurala girmez.
- Sonuç: dönen envelope'taki bir string veya vector değiştirildiğinde
  yalnız o konum değişir; diğer konumlar ve sonraki çağrılar etkilenmez.

## 12. SHA-256

SHA-256, FIPS 180-4'e göre adapter içinde saf Lisp ile hesaplanır; yeni
dependency yoktur. Vektörler (S-0016 §1.9; I-0015'te Python `hashlib` ile
yeniden hesaplandı):

| Girdi | Octet | SHA-256 |
|---|---|---|
| boş girdi | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| `abc` | 3 | `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad` |
| `abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq` | 56 | `248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1` |
| 1.000.000 × `a` | 1000000 | `cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0` |
| 55 × `a` | 55 | `9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318` |
| 56 × `a` | 56 | `b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a` |
| 64 × `a` | 64 | `ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb` |

Bu vektörlerin her biri public yoldan da gözlenebilir:

- boş girdi: her boş page'in `:sha256` değeri;
- diğerleri: girdinin kendisi trace olarak verildiğinde `:trace-sha256`
  değeri (hepsi K1–K7'yi geçer).

## 13. Normalization kararı ve karşılaştırma sınırı

1. **Normalization v1'de yoktur.** Adapter normalize edilmiş görünüm,
   token-class sayımı veya benzerlik değeri üretmez. Gerekçe S1 olgularıdır
   (R-0015 notları 1–2):
   - aynı kökteki tekrarlar raw byte-eşti;
   - farklı path uzunluğunda literal + adres normalizasyonu yerleşimi geri
     alamadı;
   - adresler kökler arasında değişti.

   S-0015-A1/A2 token sınıfları yalnız S1 kanıt aracının yöntemi olarak
   kalır.
2. **Karşılaştırma sınırı.** Envelope'taki tek eşitlik sinyali raw page ve
   trace SHA-256 eşitliğidir.
   - Farklı path, kök, profil, sürüm veya platform arasındaki eşitsizlik
     farklı derleme kanıtı değildir.
   - Eşitlik de davranışsal eşdeğerlik değildir.
   - Örnek: G1 ve G2 aynı fixture'dan iki profille üretilmiştir. Adresleri
     ve page byte'ları farklıdır; bu bir karşılaştırma sonucu değildir.

## 14. Güvenlik ve uygulama sınırları (S-0016 §9)

1. Ayrıştırma iteratiftir; girdi boyutuna bağlı özyineleme yoktur. Zaman ve
   bellek girdiyle doğrusal sınırlıdır.
2. Production kaynağında şunlar yoktur:
   - `read`/`read-from-string`, reader macro, `eval`, `compile`,
     `compile-file`, `load`;
   - `intern`, `find-symbol`, `make-symbol`;
   - `open`, `probe-file`, `run-program`, ağ;
   - `sb-impl::`/`sb-c::`/`sb-kernel::` private erişimi.

   Keyword'ler yalnız sabit kümelerdendir. S3, statik yasak dişi ve mutant
   ister.
3. Input ve caller değerleri değişmez; çıktı fresh'tir (§4.3, §11.6).

## 15. Sınır örnekleri

| ID | Girdi (`P0` ile) | Octet | Page | Beklenen |
|---|---|---|---|---|
| B1 | `b"\x0c" + b"a" * 4194302 + b"\n"` | 4.194.304 | 2 | E34 envelope'u |
| B2 | `b"\x0c" + b"a" * 4194303 + b"\n"` | 4.194.305 | 2 | `(:trace-too-large nil nil)` (X28) |
| B3 | `b"\x0c" * 4095 + b"\n"` | 4.096 | 4.096 | aşağıdaki envelope |
| B4 | `b"\x0c" * 4096` | 4.096 | 4.097 | `(:too-many-pages nil nil)` (X30) |

B3'ün envelope'u şudur:

- `:trace-octets` 4096;
- `:trace-sha256` `3bc977a4c6da58e0e5405401b4413aa75ccc4ba9a16b05e3140e8bda8771c814`;
- `:asserted` P0'ın değerleridir; `:structure :irregular`; `:groups #()`.
- `:pages` 4.096 öğedir. k = 0…4094 için öğe şudur:
  `(:index k :octet-offset k :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" :kind :empty)`;
  dört heading/ad/adres alanı `:not-applicable`dır.
- Page 4095:
  `(:index 4095 :octet-offset 4095 :octet-length 1 :sha256 "01ba4719c80b6fe911b091a7c05124b64eeece964e09c058ef8f9805daca546b" :kind :empty)`;
  dört alan yine `:not-applicable`dır.
- `:anomalies` 4.095 öğedir: k = 1…4095 için sırasıyla
  `(:code :empty-page :page-index k)`. Son byte LF'tir.

I-0015 üreticisi bu envelope'u kurallarla hesapladı ve bu tarife alan alan
eşit buldu.

## 16. Sentetik envelope örnekleri

Hepsi `P0` ile çağrılır. Anahtar argümanları her örneğin başında yazılıdır.

Kapsam eşlemesi (anomali satırları üretici tarafından envelope'lardan
hesaplanmıştır):

| Gereksinim | Örnek |
|---|---|
| `:leading-text` | E03, E04, E05, E06, E07 |
| `:empty-page` | E08, E09 |
| `:unknown-section` | E03, E05, E10, E29, E30, E34 |
| `:component-name-not-available` | E07, E12, E16, E17, E18, E22, E23, E24, E25, E26, E28 |
| `:ungrouped-page` | E06, E11, E12, E13, E14, E16, E17, E18, E22, E23, E24, E25, E26, E28, E33 |
| `:missing-final-newline` | E08, E15 |
| küçük `:complete` trace | E01 |
| wrap edilmiş disassembly heading'i | E02 |
| string olmayan ad | E12 |
| ad / adres uyuşmazlığı | E13 / E14 |
| sondaki 0x0C / baştaki metin / `:unknown` page | E08 / E03, E04 / E10 |
| A1 §4.2 LIT negatif ve pozitifleri | E16, E17, E18, E19, E20 |
| A2 §2 kalan kırpılmaz; CRLF sonucu | E25, E26, E27, E28 |
| A2 §3 page 0 tablosu | E03, E06, E07 |
| grup ordinal'i ve kayık pencere | E30, E31, E32, E33 |
| 4.194.304 byte sınırı | E34 |

#### E01 — küçük `:complete` trace (T0)

Girdi (172 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 172
 :trace-sha256 "84d7fd025a32f6b40585c23260023e4c8209d4d41d1d34465c51364e54d80a8e"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #())
```

#### E02 — wrap edilmiş disassembly heading'i (LF + 26 SP)

Girdi (198 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT\n                          :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 198
 :trace-sha256 "79c37f4dc73ffb2b6fb0bdd4dfba97a313865a2afedcffb97aeb9d69e2f5a0c5"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 87 :sha256 "f27d098a48942f3d0e854e1cf54119bc6fb587f2acbf5eb421dab2a107f22e77"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 40
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #())
```

#### E03 — baştaki metin: page 0 `:unknown` (A2 §3)

Girdi (178 octet), anahtar argümanları `P0`:

```text
b"hello\n"
+ b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 178
 :trace-sha256 "5d39588b81628dff133ef2412e9683773ae093cfb9193fb43d79a3934aa409c7"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 6 :sha256 "5891b5b522d5df086d0ff0b110fbd9d21bb4fc7163af34d08286a2e846f6be03"
           :kind :unknown :heading-octet-offset 0 :heading-octet-length 5
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 7 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 8 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 32 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 33 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 61 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 62 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 117 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 118 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #((:code :leading-text :page-index 0)
              (:code :unknown-section :page-index 0)))
```

#### E04 — baştaki yalnız-boşluk metni: page 0 `:empty`

Girdi (173 octet), anahtar argümanları `P0`:

```text
b"\n"
+ b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 173
 :trace-sha256 "cd48fd82d3393bdf04f835e32b831757abac856c4d8f693b1f17adb50ee74e07"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 1 :sha256 "01ba4719c80b6fe911b091a7c05124b64eeece964e09c058ef8f9805daca546b"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 2 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 3 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 27 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 28 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 56 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 57 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 112 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 113 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #((:code :leading-text :page-index 0)))
```

#### E05 — BOM özel kural değildir

Girdi (4 octet), anahtar argümanları `P0`:

```text
b"\xef\xbb\xbf\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 4
 :trace-sha256 "b42f2099187886def637d6aa840022266e05cb6c987a9394e708e23cd505eb46"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 4 :sha256 "b42f2099187886def637d6aa840022266e05cb6c987a9394e708e23cd505eb46"
           :kind :unknown :heading-octet-offset 0 :heading-octet-length 3
           :component-name :not-applicable :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :leading-text :page-index 0)
              (:code :unknown-section :page-index 0)))
```

#### E06 — page 0 sınıflı ve adı geçerli; page 0 gruplanmaz (A2 §3)

Girdi (167 octet), anahtar argümanları `P0`:

```text
b";;;; component: \"F\"\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 167
 :trace-sha256 "ff4fb8b95389a0acd487ac5de4b84971780448cc7ee5856de7b57d724618fb69"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 20 :sha256 "f310f6ecf3d0ea58295005de40e85541e4fd926060ad09cafc8252d7e4cc4ec1"
           :kind :ir1 :heading-octet-offset 0 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 1 :octet-offset 21 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 22 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 50 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 51 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 3 :octet-offset 106 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 107 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #()
 :anomalies #((:code :leading-text :page-index 0)
              (:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :ungrouped-page :page-index 3)))
```

#### E07 — page 0 sınıflı ve adı `:not-available` (A2 §3)

Girdi (21 octet), anahtar argümanları `P0`:

```text
b";;;; component: \"\\q\"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 21
 :trace-sha256 "916ffe9829fa5a504491950c2b5777526c2afc3b3a1bdfd2f69d50e7e1dd98a1"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 21 :sha256 "916ffe9829fa5a504491950c2b5777526c2afc3b3a1bdfd2f69d50e7e1dd98a1"
           :kind :ir1 :heading-octet-offset 0 :heading-octet-length 20
           :component-name :not-available :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :leading-text :page-index 0)
              (:code :component-name-not-available :page-index 0)))
```

#### E08 — sondaki 0x0C

Girdi (173 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 173
 :trace-sha256 "ee18936eb81f3e5266550d6ba9d8a99708dd53ecb9e3816d78cd8a88ce127c00"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "F" :component-address "1A")
          (:index 5 :octet-offset 173 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #((:code :empty-page :page-index 5)
              (:code :missing-final-newline :page-index :not-applicable)))
```

#### E09 — yalnız SP/HT/CR/LF taşıyan page

Girdi (5 octet), anahtar argümanları `P0`:

```text
b"\x0c \t\r\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 5
 :trace-sha256 "e33d38b7558c7d5635189926806a038fcf878757ce14f40fd8087d5fa5fcba47"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 4 :sha256 "bb403f616bb62f0c473c42534601e3d8fe24fa61add49f51f4cdba8bd585ce29"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :empty-page :page-index 1)))
```

#### E10 — `:unknown` page

Girdi (8 octet), anahtar argümanları `P0`:

```text
b"\x0c\nhello\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 8
 :trace-sha256 "5f43c2a0576b589e435743b7574d31c16c073a15fa642dad05a3c737781d9b9e"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 7 :sha256 "ecabf58a73a33635ac5f5c8cea671f672510c342bcf633e725433abd0676f7f3"
           :kind :unknown :heading-octet-offset 2 :heading-octet-length 5
           :component-name :not-applicable :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :unknown-section :page-index 1)))
```

#### E11 — tek başına sınıflı page: yalnız `:ungrouped-page`

Girdi (22 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 22
 :trace-sha256 "d678487b16eb919aa05c6054cf305abe06f93512e0eed6b65c841efea63662a0"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 21 :sha256 "bd700f4028466a8c5554a5cbe05364e208920d7edee12ea9ca4d4aded7b24e4c"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)))
```

#### E12 — string olmayan ad (sembol listesi basımı)

Girdi (192 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: (FLET F)\n\nx\n"
+ b"\x0c\n;;;; IR2 component: (FLET F)\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME (FLET F) {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME (FLET F) {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 192
 :trace-sha256 "c8e3efd85b153e4e8121837fa2223212a08892f4f08a822349780356e9495581"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 29 :sha256 "5c380e572f1de707d0670ae02caed6e6fb1453c4b414dd26ac7a44c01aa46337"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 24
           :component-name :not-available :component-address :not-applicable)
          (:index 2 :octet-offset 31 :octet-length 33 :sha256 "5e3c4062c65d5ec7b27a322ca85ecc8543298b276ae9966696245fcb55ba7f42"
           :kind :ir2 :heading-octet-offset 32 :heading-octet-length 28
           :component-name :not-available :component-address :not-applicable)
          (:index 3 :octet-offset 65 :octet-length 60 :sha256 "3dd76e2b79d70c7f1a2ba1e55cf1b9691ad6cf33833edc010e75771658b10ecf"
           :kind :assembly :heading-octet-offset 66 :heading-octet-length 55
           :component-name :not-available :component-address :not-available)
          (:index 4 :octet-offset 126 :octet-length 66 :sha256 "1fa8509c7b565255d16b888e33ae16eee869379f8309cfb79f39f056440efe43"
           :kind :disassembly :heading-octet-offset 127 :heading-octet-length 61
           :component-name :not-available :component-address :not-available))
 :groups #()
 :anomalies #((:code :component-name-not-available :page-index 1)
              (:code :ungrouped-page :page-index 1)
              (:code :component-name-not-available :page-index 2)
              (:code :ungrouped-page :page-index 2)
              (:code :component-name-not-available :page-index 3)
              (:code :ungrouped-page :page-index 3)
              (:code :component-name-not-available :page-index 4)
              (:code :ungrouped-page :page-index 4)))
```

#### E13 — ad uyuşmazlığı

Girdi (172 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"G\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 172
 :trace-sha256 "b23755b4cb540f5896004f5f2a8cdf5fa1c9599612c42fbbc0176467812a8de1"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "097b0b3143d8f6619199ae25bf3f800b43ea89180ac50412e57f0e79a04f9fad"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "G" :component-address "1A"))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :ungrouped-page :page-index 3)
              (:code :ungrouped-page :page-index 4)))
```

#### E14 — adres uyuşmazlığı

Girdi (172 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1B}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 172
 :trace-sha256 "fc45d3acf2d16fad9acf3f96f21d176b1b8a35c5c949d52bf5fd64c5523dd484"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "3505ee89777f8477f1b285340b747a7e407f581d678d71de3392658411549c25"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "F" :component-address "1B"))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :ungrouped-page :page-index 3)
              (:code :ungrouped-page :page-index 4)))
```

#### E15 — son LF yok; disassembly heading'i page sonunda biter

Girdi (168 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 168
 :trace-sha256 "d011ba5090351134d229caebe706b271d3e6b423171d594f2699f95a2eff592f"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 57 :sha256 "12474333108fd78eb5fe4f14a6193f2701d69bada48cee85bcaa4ac9c2db12da"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #((:code :missing-final-newline :page-index :not-applicable)))
```

#### E16 — dört page'te `"\q"` (A1 §4.2)

Girdi (176 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"\\q\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"\\q\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"\\q\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"\\q\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 176
 :trace-sha256 "0e93c111e9cbcb68f49f881f4010304ff92b541ed110f11c84c1f0851dd9d31a"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 25 :sha256 "54c3ec9a5a4e71e54a058f6ff3edff78d1802922a676f2b3330253228dc77c49"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 20
           :component-name :not-available :component-address :not-applicable)
          (:index 2 :octet-offset 27 :octet-length 29 :sha256 "a9e3d43793fa1c8d51ad4a4e76c3baafb64f274f6ba74f714cf2c4161ac745ac"
           :kind :ir2 :heading-octet-offset 28 :heading-octet-length 24
           :component-name :not-available :component-address :not-applicable)
          (:index 3 :octet-offset 57 :octet-length 56 :sha256 "66934304cd47ed86d9f0e8e60c49788052314f2bc32eb18292582acc67fdba9e"
           :kind :assembly :heading-octet-offset 58 :heading-octet-length 51
           :component-name :not-available :component-address :not-available)
          (:index 4 :octet-offset 114 :octet-length 62 :sha256 "0ae635cdfe0dd9758fdd6e2d2f845e60ee2a8a014d0b5c340c97302ebbc54081"
           :kind :disassembly :heading-octet-offset 115 :heading-octet-length 57
           :component-name :not-available :component-address :not-available))
 :groups #()
 :anomalies #((:code :component-name-not-available :page-index 1)
              (:code :ungrouped-page :page-index 1)
              (:code :component-name-not-available :page-index 2)
              (:code :ungrouped-page :page-index 2)
              (:code :component-name-not-available :page-index 3)
              (:code :ungrouped-page :page-index 3)
              (:code :component-name-not-available :page-index 4)
              (:code :ungrouped-page :page-index 4)))
```

#### E17 — tek `"\q"` IR1 heading'i (A1 §4.2)

Girdi (23 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"\\q\"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 23
 :trace-sha256 "6878bd4e5e85e497b13da33de4884ce2429c2f978d081b84a4f1be8f92db5aa4"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 22 :sha256 "859b8bd590e9d125bf3c3ec3f31e894a22da4a3c61435abb88beb924a5a19665"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 20
           :component-name :not-available :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :component-name-not-available :page-index 1)
              (:code :ungrouped-page :page-index 1)))
```

#### E18 — kapanmamış `"abc\"` (A1 §4.2)

Girdi (25 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"abc\\\"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 25
 :trace-sha256 "2de91cce1325d7ceac067daaafc9662f892965bcadc7d1a8d167d28b166cb426"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "476543ca93240af29984214e1e4a1fec9ce511635ab5c3d2d0fcfca6669f9d3f"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 22
           :component-name :not-available :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :component-name-not-available :page-index 1)
              (:code :ungrouped-page :page-index 1)))
```

#### E19 — kaçış pozitifi `"a\\b"` → `a\b` (A1 §4.2)

Girdi (184 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"a\\\\b\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"a\\\\b\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"a\\\\b\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"a\\\\b\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 184
 :trace-sha256 "260b8347dcd1098b4be7ed7ca2feba2647c2fc8723ff60e04670a201e3282840"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 27 :sha256 "bcf7f7dc997cd66be2a5c4e964da3d1b7e32892f1ef4fb438aa182aa23d14250"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 22
           :component-name "a\\b" :component-address :not-applicable)
          (:index 2 :octet-offset 29 :octet-length 31 :sha256 "4649f173b3adf3d6eb341b022c4ce38ce2e1c893d77cd030a3a531e495c50e56"
           :kind :ir2 :heading-octet-offset 30 :heading-octet-length 26
           :component-name "a\\b" :component-address :not-applicable)
          (:index 3 :octet-offset 61 :octet-length 58 :sha256 "e36fa1e58d3a99676c126458ccaa1ccb2f3a98896489a191b6af667913ab6c40"
           :kind :assembly :heading-octet-offset 62 :heading-octet-length 53
           :component-name "a\\b" :component-address "1A")
          (:index 4 :octet-offset 120 :octet-length 64 :sha256 "3f80776b54fbf94f9d36c0f73ab0506f8ac1ef6d5ac3147d2cc42d7eb7b53dff"
           :kind :disassembly :heading-octet-offset 121 :heading-octet-length 59
           :component-name "a\\b" :component-address "1A"))
 :groups #((:index 0 :component-name "a\\b" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #())
```

#### E20 — kaçış pozitifi `"a\"b"` → `a"b` (A1 §4.2)

Girdi (184 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"a\\\"b\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"a\\\"b\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"a\\\"b\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"a\\\"b\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 184
 :trace-sha256 "1b9dd0591b04afdd2c399f3ecc636bd78a64a915e933b2f3ccf0f78f319ea539"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 27 :sha256 "ed04dc172f89a0e29931ca06bc64796361f9a2f96de68082f6d24f0f3617f030"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 22
           :component-name "a\"b" :component-address :not-applicable)
          (:index 2 :octet-offset 29 :octet-length 31 :sha256 "2c74deed0931df3af44886b01ca5f530c6e79a72671eb66a931a2be496a2b4a9"
           :kind :ir2 :heading-octet-offset 30 :heading-octet-length 26
           :component-name "a\"b" :component-address :not-applicable)
          (:index 3 :octet-offset 61 :octet-length 58 :sha256 "cc622c9025f85b74341dc3a07041dd113bf359bb56557894efcb3d9d58212f77"
           :kind :assembly :heading-octet-offset 62 :heading-octet-length 53
           :component-name "a\"b" :component-address "1A")
          (:index 4 :octet-offset 120 :octet-length 64 :sha256 "5f286558109d2bb61a3e737b437f437e719bef33b81051582c702dd0e74d7ddf"
           :kind :disassembly :heading-octet-offset 121 :heading-octet-length 59
           :component-name "a\"b" :component-address "1A"))
 :groups #((:index 0 :component-name "a\"b" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #())
```

#### E21 — ASCII olmayan ad

Girdi (176 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"\xc3\x96\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"\xc3\x96\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"\xc3\x96\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"\xc3\x96\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 176
 :trace-sha256 "644593233b8084f70c504081f7e64f3351182240de5ba84a034406f11a8cde5a"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 25 :sha256 "f7a4c7593d55e34a3110dbc6e5b26df4e001ae2f7aaa7d357d749487c581efb2"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 20
           :component-name "Ö" :component-address :not-applicable)
          (:index 2 :octet-offset 27 :octet-length 29 :sha256 "9f0b0a92c2954e04913e57aaf51805e1778fd2db7030a8d5a0e1f042fe3a4d6c"
           :kind :ir2 :heading-octet-offset 28 :heading-octet-length 24
           :component-name "Ö" :component-address :not-applicable)
          (:index 3 :octet-offset 57 :octet-length 56 :sha256 "4e24128ed45629b79f64a887c5689a58fee6d8d16feb343b2cc061d05630c6f5"
           :kind :assembly :heading-octet-offset 58 :heading-octet-length 51
           :component-name "Ö" :component-address "1A")
          (:index 4 :octet-offset 114 :octet-length 62 :sha256 "a548f4ba6d45f3620dfb799f5a49770ece9739821077a006fa1547d2ea5d6032"
           :kind :disassembly :heading-octet-offset 115 :heading-octet-length 57
           :component-name "Ö" :component-address "1A"))
 :groups #((:index 0 :component-name "Ö" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #())
```

#### E22 — küçük harfli adres

Girdi (172 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1a}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1a}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 172
 :trace-sha256 "68af4f1e5d8649609d9a98bcff3a7756cce7fb435518b94e724a72113c97d74c"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "a4e83fd3e77510cb05935089f1490ac76660177915dbc25b32bca2bc9de3f594"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name :not-available :component-address :not-available)
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "c7893576702e8a0a81743d6c29b98eb84b920ba6f1087ebb45219e2626cfe3cb"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name :not-available :component-address :not-available))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :component-name-not-available :page-index 3)
              (:code :ungrouped-page :page-index 3)
              (:code :component-name-not-available :page-index 4)
              (:code :ungrouped-page :page-index 4)))
```

#### E23 — 17 haneli adres

Girdi (202 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {11111111111111111}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {11111111111111111}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 202
 :trace-sha256 "6a06175b0e6cd93ee57069ba3d3ed73714d9fedc09aae89b671f8f6a936cf3f6"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 70 :sha256 "0d768aa8aa1b783ead56003dfba39530861f532aaab40f36d196c898b2000cea"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 65
           :component-name :not-available :component-address :not-available)
          (:index 4 :octet-offset 126 :octet-length 76 :sha256 "c0cfb53002c5a8954a8d6a2e1cfdf9c8958660ad2e1174c7244fe236129e07d5"
           :kind :disassembly :heading-octet-offset 127 :heading-octet-length 71
           :component-name :not-available :component-address :not-available))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :component-name-not-available :page-index 3)
              (:code :ungrouped-page :page-index 3)
              (:code :component-name-not-available :page-index 4)
              (:code :ungrouped-page :page-index 4)))
```

#### E24 — WS içinde HT

Girdi (172 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT\t:NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 172
 :trace-sha256 "412329d39d33e705b7b9ef99aeea3c3fe63f4dcd22cef892d8873cd98b3fb7f3"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "0e6aebeb8a88cf84dbee862dabba7d31ee195ea48fa54f35d0e052b413018ed3"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name :not-available :component-address :not-available))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :ungrouped-page :page-index 3)
              (:code :component-name-not-available :page-index 4)
              (:code :ungrouped-page :page-index 4)))
```

#### E25 — önekten sonra iki SP (A2 §2)

Girdi (23 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component:  \"F\"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 23
 :trace-sha256 "a84978b2ca5741fc60448b6f895c9b60954b4398953ec61494ebad1fa451038d"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 22 :sha256 "ab77021208d1af156bd44f1975325c9e9904550579c49efff665ba26105e8065"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 20
           :component-name :not-available :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :component-name-not-available :page-index 1)
              (:code :ungrouped-page :page-index 1)))
```

#### E26 — IR2 öneki + HT (A2 §2)

Girdi (27 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; IR2 component: \t\"F\"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 27
 :trace-sha256 "3823bdc5420abbdcd56a692add19306f1d6c652662ebcdf74b76d0b6c47b2638"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 26 :sha256 "62e393a51b0c21a1048b34dda66bdb90a8774c87782fb1bb235da1b8c23d702b"
           :kind :ir2 :heading-octet-offset 2 :heading-octet-length 24
           :component-name :not-available :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :component-name-not-available :page-index 1)
              (:code :ungrouped-page :page-index 1)))
```

#### E27 — LIT'ten sonra iki SP (A2 §2)

Girdi (174 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"  \n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 174
 :trace-sha256 "c264dba3ec1cb2fc7a8fc51bf2c28ad3a6f1ed0a23f91de5dec7fb4b62525d6b"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 26 :sha256 "79c9dc52923d38d4e846d757eb0d9e6193290df3fbff47b159473b2e262a1923"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 28 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 29 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 57 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 58 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 113 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 114 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4)))
 :anomalies #())
```

#### E28 — CRLF satır sonları (A2 §2.3)

Girdi (188 octet), anahtar argümanları `P0`:

```text
b"\x0c\r\n;;;; component: \"F\"\r\n\r\nx\r\n"
+ b"\x0c\r\n;;;; IR2 component: \"F\"\r\n\r\nx\r\n"
+ b"\x0c\r\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\r\n\r\nx\r\n"
+ b"\x0c\r\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\r\n\r\nx\r\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 188
 :trace-sha256 "0cc448daeac1e8e17d3519c2f39d14f4b53ab0f4dd417b1da1865710fe6dee33"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 28 :sha256 "c2b10860cbce9b0ca95082ff283234a7377003bf29ccfa33b51bddc810a57f02"
           :kind :ir1 :heading-octet-offset 3 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 30 :octet-length 32 :sha256 "8361d4c918c9d9cfab99803c41ec0b1866e644fd22f07093ba53f21bcd668b50"
           :kind :ir2 :heading-octet-offset 32 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 63 :octet-length 59 :sha256 "01b5f2e0ff4b76ca36f44c13b35031d2d35e9d4877040a278be2df8f60ea8cec"
           :kind :assembly :heading-octet-offset 65 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 123 :octet-length 65 :sha256 "25e8825c2270915a9f73e7b9bcaeda98d09d13adda396966f941e4b96a0bb0a4"
           :kind :disassembly :heading-octet-offset 125 :heading-octet-length 56
           :component-name :not-available :component-address :not-available))
 :groups #()
 :anomalies #((:code :ungrouped-page :page-index 1)
              (:code :ungrouped-page :page-index 2)
              (:code :ungrouped-page :page-index 3)
              (:code :component-name-not-available :page-index 4)
              (:code :ungrouped-page :page-index 4)))
```

#### E29 — önek tam, ek byte yok: `:unknown`

Girdi (21 octet), anahtar argümanları `P0`:

```text
b"\x0c\nassembly code for \n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 21
 :trace-sha256 "a942b459409aa05cd38c66b27b7744ccfba566f2af4e2506b393f9c50aa636cb"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 20 :sha256 "3f02965098bb62f5d0bc2d6e7b80c3eafb0dc0298f12f0d471fb59dc061a13e5"
           :kind :unknown :heading-octet-offset 2 :heading-octet-length 17
           :component-name :not-applicable :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :unknown-section :page-index 1)))
```

#### E30 — grup page 2'den başlar

Girdi (180 octet), anahtar argümanları `P0`:

```text
b"\x0c\nhello\n"
+ b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 180
 :trace-sha256 "5b4a6a4d0add3aa700b293088da9c39b30dc719278ceeedfdf6bd5ddc438a684"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 7 :sha256 "ecabf58a73a33635ac5f5c8cea671f672510c342bcf633e725433abd0676f7f3"
           :kind :unknown :heading-octet-offset 2 :heading-octet-length 5
           :component-name :not-applicable :component-address :not-applicable)
          (:index 2 :octet-offset 9 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 10 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 34 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 35 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 4 :octet-offset 63 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 64 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 5 :octet-offset 119 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 120 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(2 3 4 5)))
 :anomalies #((:code :unknown-section :page-index 1)))
```

#### E31 — iki grup

Girdi (344 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\n;;;; component: \"G\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"G\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"G\" {2B}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"G\" {2B}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 344
 :trace-sha256 "6b09fa10323054a72c6be069e7998f4aa2250cff8c39f86bb82e2545707baeac"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "F" :component-address "1A")
          (:index 5 :octet-offset 173 :octet-length 24 :sha256 "9646d9a3efdb5d6db0db869c9d0e8e9e65f13545a60a5516a448886f4a30eb06"
           :kind :ir1 :heading-octet-offset 174 :heading-octet-length 19
           :component-name "G" :component-address :not-applicable)
          (:index 6 :octet-offset 198 :octet-length 28 :sha256 "13e406030c292d7d7e7b28a0b10e050c94e32efc7994ce058138caa1ca963e0e"
           :kind :ir2 :heading-octet-offset 199 :heading-octet-length 23
           :component-name "G" :component-address :not-applicable)
          (:index 7 :octet-offset 227 :octet-length 55 :sha256 "002ea602a713db0307af84f6e16dccb31f14f68754bb4596d338f9b519607724"
           :kind :assembly :heading-octet-offset 228 :heading-octet-length 50
           :component-name "G" :component-address "2B")
          (:index 8 :octet-offset 283 :octet-length 61 :sha256 "a1506f637813514a97e9f43ea1e0d75da4a743d199fa6c3711797214b73702c7"
           :kind :disassembly :heading-octet-offset 284 :heading-octet-length 56
           :component-name "G" :component-address "2B"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4))
           (:index 1 :component-name "G" :component-address "2B" :pages #(5 6 7 8)))
 :anomalies #())
```

#### E32 — aynı ad ve adresle iki grup

Girdi (344 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 344
 :trace-sha256 "9bcf3355d4da44ce38e748ce80754f9f495e3b7da2cfcdc5fc7a87e5ae036973"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :complete
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 27 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 55 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 56 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 4 :octet-offset 111 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 112 :heading-octet-length 56
           :component-name "F" :component-address "1A")
          (:index 5 :octet-offset 173 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 174 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 6 :octet-offset 198 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 199 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 7 :octet-offset 227 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 228 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 8 :octet-offset 283 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 284 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(1 2 3 4))
           (:index 1 :component-name "F" :component-address "1A" :pages #(5 6 7 8)))
 :anomalies #())
```

#### E33 — kayık pencere: fazladan IR1

Girdi (197 octet), anahtar argümanları `P0`:

```text
b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; component: \"F\"\n\nx\n"
+ b"\x0c\n;;;; IR2 component: \"F\"\n\nx\n"
+ b"\x0c\nassembly code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
+ b"\x0c\nDisassembly of code for #<SB-C:COMPONENT :NAME \"F\" {1A}>\n\nx\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 197
 :trace-sha256 "2a8d700561fb030cad37f89048057d26908ac60011f314f81265f2d2e0ab0ce9"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 2 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 2 :octet-offset 26 :octet-length 24 :sha256 "3496c9c6be61b5a88b71f69309e4cfc10763ecabeeb08c18fd0ad95484c37fbf"
           :kind :ir1 :heading-octet-offset 27 :heading-octet-length 19
           :component-name "F" :component-address :not-applicable)
          (:index 3 :octet-offset 51 :octet-length 28 :sha256 "86cfa209a416845a6fbbf54a541d92db017d81d07525863ce2676698e18a5b9f"
           :kind :ir2 :heading-octet-offset 52 :heading-octet-length 23
           :component-name "F" :component-address :not-applicable)
          (:index 4 :octet-offset 80 :octet-length 55 :sha256 "70229708e8da68a235a860df91493a0d3b225dabc4585802e602c47eb5983247"
           :kind :assembly :heading-octet-offset 81 :heading-octet-length 50
           :component-name "F" :component-address "1A")
          (:index 5 :octet-offset 136 :octet-length 61 :sha256 "3f3e5b90d3564a2d8b0d94a726333fa5fcc1ed86b271bbfdf9dd902ad3e3369f"
           :kind :disassembly :heading-octet-offset 137 :heading-octet-length 56
           :component-name "F" :component-address "1A"))
 :groups #((:index 0 :component-name "F" :component-address "1A" :pages #(2 3 4 5)))
 :anomalies #((:code :ungrouped-page :page-index 1)))
```

#### E34 — 4.194.304 byte sınırı kabul edilir

Girdi (4194304 octet), anahtar argümanları `P0`:

```text
b"\x0c" + b"a" * 4194302 + b"\n"
```

Beklenen envelope:

```lisp
(:format "reverse-sbcl-trace/1"
 :trace-octets 4194304
 :trace-sha256 "181bb1548ebccb3c74a9c600664390fbeac6c7ffae9d41d0f2c7befc564e82d8"
 :asserted (:run-id "s2-example" :profile :correctness
            :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
            :implementation "SBCL" :implementation-version "2.6.3"
            :machine "X86-64" :software "Linux"
            :compile-warnings-p nil :compile-failure-p nil)
 :structure :irregular
 :pages #((:index 0 :octet-offset 0 :octet-length 0 :sha256 "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
           :kind :empty :heading-octet-offset :not-applicable :heading-octet-length :not-applicable
           :component-name :not-applicable :component-address :not-applicable)
          (:index 1 :octet-offset 1 :octet-length 4194303 :sha256 "929dbe8177ade074bb6934b0f9064110d2420e5f85bed73871849ec5bfdb1c21"
           :kind :unknown :heading-octet-offset 1 :heading-octet-length 4194302
           :component-name :not-applicable :component-address :not-applicable))
 :groups #()
 :anomalies #((:code :unknown-section :page-index 1)))
```

## 17. R3 golden'ları

Kaynak: S1 R3 kökü, `SHA256SUMS`
`a448cc523b6b2e7a011b9544f4664af7967c9b83761e91b376db31ab6c187585`.

- Trace: `runs/<run>/fixture.trace`.
- Asserted değerler `runs/<run>/receipt.tsv` kayıtlarından alınır:
  - `run-id`, `profile`, `fixture-sha256` → `:source-sha256`;
  - `implementation`, `implementation-version`, `machine`, `software`;
  - `warnings-p=NIL` → `:compile-warnings-p nil`;
  - `failure-p=NIL` → `:compile-failure-p nil`.
- Her golden, I-0015 üreticisinde 17 page, 4 tam grup ve 0 anomali verdi
  (S-0016 §10.5 golden koşulu).
- Page uzunlukları, page SHA-256'ları, türler ve heading byte'ları,
  S1 analizörünün R3 `analysis/base-report.json` kaydıyla 34/34 page'te
  eşleşti.

Tablo sütunları §11.3'teki page anahtarlarıdır; değerler §3.5
gösterimindedir. `:groups` ve `:pages` tam olarak tablolardaki öğelerdir.

### 17.1 G1 — `correctness-1`

- `:trace-octets` 42930
- `:trace-sha256` `0011b72fe7add584cba21d36797c302117603f99e9724108f197e5f287816b99`
- `:asserted` `(:run-id "correctness-1" :profile :correctness :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af" :implementation "SBCL" :implementation-version "2.6.3" :machine "X86-64" :software "Linux" :compile-warnings-p nil :compile-failure-p nil)`
- `:structure` `:complete`; `:anomalies` `#()`

| `:index` | `:octet-offset` | `:octet-length` | `:sha256` | `:kind` | `:heading-octet-offset` | `:heading-octet-length` | `:component-name` | `:component-address` |
|---|---|---|---|---|---|---|---|---|
| 0 | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | `:empty` | `:not-applicable` | `:not-applicable` | `:not-applicable` | `:not-applicable` |
| 1 | 1 | 1733 | `47abb492e3aa294f87693ea49fb28dec97a8520386c1f9d440a6e1ecb2506ad1` | `:ir1` | 2 | 27 | `"<unknown>"` | `:not-applicable` |
| 2 | 1735 | 1289 | `5dede5b82724c355f5dc075b50f9d955b79412c9d5d9b1d6f2d2f9aea726489e` | `:ir2` | 1736 | 31 | `"<unknown>"` | `:not-applicable` |
| 3 | 3025 | 4535 | `c0db7974ddc338710ea831c3af125e42c6ad95fdcdd1a00a80c16e6e509c909c` | `:assembly` | 3026 | 66 | `"<unknown>"` | `"12011C3463"` |
| 4 | 7561 | 1240 | `d2dbfb4e4647b6bb4506526593eeab5529253f7629941aeb23b045af551e5667` | `:disassembly` | 7562 | 72 | `"<unknown>"` | `"12011C3463"` |
| 5 | 8802 | 3854 | `8ca1290c465639d7b9f7ac0be137dbfab128c45170cadc3ff1cc64de85a92959` | `:ir1` | 8803 | 46 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `:not-applicable` |
| 6 | 12657 | 1978 | `b8cc9a77736cb923cd18d150b5b5c9e91de883cb2f1b5b80d12e2fda7346f516` | `:ir2` | 12658 | 50 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `:not-applicable` |
| 7 | 14636 | 4626 | `d0d9447d77b6f3747fe576d550245c44e09a1fd4b004649ca6586ba54b742383` | `:assembly` | 14637 | 85 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `"1201226CB3"` |
| 8 | 19263 | 1177 | `5622851d2cb1c33847efbe3a5211d9d9e4e0f1bb4e2b0c29afc3b2b40be30ccd` | `:disassembly` | 19264 | 40 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `"1201226CB3"` |
| 9 | 20441 | 2316 | `44c65ce5bdb1549fdce9b4ccc2f41e9792538e6401e8ad7652040d6876cde784` | `:ir1` | 20442 | 47 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `:not-applicable` |
| 10 | 22758 | 1773 | `75501a19601231054f23bf819cd7bbf62b891387810ff17d0d545e8a52b679b2` | `:ir2` | 22759 | 51 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `:not-applicable` |
| 11 | 24532 | 4182 | `883d0186d51e17bd65670e5003d3c30f8beb81b685f4b911e3fa6f145eea4047` | `:assembly` | 24533 | 86 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `"1201280B43"` |
| 12 | 28715 | 1299 | `287f664e9ab279dd161edde2fb67c1c773fd87be774d4dbbabab09679ced9f8c` | `:disassembly` | 28716 | 40 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `"1201280B43"` |
| 13 | 30015 | 1122 | `4495e74fbd282ecaa7d1a986a638cb46bdcb7f16efc1282f3ab08c1ef8a1ef3a` | `:ir1` | 30016 | 32 | `"top level form"` | `:not-applicable` |
| 14 | 31138 | 2093 | `e01cda62a36ccc018c5d2daade064e54b51706761d1c0d8698fd4fd95d870415` | `:ir2` | 31139 | 36 | `"top level form"` | `:not-applicable` |
| 15 | 33232 | 7643 | `2e6e71a102cef279afb278f2f5d40bf19ba16ee0d27b212c4f27e1a473f100a0` | `:assembly` | 33233 | 71 | `"top level form"` | `"1201214C33"` |
| 16 | 40876 | 2054 | `76a261f85f7b06ed58555536ac332791a4c218b5231d8151fc3504478b397ed1` | `:disassembly` | 40877 | 77 | `"top level form"` | `"1201214C33"` |

| `:index` | `:component-name` | `:component-address` | `:pages` |
|---|---|---|---|
| 0 | `"<unknown>"` | `"12011C3463"` | `#(1 2 3 4)` |
| 1 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `"1201226CB3"` | `#(5 6 7 8)` |
| 2 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `"1201280B43"` | `#(9 10 11 12)` |
| 3 | `"top level form"` | `"1201214C33"` | `#(13 14 15 16)` |

### 17.2 G2 — `measurement-1`

- `:trace-octets` 34167
- `:trace-sha256` `9742f434f4f10e838b378917a547f1ea45c0ad14f287a2b1940fd22369f3d969`
- `:asserted` `(:run-id "measurement-1" :profile :measurement :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af" :implementation "SBCL" :implementation-version "2.6.3" :machine "X86-64" :software "Linux" :compile-warnings-p nil :compile-failure-p nil)`
- `:structure` `:complete`; `:anomalies` `#()`

| `:index` | `:octet-offset` | `:octet-length` | `:sha256` | `:kind` | `:heading-octet-offset` | `:heading-octet-length` | `:component-name` | `:component-address` |
|---|---|---|---|---|---|---|---|---|
| 0 | 0 | 0 | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` | `:empty` | `:not-applicable` | `:not-applicable` | `:not-applicable` | `:not-applicable` |
| 1 | 1 | 1714 | `47f5ad604d658ed156877fe2cd80a0fe472f6775ff6012eaaca46d65b4b0ae9d` | `:ir1` | 2 | 27 | `"<unknown>"` | `:not-applicable` |
| 2 | 1716 | 1218 | `5e82af71b09e193a31a55903cf78757b1246b15ecf082a68e2db545ae5305b7b` | `:ir2` | 1717 | 31 | `"<unknown>"` | `:not-applicable` |
| 3 | 2935 | 4200 | `c7815ae0247930858fed9dc2a953b2391c6689549e88828bbd12f5f62b33bb17` | `:assembly` | 2936 | 66 | `"<unknown>"` | `"12011C2063"` |
| 4 | 7136 | 1097 | `4df47cecd784f60d12c4180aabc191aac53e18e724b8b46f6a13c9c5df4db2fc` | `:disassembly` | 7137 | 72 | `"<unknown>"` | `"12011C2063"` |
| 5 | 8234 | 2158 | `491cd9b1e2329548361a6067de18287a570dbde355a1c6f8631145a9339ef3d2` | `:ir1` | 8235 | 46 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `:not-applicable` |
| 6 | 10393 | 1307 | `3a7df4e1163e2da1e7a7980b5ce7d61cfea320ce3319d02612d00867a3af1868` | `:ir2` | 10394 | 50 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `:not-applicable` |
| 7 | 11701 | 2526 | `3457e7614d358d7232398470126e2d62d4995625ba158de28f24ba3ce8a0979c` | `:assembly` | 11702 | 85 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `"1201220663"` |
| 8 | 14228 | 787 | `ca1f079bb4ab48554a98d8f9d85df93da4b07cf759c2b4d6f02b6772910958d7` | `:disassembly` | 14229 | 40 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `"1201220663"` |
| 9 | 15016 | 1972 | `5aacac51186e7cb62e18e576e849ea01885c2d9e9deb204b07a1ca1def6e0f3c` | `:ir1` | 15017 | 47 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `:not-applicable` |
| 10 | 16989 | 1364 | `5b67b0b47b13ae6a4ba78111ebcae29cffbb425b24d9815828abf1540d5d06a6` | `:ir2` | 16990 | 51 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `:not-applicable` |
| 11 | 18354 | 2668 | `e0107fe80d6a0d95e8dbed54329ee3b7e8f69c3f460fdeef639388131bd41f04` | `:assembly` | 18355 | 86 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `"1201261713"` |
| 12 | 21023 | 788 | `e52324e9a3b368d7c23d237b1fa939de420d521d09544d10ff47d4cea9999003` | `:disassembly` | 21024 | 40 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `"1201261713"` |
| 13 | 21812 | 1107 | `d8ec13762cf6cbadb28797f03910ea474a83fb616ba907aec0d7d204deabd24b` | `:ir1` | 21813 | 32 | `"top level form"` | `:not-applicable` |
| 14 | 22920 | 2017 | `526a756d5e1f071f21af3155bb62b64f505f396db6675ec70d9c8c3da7231d5e` | `:ir2` | 22921 | 36 | `"top level form"` | `:not-applicable` |
| 15 | 24938 | 7318 | `51178324f612d558d52921d135a5e94089781c01631b804256c0708222529060` | `:assembly` | 24939 | 71 | `"top level form"` | `"12012120B3"` |
| 16 | 32257 | 1910 | `0a46f1492966c2202d252a6f86c7a8430876767b8ef470c247d2182cd9361815` | `:disassembly` | 32258 | 77 | `"top level form"` | `"12012120B3"` |

| `:index` | `:component-name` | `:component-address` | `:pages` |
|---|---|---|---|
| 0 | `"<unknown>"` | `"12011C2063"` | `#(1 2 3 4)` |
| 1 | `"DEFUN REVERSE-TRACE-S1-MOD32"` | `"1201220663"` | `#(5 6 7 8)` |
| 2 | `"DEFUN REVERSE-TRACE-S1-MASK32"` | `"1201261713"` | `#(9 10 11 12)` |
| 3 | `"top level form"` | `"12012120B3"` | `#(13 14 15 16)` |

## 18. S3 kabul haritası

S3 kaydı exact test ve mutant adlarını dondurur. Bu harita, S-0016 §10.2,
A1 §3.6 ve §4.2 ile A2'nin istediği asgari kapsamdır.

### 18.1 Zorunlu denetimler

1. **Export eşitliği:** `REVERSE-SBCL-TRACE`'in external sembolleri exact
   §4.1 kümesidir.
2. **Golden'lar:** G1 ve G2, bütün alanlarıyla exact eşittir.
3. **Contract örnekleri:** X01–X30, V01–V05, Y01–Y06, C1–C11, bütün U
   vektörleri, E01–E34 ve B1–B4 exact eşittir.
4. **Kodlar ve öncelik:** sekiz kodun her biri ve C1–C11.
5. **Vektörler:** §6.6 UTF-8 ve §12 SHA-256 vektörleri.
6. **Sınırlar:** 4.194.304/4.194.305 byte ve 4.096/4.097 page (B1–B4).
7. **Değişmezlik ve tazelik:**
   - input octets'in ve caller string'lerinin çağrıdan sonra değişmediği;
   - `eq`-tabanlı benzersizlik testi (§11.6): tek envelope içinde,
     input/caller ile ve iki ardışık çağrı arasında;
   - mutasyon-izolasyon testi: dönen bir string ve vector
     değiştirildiğinde diğer konumların ve sonraki çağrının
     etkilenmediği.
8. **Statik yasaklar:** §14.2.
9. **Build profilleri:** iki build profili; profil tanımlarını ve sonuç
   karşılaştırmasını S3 dondurur.
10. **Load-delta:** sistemin yüklenmesinin eklediği sistem, paket ve
    feature kümesi; exact değerleri S3 dondurur.

### 18.2 Adlandırılmış mutant invariant'ları

Her mutant aşağıdaki invariant'ı kırar ve en az belirtilen örnekte RED
olmalıdır:

| Invariant | RED beklenen örnek |
|---|---|
| grup ad eşitliği | E13 |
| grup adres eşitliği | E14 |
| WS grameri | E24 (negatif), E02 (pozitif) |
| LIT escape'i (A1 §4) | E16, E17, E18 (negatif); E19, E20 (pozitif) |
| UTF-8 overlong/surrogate | U `C0 80`, `E0 80 80`, `ED A0 80`; X29 |
| SHA-256 padding | §12'deki 55, 56 ve 64 × `a` vektörleri |
| limit sınırı | B1/B2 ve B3/B4 |
| kod önceliği | C1–C11 |
| final-LF anomalisi | E15, E08 |
| page 0 grup dışı kuralı | E06 |
| IR1/IR2 kalanının ayrıca kırpılmaması (A2 §2) | E25, E26 |

## 19. Sürüm

Bu belge `reverse-sbcl-trace/1` formatını tanımlar. Envelope'un şekli veya
anlamı değişirse format string'i değişir. Her değişiklik ayrı kayıtlı slice
ve iki-AI panel uzlaşması ister.
