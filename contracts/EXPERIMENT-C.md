# Deney C — `reverse-experiment-c/1`

Bu sözleşme, D-0006 altında AI-yazımı first-party sentetik bir voxel
biçimini tanımlar. Proje Sahibinin biçimi veya baytları yazdığı ileri
sürülmez. Sonuçlar gerçek cube32 veya başka üçüncü-taraf biçimlere
genellenemez. Okuyucu yalnız `reverse/tests` içinde kullanılan private bir
deney aracıdır; production/public API değildir.

## 1. Byte yerleşimi

Dosya sonlu bir octet dizisidir. Çok-baytlı alanlar big-endian, signed
alanlar 16-bit two's-complement'tir.

| Offset | Byte | Alan | Kural |
|---:|---:|---|---|
| 0 | 8 | magic | `52 45 56 56 4f 58 31 00` (`REVVOX1\0`) |
| 8 | 1 | version | `1` |
| 9 | 1 | header flags | `0` |
| 10 | 2 | record size | `8` |
| 12 | 4 | record count | `0..256` |
| 16 | `8 × count` | records | aşağıdaki kayıtlar |

Her kayıt sırasıyla `x:s16`, `y:u16`, `z:s16`, `material:u8`, `flags:u8`
alanlarını taşır. `x` ve `z` `-32..31`, `y` `0..255`, `material` `1..63`,
flags `0`dır. `(x,y,z)` üçlüleri benzersizdir. Uzunluk exact
`16 + 8 × count`, en çok 2.064 byte'tır; kayıt sırası korunur.

## 2. Reader ve hata önceliği

`read-experiment-c-octets` yalnız specialized simple octet vector alır;
path, stream veya filesystem almaz. Başarıda taze, read-only
`experiment-c-record` nesnelerinden taze simple-vector döndürür ve girdiye
yazmaz.

`experiment-c-format-error` read-only `code`, `offset`, `record-index`,
`field`, `actual` slotlarını taşır. Kullanılmayan slot
`:not-applicable`dır. İlk hata sırası:

1. octet-vector type;
2. 2.064 byte üst sınırı;
3. 16-byte header alt sınırı;
4. magic, version, header flags, record size, record count;
5. exact dosya uzunluğu;
6. her record için tek geçişte `x`, `y`, `z`, `material`, flags;
7. aynı record geçerliyse daha önceki geçerli record'larla duplicate üçlü.

Duplicate hatası ikinci görülen record'un offset ve indeksini taşır. Header
field'ları `:magic`, `:version`, `:header-flags`, `:record-size`,
`:record-count`; uzunluk field'ı `:file-length`; record field'ları `:x`,
`:y`, `:z`, `:material`, `:record-flags`, `:coordinate`dır.

## 3. Fixture kümesi

`tests/fixtures/experiment-c/` exact 20 `.rvx` ve onları bağlayan
`SHA256SUMS` taşır. Üç geçerli dosya empty, `(0 0 0 1)` ve sınır kayıtlarını
taşır. On yedi corrupt dosya S-0023-A1 §2.1–§2.2'deki tek sapmayı ve exact
beş-slot payload'ı taşır. Manifest SHA-256:
`6c3cb9a3e6125bb57eecf6010b153e10be58ec9f1c2c811fa80a4e9392ab7020`.

Generator yalnız önceden var olan boş output dizinine bu 20 binary dosyayı
yazar. İki ayrı taze implementation klonundaki çıktılar tracked dosyalarla
20/20 byte-eş olmalıdır.

## 4. Deney ve sınır

`EXPERIMENT-C-001` exact 13 test taşır. Bellekte ayrıca 256 kayıtlı,
2.064-byte geçerli üst sınır ve 2.065-byte ret vakası vardır. M1–M9
adlandırılmış mutantları kayıt zincirindeki exact test kümelerini düşürür.
Correctness ve measurement normalize çıktıları eşit olmalıdır; süre,
allocation veya gerçek-format performans iddiası yoktur.

Common Lisp reader, `load`, `eval`, `compile`, filesystem/stream, ortam,
zaman, random veya subprocess reader gövdesinde kullanılmaz. Statik sembol
allowlist testi yalnız regresyon dişidir; saflık ispatı değildir. Güven kökü
exact kaynak, commit bağı ve bağımsız reviewer okumasıdır.
