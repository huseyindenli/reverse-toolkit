# Reverse GNU Binutils Text Adapter Sözleşmesi — Sürüm 1

- **Kimlik:** `REV-TOOL-ADAPTERS-01-S2`
- **Format:** `reverse-binutils-cross-check/1`
- **Gelecek sistem / paket:** `reverse/binutils` / `REVERSE-BINUTILS`
- **Normatif taban:** S-0033 + S-0033-A1 + S-0033-A2 + S-0033-A3 +
  S-0033-A4, P-0053
- **Kanıt sınırı:** yalnız first-party sentetik C çıktıları; suite-içi
  tutarlılık

Bu belge gelecekteki saf bellek-içi binutils text adaptörünün public
sözleşmesidir. S2 yalnız bu sözleşmeyi ve bağımsız golden oracle'larını
dondurur; production Lisp kodu, ASDF sistemi ve test/harness S3 işidir.

## 1. Amaç, iddia sınırı ve kapsam dışı işler

### 1.1 Ürün veri sınırı

Adaptör caller'ın önceden yakaladığı şu yedi girdiyi güvenilmeyen ürün verisi
olarak alır:

1. `objdump -d -z -w` text octet'leri;
2. `objdump -d -z -w -r` text octet'leri;
3. `readelf -S -W` text octet'leri;
4. `readelf -s -W` text octet'leri;
5. `nm -S` text octet'leri;
6. `objcopy` ile çıkarılmış executable raw-section octet'leri;
7. `gcc -S` text octet'leri.

Adaptör araç çalıştırmaz, subprocess yaratmaz, file veya network açmaz,
binary/object çalıştırmaz ve capture üretmez. Caller'ın verdiği text ile raw
byte'ları parse eder ve çapraz kontrol eder.

### 1.2 İddia

Başarılı gate sonucu yalnız `:suite-internal-consistency`dir. GNU objdump,
readelf, nm ve objcopy aynı Binutils 2.42 suite'indedir; gcc-S zinciri aynı
suite'in assembler/libopcodes çıktılarıyla ilişkilidir. Sonuç bağımsız
doğrulama, kaynak semantiği, decompilation, güvenlik, compiler correctness
veya reverse-engineering başarısı değildir.

Section octet sayıları yalnız bütünlük koordinatıdır. Bu sözleşme profiling,
benchmark, süre, toplam code/binary size karşılaştırması, optimizasyon,
hot-path veya başka performans/B14 iddiası üretmez. `:optimization` yalnız
caller beyanıdır.

### 1.3 Yetkili materyal ve D-0010

Sürüm 1 yalnız repo içindeki first-party sentetik C programlarının çıktıları
içindir. `:material-origin :first-party` hukuki doğruluk ispatı değildir.
Üçüncü taraf, Sahip veya ticari/Amiga binary'si kapsam dışıdır; yeni materyal
sınıfı ayrı panel kaydı ve gerekiyorsa Proje Sahibinin exact hukuki kararını
ister.

Ürün binary/object disassemble etmez; caller'ın önceden yakaladığı text'i
parse eder. B13 kapsamı D-0010'dan önce seçilmiştir ve D-0010'daki yeni ürün
disassembly yeteneğini başlatmaz. Panel veya Sahip ileride `ASSEMBLY`
sözcüğünü bu pure parser'ı da kapsayacak biçimde yorumlarsa S2/S3 durur ve
D-0010 ilişkisi yeni panel kaydıyla dondurulur.

### 1.4 Kapsam dışı

- tool capture, subprocess, link veya object execution;
- Ghidra, ImHex, RenderDoc ve GDB;
- control-flow, decompilation veya instruction semantiği;
- SBCL trace/IR;
- yeni dependency, kurulum, ağ, push/remote/history rewrite ve harcama;
- S3 production/test/ASDF işi ve Proje Sahibi GO/NO-GO kararı.

## 2. Terimler, public API ve freshness

### 2.1 Terimler

- **Text octet girdisi:** `(vector (unsigned-byte 8))`.
- **Line index:** LF ile ayrılmış satırların sıfır-tabanlı indeksi.
- **Octet offset:** bütün text input içinde sıfır-tabanlı byte indeksi.
- **Token:** bir veya daha çok SP/HT dışı byte'ın maximal run'ı.
- **Raw entry:** exact iki elemanlı vector: section-name string ve octet
  vector.
- **Gate:** overall status'u etkileyen C01–C11 kontrolü.
- **Report-only:** overall status'u değiştirmeyen C12.
- **Fresh:** caller girdisiyle veya önceki çağrı çıktısıyla mutable yapı
  paylaşmayan yeni simple değer.

### 2.2 Exact export yüzeyi

`REVERSE-BINUTILS` exact altı external sembol taşır:

1. `ANALYZE-BINUTILS-BUNDLE`
2. `BINUTILS-ADAPTER-ERROR`
3. `BINUTILS-ADAPTER-ERROR-CODE`
4. `BINUTILS-ADAPTER-ERROR-FIELD`
5. `BINUTILS-ADAPTER-ERROR-LINE-INDEX`
6. `BINUTILS-ADAPTER-ERROR-OCTET-OFFSET`

Exact lambda list:

```lisp
(analyze-binutils-bundle
 disassembly relocation-disassembly readelf-sections readelf-symbols
 nm-symbols raw-sections gcc-assembly
 &key run-id source-id source-sha256 object-name object-sha256 optimization
      material-origin toolchain-id)
```

