# Deney B — `REV-EXPERIMENT-B-01`

Bu sözleşme, D-0006 ve D-0011 altında AI-yazımı first-party sentetik küçük
bir C ve bir Lisp hesaplamasını karşılaştıran Deney B'yi tanımlar
(governance/DECISIONS.md S-0030, P-0045). Kaynaklar bu repoda sıfırdan
yazılmıştır; üçüncü taraf kodundan türemez. Proje Sahibinin yazarlığı,
üçüncü taraf temsil gücü veya gerçek programlara genelleme ileri sürülmez.
Deney `reverse` ürününün parçası veya public API değildir.

## 1. Matematiksel sözleşme

Alan tamsayı `x ∈ [-2^31, 2^31−1]` ve `d ∈ [1, 2^31−1]`dir. Sonuç tektir:
`q = floor(x/d)`, `r = x − d·q`, `0 ≤ r < d`.

- **Alan kapısı** (`domain-violation`) Lisp tarafındadır ve sırayla
  `x-not-integer`, `d-not-integer`, `x-out-of-range`, `d-out-of-range`
  kodlarını döndürür; alan içinde NIL'dir. C programına giden her girdi
  `guarded-input-text`ten geçer; ilk alan-dışı dörtlüde metin üretilmeden
  `domain-rejected` sinyallenir ve hiçbir C süreci başlatılmaz.
- **Oracle** (`contract-holds-p`) `FLOOR` çağırmaz: `q`, `r` tamsayı,
  `x = d·q + r`, `0 ≤ r`, `r < d`.
- **Bilinen cevaplar:** 15 dörtlü (`-7 3 → -3 2` dahil); oracle'ın reddetmesi
  gereken 6 dörtlü (kesme sonuçları, `r = d`, negatif kalan). Exact listeler
  `tests/experiment-b/contract.lisp` ve S-0030 §2.4–§2.5'tedir.
- **Tanımsız davranış:** Alan içinde `d ≥ 1` sıfıra bölmeyi ve
  `INT32_MIN / -1`'i dışlar. C düzeltme dalı `tq − 1` yalnız `tr < 0` iken,
  yani `x < 0` ve `d ≥ 2` iken çalışır; `tq ≥ −2^30 > INT32_MIN` ve
  `tr + d ∈ (0, d)`dir. Hiçbir test veya mutant C'de tanımsız işlem
  çalıştırmaz.

## 2. Özneler ve protokol

- **C öznesi:** `tests/fixtures/experiment-b/floor-div-mod.c`, exact 2.224
  byte, SHA-256
  `6a7bee73025eb5fd8e57dd94c2c2d7fe61e106a433628353263bafbe192d9760`.
  stdin'in her satırı `x d\n`, stdout'un her satırı aynı sırada `q r\n`dir.
  Bozuk veya alan-dışı satırda aritmetikten önce exit 2, G/Ç hatasında exit
  3 verir; bu, Lisp kapısının arkasında derinlemesine savunmadır.
- **Lisp öznesi:** `lisp-floor-div-mod`, `(signed-byte 32)` ve
  `(integer 1 2147483647)` bildirimli `(floor x d)`; etkin derleme
  profiliyle derlenir.
- **Çıktı çözücü** (`parse-output`) yalnız kanonik satırları kabul eder:
  iki alan `-?(0|[1-9][0-9]*)`, tek boşluk, LF, int32 değerler. Bozuk satır
  `output-malformed`, LF'siz son satır `output-unterminated-line`, satır
  sayısı farkı `output-count-mismatch`tir. Alan kapısı ve çözücü için
  14'er prob vardır.

## 3. Korpus ve replay