Sekiz keyword zorunludur ve private sentinel missing'i `nil`den ayırır.
Bilinmeyen keyword, tek sayıda keyword argümanı veya yanlış arity ANSI
`program-error`dır; adapter condition'a çevrilmez. Duplicate keyword'de
ANSI gereği en soldaki değer kullanılır. `&allow-other-keys` yoktur.

### 2.3 Shallow input ve freshness

Positional 1–5 ve 7 text octet vector; positional 6 `raw-sections`
vector'dür. Fill pointer varsa `length` domain'i kullanılır. Adaptör
hiçbir input'u değiştirmez.
Başarı envelope'u ile içindeki her mutable cons, string, vector ve instruction
byte vector fresh ve simple'dır; çağrılar arasında paylaşım yoktur.

## 3. Provenance

Alanlar exact şu sıradadır:

| Alan | Gramer / destek |
|---|---|
| `:run-id` | strict UTF-8 encode edilebilir string, 1–256 byte |
| `:source-id` | aynı gramer; first-party kaynak kimliği |
| `:source-sha256` | 64 küçük hex |
| `:object-name` | ASCII `[A-Za-z0-9_.-]+`, 1–255 byte |
| `:object-sha256` | 64 küçük hex; caller beyanı |
| `:optimization` | exact `:o0` veya `:o2` |
| `:material-origin` | keyword; v1'de yalnız `:first-party` |
| `:toolchain-id` | ASCII string, 1–256 byte; yalnız aşağıdaki literal |

Exact toolchain literal'i:

```text
gnu-binutils-2.42-4ubuntu2.12+gcc-13.3.0-6ubuntu2~24.04.2+x86_64-linux-gnu
```

K2 her field'da önce missing, sonra grammar kontrol eder; bir field bitmeden
sonrakine geçmez. İlk altı alanın gramer kusuru `invalid-provenance`dır.
`:material-origin` keyword değilse veya `:toolchain-id` ASCII 1–256 byte
string değilse yine K2 `invalid-provenance`dır. K3 ancak sekiz grammar
geçtikten sonra önce origin, sonra toolchain desteğini denetler;
desteklenmeyen geçerli değer `unsupported-provenance`dır.

Hash'ler caller beyanıdır; adaptör object veya source'un tamamını almadığı
için onları hesaplanmış değer diye sunmaz. `:object-name` ayrıca C01'de iki
objdump format adıyla karşılaştırılır.

## 4. Condition, kaynak sınırları ve exact kapı sırası

### 4.1 Condition

`BINUTILS-ADAPTER-ERROR`, `error` alt sınıfıdır. Kapalı code kümesi:

```text
:invalid-argument :missing-provenance :invalid-provenance
:unsupported-provenance :input-size :text-not-ascii
:text-not-lf-terminated :malformed-input
```

Reader'lar sırasıyla keyword code, field keyword, sıfır-tabanlı line index
veya `nil`, sıfır-tabanlı octet offset veya `nil` döndürür. K1–K4 ve K6'da
line/offset `nil`dir. K5'te line `nil`; offset ilk kusurlu byte, final-LF
kusurunda `length`tir. K7'de field text keyword, line ilk kusurlu satır,
offset o satırın ilk byte'ıdır. Beklenen satır EOF'ta yoksa line toplam satır
sayısı, offset input `length`idir.

Cross-source uyuşmazlığı condition değildir: C01–C12 normal envelope döndürür.

### 4.2 Boyut sınırları

- Her text 1…1.048.576 byte; altı text toplamı ≤4.194.304 byte.
- Raw vector 1…256 entry; raw byte toplamı ≤4.194.304 byte.
- Parsed section ≤256; `type=FUNC` ve decimal/numeric Ndx taşıyan bütün
  readelf symbol row'ları ≤4.096. Ndx'in resolve veya executable olması bu
  parser limitinin şartı değildir.
- D ve R'nin her birinde instruction ≤65.536; R relocation tail ≤65.536.

Bunlar güvenlik/kaynak sınırıdır, performans metriği değildir.

### 4.3 K1–K7

1. **K1:** Positional alanları imza sırasında shallow type kontrol eder. İlk
   kusur `invalid-argument`, field ilgili input keyword'üdür.
2. **K2:** §3 alanlarını sırayla missing sonra grammar kontrol eder.
3. **K3:** önce material-origin, sonra toolchain desteğini kontrol eder.
4. **K4:** Text'lerde imza sırasında bireysel size; sonra text toplamı;
   sonra raw entry sayısı. Her text bireysel geçerli olup toplam aşılırsa
   field exact `:gcc-assembly`, line/offset `nil`dır. Raw entry-count field
   `:raw-sections`; raw byte toplamı K6'dadır. Kusur `input-size`.
5. **K5:** Her text field imza sırasında önce ilk yasa dışı byte, sonra final
   LF; ardından sonraki field. Yalnız HT (09), LF (0A), 20–7E geçerlidir.
6. **K6:** Raw entry'leri sıra ile exact iki elemanlı vector, ad, duplicate,
   octet-vector type bakımından kontrol eder. Geçerli current entry'nin raw
   byte'ları running total'e eklenmeden 4.194.304 sınırı denetlenir. Ad
   `\.[A-Za-z0-9_.-]+` ve benzersizdir. Kusur `malformed-input`; aşım
   `input-size`; field `:raw-sections`, line/offset `nil`.
7. **K7:** Field sırası `:disassembly`, `:relocation-disassembly`,
   `:readelf-sections`, `:readelf-symbols`, `:nm-symbols`, `:gcc-assembly`.
   Bir parser ve limiti bitmeden sonraki başlamaz. Geçersiz satır
   `malformed-input`; geçerli current satır parsed limiti aşarsa
   `input-size` kazanır.

Readelf-S header'ındaki declared N >256 geçerli header satırında
`input-size`dır. Parser satırı grammar dışıysa `malformed-input` önce gelir.

### 4.4 Öncelik çakışma örnekleri

| Vektör | Birlikte bulunan kusurlar | Exact sonuç |
|---|---|---|
| K1 | non-octet D + missing run-id | `invalid-argument/:disassembly/nil/nil` |
| K2a | missing run-id + invalid source-id | `missing-provenance/:run-id/nil/nil` |
| K2b | invalid run-id + missing source-id | `invalid-provenance/:run-id/nil/nil` |
| K3 | unsupported origin + toolchain | `unsupported-provenance/:material-origin/nil/nil` |
| K4 | oversize D içinde non-ASCII | `input-size/:disassembly/nil/nil` |
| K5a | aynı field'da `ff`, final LF yok | `text-not-ascii/:disassembly/nil/0` |
| K5b | D final LF yok + R illegal byte | `text-not-lf-terminated/:disassembly/nil/1` |
| K6 | duplicate raw name + malformed D | `malformed-input/:raw-sections/nil/nil` |
| K7 | malformed D + malformed readelf-S | `malformed-input/:disassembly/0/0` |

Bu vektörlerin injective JSON karşılığı S2 kanıtındaki
`error-priority-vectors` alanındadır.

## 5. Kapalı text gramerleri

Her parser ASCII byte state-machine'dir. Her satır exact tek sınıfa uyar;
keyfi skip veya “diğer satır” yoktur.

### 5.1 objdump D/R

`fullmatch`, küçük hex:

```text
EMPTY   = ""
FORMAT  = (?P<obj>[A-Za-z0-9_.-]+):     file format elf64-x86-64
SECTION = Disassembly of section (?P<sec>\.[A-Za-z0-9_.]+):
LABEL   = (?P<addr>[0-9a-f]{16}) <(?P<sym>[^<>\t]+)>:
INSN    =  *(?P<addr>[0-9a-f]+):\t(?P<bytes>(?:[0-9a-f]{2} )+) *\t(?P<text>[^\t]+)
RELOC   =  *(?P<addr>[0-9a-f]+):\t(?P<bytes>(?:[0-9a-f]{2} )+) *\t(?P<text>[^\t]+)(?P<rel>(?:\t[0-9a-f]+: R_X86_64_[A-Z0-9_]+\t[^\t]+)+)
```

INSN/RELOC `text` en az bir ASCII SP dışı byte taşır; yalnız-SP text
`malformed-input`tur. D'de INSN; R'de INSN veya RELOC geçerlidir. FORMAT
exact bir kez bulunur. SECTION adları benzersizdir. SECTION öncesi
LABEL/INSN/RELOC yasaktır. R projection, her RELOC satırının `rel` kuyruğunu
çıkarır ve bütün LF'leri korur.

`-w` gerekir; wrap/yalnız-byte continuation geçersizdir. Sıfır-byte
executable section için D/R block olmaması geçerlidir. `.text.startup` ve
`.text.unlikely` normal executable section'dır. `-r -w` relocation kuyruğu
aynı instruction satırındadır.

### 5.2 readelf `-S -W`

Exact sıra:

1. `There are N section headers, starting at offset 0xHEX:`
2. empty satır
3. `Section Headers:`
4. exact sütun satırı
5. index 0…N−1 exact N row
6. `Key to Flags:`
7. exact dört legend satırı
8. LF bitiş; başka satır yok.

Exact sütun ve row:

```text
  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al
 *\[ *(?P<idx>\d+)\] (?P<name>\S*) +(?P<type>\S+) +[0-9a-f]{16} [0-9a-f]{6} (?P<size>[0-9a-f]{6}) [0-9a-f]{2} +(?P<flags>[A-Za-z]*) +\d+ +\d+ +\d+
```

Legend:

```text
  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),
  L (link order), O (extra OS processing required), G (group), T (TLS),
  C (compressed), x (unknown), o (OS specific), E (exclude),
  D (mbind), l (large), p (processor specific)
```

Empty name yalnız index 0'da; empty flags her row'da geçerlidir. Nonempty ad
`\.[A-Za-z0-9_.-]+`dır. Index/ad benzersiz ve declared N exacttır.
Executable set `type=PROGBITS` ve flags içinde `X` olan row'lardır; row order
section order'ıdır.

### 5.3 readelf `-s -W`

Exact sıra: leading empty; `Symbol table '.symtab' contains N entries:`;
exact sütun header'ı; num 0…N−1 exact N row; LF bitiş ve başka satır yok.

```text
   Num:    Value          Size Type    Bind   Vis      Ndx Name
 *\d+: (?P<value>[0-9a-f]{16}) +(?P<size>\d+) (?P<type>[A-Z]+) +[A-Z]+ +[A-Z]+ +(?P<ndx>\S+)(?: (?P<name>\S*))?
```

Row 0'ın `UND ` trailing SP + empty name biçimi geçerlidir. Parser'ın
4.096 sınırı `type=FUNC` ve decimal/numeric Ndx taşıyan her row'u sayar;
Ndx'in resolve veya executable olması gerekmez. Envelope FUNC domain'i ise
numeric Ndx'i mevcut executable section index'ine bağlı `type=FUNC` row'dur.