İlk 300 dörtlü, 25 sınır `x` ile 12 sınır `d` değerinin `x`-major kartezyen
çarpımıdır. Ardından SplitMix64 (64-bit modüler; artış
`0x9E3779B97F4A7C15`, çarpanlar `0xBF58476D1CE4E5B9` ve
`0x94D049BB133111EB`, kaydırmalar 30/27/31) seed `0x5245564558504231`
(ASCII `REVEXPB1`) ile 4.096 deneme gelir. Her deneme üç çıktı tüketir:
`x` birinci çıktının düşük 32 biti (two's complement), `b = 1 + (ikinci mod
31)`, `d = 1 + (üçüncü mod (2^b − 1))`. Korpus 4.396 alan-içi dörtlüdür;
227'sinde `d = 1`dir.

| Damga | Değer |
|---|---|
| İlk üç PRNG çıktısı | `7c736bfbfb50f0b2`, `57a2581f0a8378c0`, `0406eae36c1abc65` |
| Girdi metni | 72.466 byte, SHA-256 `1844220528920d1d2d75fda020666269513abf671b4e0f6f50635b306a2c5c03` |
| Beklenen çıktı metni | 51.851 byte, SHA-256 `18662314f6b915cb17939d57155e83744b57b78aa72127de9a5d548be77e4ae8` |

Bu damgalar Python ile bağımsız türetilmiştir ve yalnız koşucuda donmuş
sabittir.

## 4. Araç zinciri

Yalnız kurulu sistem GCC'si, çevrimdışı ve yalnız koşucudan çağrılır:
`/usr/bin/gcc` → `/usr/bin/x86_64-linux-gnu-gcc-13`, sürüm `13.3.0`, hedef
`x86_64-linux-gnu`. Sürücü, `cc1`, `collect2`, `as` ve `ld` truename ve
SHA-256 ile kapıdan geçer (exact değerler S-0030 §4 ve koşucudaki
`*toolchain*`); hash aracı `/usr/bin/sha256sum` (GNU coreutils 9.4)'tür.
libc yalnız gözlemsel makbuz alanıdır. Herhangi bir yokluk veya sapmada
derleme ve C yürütmesi yapılmaz; sonuç `toolchain-not-run` (exit 3) olur.
clang, objdump, gdb ve `PATH`/`cc` geri dönüşü kullanılmaz.

Derleme argv'si (cwd WORK, kaynak WORK'e `floor-div-mod.c` adıyla
kopyalanır):
`/usr/bin/gcc -std=c11 -O0|-O2 -Wall -Wextra -Werror -pedantic-errors -o floor-div-mod-O0|-O2 floor-div-mod.c`.
`-O0` ve `-O2` raporun istediği iki ayrı doğruluk yapılandırmasıdır.

## 5. Koşucu

`tools/run-experiment-b.lisp --profile correctness|measurement --work DİZİN`.
WORK mutlak, var olan, boş ve repo dışıdır. Sıra: argümanlar, git (HEAD ve
yalnız `build/` ignored girdili temiz ağaç), araç zinciri, `reverse/experiment-b`
yüklemesi, derleme profili politikası, dokuz denetim:

1. `prng-known-vector`
2. `oracle-known-answers`
3. `domain-guard-gates`
4. `protocol-parser-gates`
5. `corpus-replay`
6. `lisp-subject-conforms`
7. `c-o0-conforms`
8. `c-o2-conforms`
9. `configurations-agree`

Her yapılandırma (Lisp, C `-O0`, C `-O2`) oracle, bilinen cevaplar ve
beklenen çıktı SHA-256'sı ile ayrı ayrı denetlenir; yapılandırmalar arası
byte eşitliği yalnız ek kanıttır. Failure-code önceliği: `bad-arguments`
(exit 2), `dirty-worktree`, `git-unavailable`, `toolchain-not-run` (exit 3),
`load-failed`, `profile-policy-mismatch`, `checks-failed`; başarı exit 0'dır.
stdout yalnız `REV-EXPB-CHECK/1` satırlarını ve en sonda tek
`REV-EXPB-RUN/1` makbuzunu taşır.

`reverse/experiment-b` yalnız `reverse-policy-probe`ye bağlıdır; hiçbir
mevcut sistem ona bağlanmaz. Sistemde süreç, dosya, `load`, `eval` veya
`compile` çağrısı yoktur. Çekirdek ve mevcut test sistemleri GCC'siz çalışır.

## 6. İddia sınırı ve kapsam dışı

Deney yalnız bu sentetik sözleşmede iki dilin ve iki derleme
yapılandırmasının sonuç doğruluğunu gösterir. Süre, allocation, binary boyutu,
kod kalitesi, hız veya performans iddiası yoktur (D-0010, B14). Binary
SHA-256'ları yalnız yeniden-üretilebilirlik damgasıdır. Disassembly/objdump
capture'ı, reverse engineering iddiası, gerçek program veya üçüncü taraf kodu,
clang, ürün/public API, Emacs, SINGLE/PANEL ve dış araç entegrasyonu kapsam
dışıdır. M1–M8 adlandırılmış mutantları ve kabul ölçütleri S-0030 §7–§8'dedir.