### 5.4 nm

Exact üç sınıf:

```text
WITH-SIZE = (?P<value>[0-9a-f]{16}) (?P<size>[0-9a-f]{16}) (?P<type>[A-Za-z]) (?P<name>\S+)
SIZELESS  = (?P<value>[0-9a-f]{16}) (?P<type>[A-Za-z]) (?P<name>\S+)
UNDEFINED =  +(?P<type>[A-Za-z]) (?P<name>\S+)
```

C08'e WITH-SIZE, SIZELESS ve UNDEFINED `t/T` girer. WITH-SIZE exact
üçlüyle cancel edilir; cancel olmayan WITH-SIZE/SIZELESS exact
`(value,name)`, UNDEFINED exact `name` ile unique FUNC'a bağlanır. Unique
bağ yoksa bundle finding üretir. Başka type'lar C08 projection'ına girmez.

### 5.5 gcc-S

Exact beş sınıf:

1. empty;
2. `TAB .` ile başlayan nonempty directive;
3. TAB ile başlayan, ikinci byte'ı mevcut ve `.` olmayan, TAB sonrası en az
   bir token taşıyan instruction;
4. `[A-Za-z_.$][A-Za-z0-9_.$]*:` named label;
5. `[0-9]+:` numeric local label.

Lone TAB veya TAB sonrası yalnız SP/HT geçersizdir. `.L` named label ve
numeric label current FUNC'ı açmaz/kapatmaz. Diğer named label FUNC açar;
duplicate nonlocal label malformed'dır. Operand parse edilmez.

### 5.6 Raw sections

Raw key kümesi readelf executable PROGBITS kümesiyle C03'te karşılaştırılır.
Sıfır-size section exact sıfır-byte vector taşır ve D/R block'u taşımaz.

### 5.7 Satır-sınıfı örnekleri

`\t` HT, `\n` LF'dir. Exact positive sınıflar:

```text
objdump: "\n"; "x.o:     file format elf64-x86-64\n";
         "Disassembly of section .text:\n";
         "0000000000000001 <f>:\n"; "   1:\tc3 \t ret\n";
         "   1:\te8 00 00 00 00 \t call\t2: R_X86_64_PLT32\tf-0x4\n"
nm:      "0000000000000001 0000000000000001 T f\n";
         "0000000000000000 r .LC0\n"; "                 U puts\n"
gcc-S:   "\n"; "\t.text\n"; "\tret\n"; "f:\n"; "0:\n"
```

Exact negative'ler arasında all-SP objdump text, lone-TAB ve SP/HT-only gcc
instruction, eksik readelf preamble/leading blank ve tanımsız nm satırı
vardır. Evidence JSON her birinin exact octet hex'ini taşır.

V2 grammar envanteri kapalı 28 sınıftır: objdump `EMPTY`, `FORMAT`,
`SECTION`, `LABEL`, `INSN`, `RELOC`; readelf-S `PREAMBLE`,
`BLANK-AFTER-PREAMBLE`, `TITLE`, `COLUMN`, `ROW`, `KEY`, `LEGEND-1`–`4`;
readelf-symbols `LEADING-BLANK`, `HEADER`, `COLUMN`, `ROW`; nm `WITH-SIZE`,
`SIZELESS`, `UNDEFINED`; gcc-S `EMPTY`, `DIRECTIVE`, `INSTRUCTION`,
`NAMED-LABEL`, `NUMERIC-LABEL`. Her sınıf için full field octet'li bir
positive ve aynı valid field'ın yalnız hedef satırını bozan bir negative
vardır: exact 56 grammar vektörü.

## 6. Yapısal model ve C01–C12

### 6.1 Sıra ve projection

Section order readelf index; instruction order D input; FUNC order section
index/value/name; relocation order R line ve aynı satırdaki tail sırasıdır.
Tamsayılar nonnegative integer'dır. C07 section başına sıralı multiset/list
eşitliğidir; multiplicity kaybolmaz.

### 6.2 Exact kontrol sırası

| ID / code | Exact koşul |
|---|---|
| C01 `:object-name` | D format = R format = asserted object-name |
| C02 `:relocation-projection` | R tail'ları çıkarılınca D ile byte-eş |
| C03 `:executable-sections` | raw key = executable set; D/R block = positive-size executable set |
| C04 `:section-octets` | her executable section raw entry'si mevcut ve length = readelf size |
| C05 `:instruction-layout` | her executable section'ın D listesi cumulative adres 0'dan başlayıp size'da biter |
| C06 `:instruction-bytes` | her executable section'da raw mevcut ve D byte concatenation = raw byte |
| C07 `:function-labels` | D `(section,value,name)` multiset = envelope FUNC; envelope dışı FUNC yok |
| C08 `:function-symbols` | nm t/T occurrence'ları exact cancellation ve unique binding ile FUNC projection'a eşlenir |
| C09 `:function-ranges` | aynı section yarı-açık FUNC aralıkları çakışmaz/taşmaz |
| C10 `:padding` | executable section'da hiçbir FUNC aralığında olmayan instruction text NOP ailesidir |
| C11 `:gcc-s-n1` | FUNC adları unique, gcc karşılığı tek/mevcut, tüm FUNC N1 true |
| C12 `:gcc-s-exact` | report-only exact mnemonic matched/total |

C01–C11 gate'tir; her birinde `total=1`, pass `matched=1`, fail 0. C12
report-only; `total` envelope `:functions` vector uzunluğu, `matched` exact
eşleşen sayıdır. Non-executable veya unresolved FUNC bu sayıma girmez.
C12 status matched=total ise pass'tir fakat overall status'u değiştirmez;
sıfır domain exact `0/0 :pass`tir.

C05 her executable section için `expected := 0` ile başlar. D instruction
input sırasında current address farklıysa current actual address finding
adayıdır; eşitlikten bağımsız `expected := expected + byte-length` yapılır
ve actual adrese resync edilmez. Walk sonunda `expected != readelf-size` ise
instruction finding'lerinden sonra section finding eklenir.

C08'de WITH-SIZE exact `(value,size,name)` occurrence'ları readelf FUNC
sırası ve nm input sırasıyla one-to-one cancel edilir. Cancel olmayan her
readelf FUNC adaydır. Cancel olmayan WITH-SIZE/SIZELESS t/T exact
`(value,name)`, UNDEFINED t/T exact `name` ile tek envelope FUNC'a
bağlanıyorsa o FUNC'a; unique bağ yoksa bundle'a bağlanır. Yanlış-size
WITH-SIZE hem missing occurrence hem nm row'u aynı FUNC'a bağladığında tek
function subject üretir.

C09'da `[value,value+size)` section size'ı aşan FUNC kusurludur. İki
pozitif uzunluklu aralık çakışırsa ikisi de kusurludur; zero-size aralık
çakışmaz. C04/C05/C06/C10 yalnız readelf executable section domain'ini
readelf sırasında değerlendirir. D/R/raw-only extra adlar bu dört check'e
girmez. C05 raw varlığına bakmaz; missing D empty instruction list'tir.
C06'da zero-size section için missing D + mevcut zero-byte raw geçerlidir.

Sıfır FUNC malformed değildir: C11 `matched=0,total=1,fail`; C12
`matched=0,total=0,pass`; overall inconsistent.

### 6.3 Envelope kaynakları fail durumunda da totaldır

- `:sections` membership/order readelf executable PROGBITS'ten gelir.
  D block yoksa instruction vector empty'dir; readelf dışı D block output
  section olmaz ve C03 finding'de görünür.
- `:functions`, numeric Ndx ile executable section'a bağlı readelf FUNC'tan
  gelir. Diğer FUNC output'a girmez ve C07 finding üretir.
- `:relocations`, syntactically valid R'deki bütün tail'lardır; readelf dışı
  section'da olsa da kaybolmaz.
- Raw key order semantik değildir; C03/C04/C06 adla eşler.
- Instruction birden çok FUNC aralığındaysa section/value/name sırasındaki ilk
  aralığın adını taşır; böylece C09 fail olsa da output totaldır.

## 7. Başarı envelope'u ve findings

### 7.1 Exact plist shape

```text
(:format "reverse-binutils-cross-check/1"
 :asserted (:run-id … :source-id … :source-sha256 … :object-name …
            :object-sha256 … :optimization … :material-origin …
            :toolchain-id …)
 :scope :suite-internal-consistency
 :status :consistent|:inconsistent
 :sections #((:index I :name S :section-octets N :flags F
              :instructions #((:address A :bytes OCTETS :text T
                               :mnemonic M :operands O
                               :function NAME|:padding) …)) …)
 :functions #((:section S :value V :size N :name NAME
               :gcc-s-exact-p BOOL :gcc-s-n1-p BOOL) …)
 :relocations #((:section S :instruction-address A :offset R
                 :type TYPE :target TARGET) …)
 :checks #((:code CODE :role :gate|:report-only :status :pass|:fail
            :matched N :total N) …)
 :findings #((:check CODE :subject-kind KIND :section S|:not-applicable
             :name NAME|:not-applicable :index I|:not-applicable) …))
```

`:bytes` fresh octet vector; textual alanlar fresh simple string'dir.
`:text` objdump'ın exact text group'udur. `mnemonic` §8.1, `operands`
mnemonic token'ları bittikten sonraki bütün SP/HT atılıp kalan exact suffix;
operand yoksa fresh empty string'dir. FUNC dışı instruction `:padding`dır.
Duplicate/missing gcc FUNC'ta iki gcc boolean `nil`dir.

### 7.2 Status ve findings

`:consistent` ancak C01–C11'in hepsi pass ise; aksi halde
`:inconsistent`tır. C12 finding üretmez. Subject-kind kapalı kümesi:
`:bundle :object :section :function :instruction :relocation`.

Subject alanları exact şu tablodur:

| kind | `:section` | `:name` | `:index` |
|---|---|---|---|
| `:bundle` | `:not-applicable` | `:not-applicable` | `:not-applicable` |
| `:object` | `:not-applicable` | format-name | `:not-applicable` |
| `:section` | section name | `:not-applicable` | `:not-applicable` |
| `:function` | resolved section veya `:not-applicable` | FUNC name | FUNC value |
| `:instruction` | section name | `:not-applicable` | instruction address |
| `:relocation` | section name | `:not-applicable` | relocation offset |

V1 C01–C11 relocation finding üretmez; `:relocation` yalnız kapalı schema
domain'inin kullanılmayan mevcut üyesidir. S3 yeni check ekleyemez.

Global finding order C01→C11, sonra aşağıdaki check-içi sıradır. Aynı
logical subject aynı check'te first occurrence ile bir kez görünür:

- C01 fail'de asserted object-name kopyalanmaz. D format adı, sonra R format
  adı candidate'dır; exact duplicate dedupe edilir. Her distinct ad object
  finding'idir. C02 tek bundle'dır.
- C03 uyumsuz executable section'lar readelf order, kalan D/R/raw-only adlar
  küçük-byte lexical order'dır. C04 ve C06 uyumsuz executable section'lar
  readelf order'dır.
- C05 cumulative walk'taki instruction finding'leri input order'da,
  `(section,address)` ile dedupe edilir; varsa end-only section finding'i
  onları izler.
- C07 önce D label multiset'i uyumsuz executable section'lar readelf order,
  sonra D-only extras lexical order; ardından numeric executable section'a
  bağlanamayan bütün readelf FUNC row'ları symbol input order'dadır. Bu son
  grupta mevcut non-executable numeric Ndx section adını, UND/ABS/non-numeric
  veya unresolved Ndx `:not-applicable` taşır.
- C08 function subject'leri envelope FUNC order'da ve
  `(section,name,value)` ile dedupe edilmiştir. Bağlanamayan herhangi nm t/T
  row'u varsa en sonda exact tek bundle finding vardır.
- C09 taşan veya çakışan her FUNC envelope order'da bir kez görünür.
- C10 executable section ve D input order'da, `(section,address)` ile dedupe
  edilen instruction finding'leridir.
- C11 sıfır FUNC'ta tek bundle; aksi halde duplicate-name, missing gcc veya
  N1-false FUNC'lar envelope order'da birer function finding'idir.

Fail finding'siz veya pass finding'li C01–C11 olamaz.

## 8. Mnemonic, N1 ve NOP ailesi

### 8.1 `mnem`

Token yokluğu K7'de engellenmiştir. İlk token
`rep|repz|repnz|notrack|lock|data16|cs|bnd` kümesindeyse ve ikinci token
varsa ilk iki token tek SP ile birleştirilir; aksi halde yalnız ilk token.

### 8.2 Word eşitliği ve yürüyüş

Prefix word'ler exact eşittir. Son word ya exact eşit, ya gcc son word'ü
objdump son word'ü + exact tek `b|w|l|q` suffix'idir.

İki dizi soldan sağa yürür. Eşleşmede ikisi ilerler. Eşleşmezse objdump
current trim-SP text aşağıdaki aileye uyuyor ve `(gcc dizisi bitmiş OR gcc
current mnemonic "nop" ile başlamıyor)` ise yalnız objdump ilerler:

```text
(?:data16 )*(?:cs )?nop[lw]?(?: .*)?|xchg +%ax,%ax
```

Başka durumda false; iki dizi birlikte bitince true. C10 da objdump text'in
baş/son ASCII SP'leri atılmış görünümüne aynı aileyi fullmatch uygular.
C12 hiçbir skip/suffix olmadan gcc mnemonic dizisi ile objdump `mnem` dizisini
element-wise karşılaştırır.

## 9. S2 golden JSON byte contract'ı

### 9.1 Dört exact dosya

```text
golden/floor-div-mod-O0.o.json
golden/floor-div-mod-O2.o.json
golden/shapes-O0.o.json
golden/shapes-O2.o.json
```

Şema `reverse-binutils-s2-golden/1`; top-level exact `schema`, `captures`,
`provenance`, `expected-envelope` alanlarıdır. `captures` exact şu key'leri
taşır: `disassembly`, `relocation-disassembly`, `readelf-sections`,
`readelf-symbols`, `nm-symbols`, `raw-sections`, `gcc-assembly`.

Text capture `{"path":PATH,"sha256":HEX}`; raw capture readelf index
sırasıyla `{"name":NAME,"path":PATH,"sha256":HEX}` array'idir. PATH,
S1-root-relative exact A1 §5.1 byte'ıdır; leading `/` veya `./`, normalization
ve symlink resolution yoktur.

### 9.2 Exact golden input mapping

| Object | D | R | readelf-S / symbols / nm | gcc-S | raw |
|---|---|---|---|---|---|
| `floor-div-mod-O0.o` | `cmd/34-D01/stdout` | `cmd/50-R01/stdout` | `cmd/58-E01/stdout` / `cmd/59-E02/stdout` / `cmd/60-E03/stdout` | `work/w1/floor-div-mod-O0.s` | `.text` → `work/w1/floor-div-mod-O0.text.bin` |
| `floor-div-mod-O2.o` | `cmd/36-D03/stdout` | `cmd/52-R03/stdout` | `cmd/61-E04/stdout` / `cmd/62-E05/stdout` / `cmd/63-E06/stdout` | `work/w1/floor-div-mod-O2.s` | `.text` → `work/w1/floor-div-mod-O2.text.bin`; `.text.startup` → `work/w1/floor-div-mod-O2.text.startup.bin` |
| `shapes-O0.o` | `cmd/38-D05/stdout` | `cmd/54-R05/stdout` | `cmd/64-E07/stdout` / `cmd/65-E08/stdout` / `cmd/66-E09/stdout` | `work/w1/shapes-O0.s` | `.text` → `work/w1/shapes-O0.text.bin` |
| `shapes-O2.o` | `cmd/40-D07/stdout` | `cmd/56-R07/stdout` | `cmd/67-E10/stdout` / `cmd/68-E11/stdout` / `cmd/69-E12/stdout` | `work/w1/shapes-O2.s` | `.text` → `work/w1/shapes-O2.text.bin`; `.text.unlikely` → `work/w1/shapes-O2.text.unlikely.bin` |

Object SHA `work/w1/OBJECT` byte'larını kapsar. Provenance literal'leri A1
§5.2'dir; JSON `provenance` ve envelope `:asserted` aynı sekiz alanı taşır.

### 9.3 Injective Lisp mirror

- Her keyword, plist key/value fark etmeksizin exact tek-member
  `{"$keyword":NAME}` object'idir. `NAME` schema'nın belirlediği
  lowercase-hyphen keyword adıdır; leading `:` yoktur. Bu tag yalnız
  schema-defined keyword mirror pozisyonlarında kullanılır.
- Lisp string plain JSON string'dir; `":padding"` keyword değildir.
- Plist anahtar sırasını koruyan
  `[[{"$keyword":"key"},VALUE],…]` array'idir; simple-vector array'dir.
- Schema-defined empty plist/vector `[]`dır.
- Nonnegative integer JSON integer'dır.
- Yalnız Boolean field'da `t/nil` → `true/false`; diğer bütün pozisyonlarda
  `nil` → `null`.
- Her octet vector exact tek-member `{"$octets":HEX}` object'idir. `HEX`
  lowercase, even-length hex string'dir. Bu tag v2 vector ve golden
  şemalarındaki schema-defined her octet-vector mirror pozisyonunda
  kullanılır: full public-call text positional 1–5 ve 7, grammar field
  input, `$raw-sections` raw octet value ve expected-envelope/golden
  `:instructions` içindeki `:bytes` value. Bu liste v2 için kapalıdır.

Kapalı `$` tag kümesinin kalan üç üyesi:

1. `{"$raw-sections":[[NAME,OCTETS],…]}` exact tek-member object'tir ve
   yalnız full public-call positional 6'da kullanılır. `NAME` string,
   `OCTETS` yukarıdaki `$octets` tag'idir.
2. `{"$sentinel":"missing"}` exact tek-member object'tir ve yalnız
   `error-priority-vectors` full public-call'indaki sekiz provenance keyword
   pair'inden birinin value pozisyonunda kullanılır. Pair silinmez; missing
   bu value ile injective taşınır.
3. `{"$lisp-type":"fixnum","value":N}` exact iki-member object'tir.
   `$lisp-type` member'inin value domain'i exact `"fixnum"`, `N` JSON
   integer'dır. Bu tag yalnız `error-priority-vectors` full public-call
   positional veya keyword value pozisyonunda shallow-invalid Lisp değerini
   taşır. Mevcut v2'deki tek positional kullanım contract'ın 1-tabanlı
   numaralandırmasıyla positional 1'dir.

Başka `$`-prefixed member taşıyan object veya bu beş tag'de ek/eksik
member geçersizdir. Tag object'leri yalnız yukarıdaki genişletilmiş
pozisyonlarda anlamlıdır.

Canonical byte eşdeğeri:

```python
json.dumps(value, ensure_ascii=True, allow_nan=False, sort_keys=True,
           separators=(",", ":")).encode("utf-8") + b"\n"
```

Bu JSON production API değildir; S2 owner/reviewer oracle byte contract'ıdır.

### 9.4 Corrective v2 vektör şeması

`vectors/synthetic-vectors.json` corrective kökte
`reverse-binutils-s2-vectors/2`dir. Exact envanter:

1. dokuz `error-priority-vectors`; her biri yedi positional ve sekiz keyword
   değerli full public call, injective tagged missing/invalid değerler ve
   expected condition taşır;
2. §5.7'deki exact 56 `grammar-vectors`;
3. base + C01–C12 mutantları + D≠R C01 + SIZELESS `t` + SIZELESS `T` +
   zero-FUNC olmak üzere exact 17 `check-vectors`; her biri full public call
   ve full expected envelope taşır;
4. exact bir `parsed-limit-vectors`: valid readelf-S header ve 257 row,
   `input-size/:readelf-sections`, line 0, offset 0;
5. A4 p1–p8 için exact sekiz `corrective-probe-vectors`; her biri full public
   call ve full expected envelope taşır.

Text positional, grammar field, raw ve envelope/golden instruction byte
octet'leri özet/repeat descriptor değil, §9.3'teki tam `$octets`
değeridir. Raw positional §9.3'teki injective `$raw-sections`; missing ve
shallow-invalid Lisp değerleri sırasıyla `$sentinel` ve `$lisp-type` ile
ayrılır. Bunlar production API değildir.

Sealed v2 vector census'ü: `$keyword` 4.434, `$octets` 352,
`$raw-sections` 35, `$sentinel` 3 ve `$lisp-type` 3. `$octets` dağılımı
209 text positional + 56 grammar + 37 raw + 50 expected-envelope
instruction `:bytes`'tır. Dört golden'daki ek 466 `$octets` kullanımının
tamamı expected-envelope instruction `:bytes` pozisyonundadır.
`$raw-sections` yalnız positional 6'dadır. `$sentinel` `:run-id` ×2 ve
`:source-id` ×1; `$lisp-type` positional 1 ×1, `:run-id` ×1 ve
`:source-id` ×1 pozisyonlarındadır.

## 10. Exact sentetik cross-check örneği

### 10.1 Base bundle

Text literal'leri ASCII ve final LF taşır; gösterimde `\t` HT'dir:

```text
D = R =
x.o:     file format elf64-x86-64


Disassembly of section .text:

   0:\t90 \t nop
0000000000000001 <f>:
   1:\tc3 \t ret

readelf-S = exact iki-row state machine: index 0 NULL; index 1
.text PROGBITS size 000002 flags AX.

readelf-symbols = row 0 empty UND; row 1 value 1 size 1 FUNC Ndx 1 name f.
nm = 0000000000000001 0000000000000001 T f
gcc-S = f:\n\tret\n
raw = .text -> 90c3
```

Provenance object-name `x.o`, optimization `:o0`, first-party ve exact
toolchain literal'idir. Base C01–C12'nin tamamında pass, C12 1/1 ve overall
consistent'tır. Full input octet'leri ve expected envelope
`vectors/synthetic-vectors.json` içindedir.

### 10.2 Exact mutantlar

Her satır base'in yalnız yazılan parçasını değiştirir:

| Vektör | Mutation | Expected fail set |
|---|---|---|
| C01 | asserted object `x.o` → `y.o` | C01 |
| C02 | yalnız R padding text `nop` → `xchg %ax,%ax` | C02 |
| C03 | raw `.extra` → empty ekle | C03 |
| C04 | raw `.text` `90c3` → `90` | C04, C06 |
| C05 | D/R padding address `0` → `1` | C05, C12 |
| C06 | raw `.text` `90c3` → `90c2` | C06 |
| C07 | D/R label `f` → `g` | C07 |
| C08 | nm name `f` → `g` | C08 |
| C09 | readelf/nm function size `1` → `2` | C09 |
| C10 | D/R padding text `nop` → `int3` | C10 |
| C11 | gcc mnemonic `ret` → `ud2` | C11, C12 |
| C12 | gcc mnemonic `ret` → `retq` | yalnız C12; C11 N1 pass |

Check envanterindeki dört ek full vektör:

| Vektör | Mutation | Expected |
|---|---|---|
| D≠R C01 | R format `x.o` → `z.o`, asserted `x.o` | C01 `x.o`, C01 `z.o`, sonra C02 bundle; fail set C01+C02 |
| SIZELESS t | nm WITH-SIZE → SIZELESS `t f` | C08 function `f` |
| SIZELESS T | nm WITH-SIZE → SIZELESS `T f` | C08 function `f` |
| zero-FUNC | tek readelf FUNC kaldırılır | C07 section, C08 bundle, C10 instruction, C11 bundle; C12 `0/0 :pass` |

`corrective-probe-vectors` p1 yukarıdaki D≠R örneğidir. p2 cumulative
C05'te `ret` actual adres 2 için yalnız instruction subject; p3 `g [0,2)`
ve `f [1,2)` için iki C09 function; p4 wrong-size WITH-SIZE ve p5
UNDEFINED `T f` için tek C08 function `f`; p6 unresolved `FUNC … UND g`
için section'i `:not-applicable` C07 function; p7 missing `.text` raw +
extra `.other` raw için C03/C04/C06; p8 D/R-only `.extra` için C03/C07
sonuçlarını full envelope olarak dondurur.

Buradaki ek fail'ler (C04→C06, C05/C11→C12) bağımlı gözlemdir; S3'ün tek-
hedef mutant zorunluluğunu gevşetmez. Evidence dosyası her mutation'ın full
expected envelope'unu, checks ve findings dahil canonical mirror ile taşır.

## 11. Dört S1 golden kabul özeti

| Object | Executable section | FUNC | C11 N1 | C12 exact |
|---|---:|---:|---:|---:|
| `floor-div-mod-O0.o` | 1 | 3 | 3/3 | 0/3 |
| `floor-div-mod-O2.o` | 2 (`.text` 0 byte) | 1 | 1/1 | 0/1 |
| `shapes-O0.o` | 1 | 4 | 4/4 | 0/4 |
| `shapes-O2.o` | 2 (`.text.unlikely` dahil) | 5 | 5/5 | 0/5 |

Her bundle C01–C11 pass; aggregate C11 13/13, C12 0/13'tür. S2 owner
üreticisi başka sonuç verirse STOPPED'dır; contract commit edilmez ve panel
review'lu corrective A-kaydı gerekir.

## 12. S3 trust-root ve implementation sınırı

S3 ayrı S-kaydı olmadan başlamaz. Kayıt en az şunları dondurur:

1. exact export/lambda-list/readers ve K1–K7 bütün code/öncelikleri;
2. bütün text/raw gramerleri, limit sınırları, zero-size `.text`,
   `.text.startup`, `.text.unlikely`, same-line relocation;
3. dört golden ile bütün sentetik pass/fail örnekleri;
4. C01–C11 için tek-hedef RED + GREEN; C12 overall-neutral mutantı;
5. numeric-local-label, readelf preamble/blank/trailing-empty-name,
   SIZELESS t/T, duplicate D-label multiset, N1 tail-nop, parsed-limit,
   zero-FUNC ve C02/C03 total-envelope mutantları;
6. input değişmezliği, fresh output, iterative bounded parse, iki build
   profili ve load-delta;
7. production statik yasağı: `read`, `read-from-string`, `eval`, `compile`,
   `compile-file`, `load`, `intern`, `find-symbol`, `make-symbol`, `open`,
   `probe-file`, subprocess/run-program, ağ ve implementation-private
   package erişimi yoktur;
8. yeni external dependency yoktur.

Bir checker mutantı hedef dışı gate'i de düşürürse, RED olmazsa veya owner
golden'ı ile production aynı parser/oracle'a dayanırsa S3 kabul edilmez.
