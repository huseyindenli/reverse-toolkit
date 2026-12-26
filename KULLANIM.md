# reverse — Kullanım

`reverse`, tersine mühendislik iddialarını kanıtlarıyla birlikte kaydeder ve her
iddianın **gerçekte ne kadar desteklendiğini** gösteren bir rapor üretir. Etiketi
siz yazmazsınız; kanıttan türetilir. Bir modelin “doğru” demesi kanıt sayılmaz.

Gerekenler: SBCL ve kurulu Quicklisp ağacı (yalnız okunur). Hiçbir komut ağ
kullanmaz; `tools/rapor.sh` ve `examples/c-ornegi.sh` derleme önbelleğini ve örnek
çıktıları repo içindeki `build/` altına yazar.

## 1. İlk rapor

```sh
cd ~/quicklisp/local-projects/reverse
mkdir -p build
tools/rapor.sh examples/paket.json build/rapor.md
```

`examples/paket.json` kurgusal beş iddia taşır. Rapordaki `display-label`:

| İddianın kanıtı | Etiket |
|---|---|
| geçen test | `tested` |
| kalan test | `contradicted` |
| araç çıktısından gözlem | `observed` |
| yalnız model görüşü | `hypothesis` |
| çalıştırılmamış test | `not-run` |

Kendi incelemeniz için bu dosyayı kopyalayıp değiştirin. Alanların tam listesi
`contracts/DATA-ADAPTER.md` §4'tedir. Paket hatalıysa komut hatanın yerini
söyler (ör. `yer: claims / 0 / evidence-ids / 0`) ve rapor yazmaz. Var olan bir
raporun üzerine yazılmaz.

## 2. Raporu Emacs'te görmek

```elisp
(load "~/quicklisp/local-projects/reverse/integrations/emacs/reverse-ui.el")
(reverse-ui-view-report "~/quicklisp/local-projects/reverse/build/rapor.md")
```

Yükledikten sonra `M-x reverse-ui-view-report` (rapor) ve
`M-x reverse-ui-view-evidence` (kanıt dosyası) da kullanılabilir. Pencere salt
okunurdur, üstte dosyanın SHA-256 özeti görünür, `q` kapatır. SLIME'a dokunmaz.

## 3. C örneği: gerçek araç çıktısından rapora

```sh
examples/c-ornegi.sh O0
examples/c-ornegi.sh O2
```

`examples/ornek.c` derlenir (çalıştırılmaz); `gcc -S`, `objdump`, `readelf`, `nm`
ve `objcopy` çıktıları birbiriyle karşılaştırılır. Sonuç `build/c-ornegi-O2/`
altındadır: `rapor.md`, `paket.json`, `sonuc.txt` (bölümler, işlevler, komutlar,
kontroller) ve ham `yakalama/`. Yeniden çalıştırmadan önce dizini silin.

Buradaki `tested`, **yalnız çıktıların birbiriyle tutarlı olduğunu** söyler; C
kodunun doğru olduğunu söylemez. Çıktılar çelişirse etiket `contradicted`, çıkış
kodu 3 olur.

Komut yalnız sözleşmedeki binutils ve gcc sürümleriyle çalışır. Sistem
güncellemesinden sonra “araç sürümleri sözleşmedekinden farklı” derse bu beklenen
bir duruştur. Şimdilik yalnız bu repo için yazılmış C kaynakları kapsamdadır;
başka programların binary'leri ayrı karar ister (`contracts/BINUTILS-ADAPTER.md`
§1.3).

## 4. Kendi araç çıktınızı eklemek

```sh
tools/kanit-ekle.sh build/inceleme.json build/c-ornegi-O2/yakalama/objdump-d.txt \
  "objdump 2.42" destekliyor "en_buyuk işlevi -O2'de koşullu atlama kullanmaz."
tools/kanit-ekle.sh build/inceleme.json build/c-ornegi-O2/yakalama/objdump-d.txt \
  "objdump 2.42" celisiyor "dizi_toplami işlevi -O2'de koşullu atlama kullanmaz."
tools/rapor.sh build/inceleme.json build/inceleme.md
```

Paket yoksa oluşturulur, varsa genişletilir. Dosya herhangi bir aracın çıktısı
olabilir (ör. Ghidra'dan dışa aktarılan metin). Hüküm `destekliyor`, `celisiyor`
veya `belirsiz`dir ve **onu siz verirsiniz**: komut dosyanın içeriğini okuyup
yorumlamaz, yalnız araç adını, boyutunu ve SHA-256 özetini kaydeder. Etiketler
sırayla `observed`, `contradicted` ve `inconclusive` olur.

İddianın sahibi raporda görünür ve varsayılan olarak insandır (`kullanici`).
İddiayı ve hükmü bir yapay zekâ yazıyorsa bunu belirtin:
`REVERSE_IDDIA_SAHIBI=model:claude tools/kanit-ekle.sh …`. İnsan adı için
`insan:AD` yazılır. 5–8. bölümlerdeki örnekler de aynı değişkeni kullanır.

Aynı cümleyle ikinci bir dosya eklerseniz kanıt var olan iddiaya bağlanır.
Dosya, komutu çalıştırdığınız dizinin altında olmalıdır; pakete yolu yazılır,
içeriği kopyalanmaz. Bu yüzden dosyayı silmeyin veya değiştirmeyin.

## 5. Ghidra ile bağımsız kontrol (isteğe bağlı)

```sh ghidra
examples/ghidra-ornegi.sh O0
examples/ghidra-ornegi.sh O2
```

Önce 3. bölümdeki C örneği çalışmış olmalıdır. Komut aynı nesne dosyasını
Ghidra'nın kendi çözümleyicisiyle açar, işlevleri ve komut baytlarını
binutils'inkiyle karşılaştırır ve 4. bölümdeki komutla iki iddia kaydeder:

| İddia | O0 | O2 |
|---|---|---|
| boyutlar ve komut baytları birebir aynı | `observed` | `contradicted` |
| varsa tek fark işlev içindeki NOP dolgusu | `observed` | `observed` |

O2'deki `contradicted` hata değildir: derleyicinin hizalama için koyduğu,
ulaşılmayan bir `nop`u binutils işlevden sayar, Ghidra saymaz. Farklar
`build/ghidra-ornegi-O2/karsilastirma.txt` dosyasındadır. İkinci iddia da düşerse
çıkış kodu 3 olur.

Kendi programınız için: `tools/ghidra-aktar.sh PROGRAM ÇIKTI.txt`. Yalnız
incelemeye izniniz olan programlarda kullanın; program çalıştırılmaz. Aktarımdaki
`C` satırları Ghidra'nın **yorumudur**; özgün kaynak veya kanıtlanmış anlam
değildir. Karşılaştırma bu satırlara ve komutların metnine değil, işlev adı, adres,
boyut ve komut baytlarına bakar.

Ghidra 12.2 ve JDK 25 `~/reverse-tools/` altında beklenir (başka yer için
`REVERSE_GHIDRA`, `REVERSE_JDK`). Kurulu değilse yalnız bu bölüm çalışmaz.

## 6. ImHex ile bağımsız kontrol (isteğe bağlı)

```sh imhex
examples/imhex-ornegi.sh O0
examples/imhex-ornegi.sh O2
```

Aynı nesne dosyasını ImHex'in kendi ELF kalıbı okur; bölüm tablosu `readelf`,
kod baytları `objcopy` çıktısıyla karşılaştırılır. Aynıysa etiket `observed`,
farklıysa `contradicted` ve çıkış kodu 3 olur. Çıktı `build/imhex-ornegi-O2/`
altındadır.

Kendi dosyanız için: `tools/imhex-aktar.sh DOSYA KALIP ÇIKTI.json`. `KALIP`,
ImHex'le gelen bir kalıbın adı (`elf`, `png`, `zip` …) veya kendi `.hexpat`
dosyanızdır. Pencere açılmaz. ImHex 1.38.1'in AppImage'ı `~/reverse-tools/imhex/`
altında açılmış olarak beklenir (başka yer için `REVERSE_IMHEX`). Kurulu değilse
yalnız bu bölüm çalışmaz.

## 7. RenderDoc ile kare kaydı (isteğe bağlı)

```sh renderdoc
examples/renderdoc-ornegi.sh
```

Penceresiz küçük bir OpenGL programı (`examples/renderdoc-ornegi.c`) derlenir ve
RenderDoc altında çalıştırılır. Program yaptığı çizim çağrılarını kendisi de yazar;
RenderDoc'un kaydettiği çağrılar ve gölgelendirici kaynakları bununla
karşılaştırılır. Aynıysa etiket `observed`, farklıysa `contradicted` ve çıkış kodu 3
olur. Çıktı `build/renderdoc-ornegi/` altındadır; `kare.rdc` dosyasını
RenderDoc'un kendi arayüzünde de açabilirsiniz. Karşılaştırılan yalnız çağrılardır:
kare RenderDoc'ta yeniden oynatılmaz, pikselleri yalnız program kendisi okur.

Kendi programınız için: `tools/renderdoc-yakala.sh PROGRAM ÇIKTI-DİZİNİ`. Program
ekran istememeli ve yakalamayı RenderDoc'un program içi arayüzüyle kendisi
başlatmalıdır. Çizim yazılımla yapılır, ekran kartı kullanılmaz. Program ve
RenderDoc yalnız geçici bir dizinde dosya oluşturabilir, değiştirebilir ve silebilir;
hiçbir dosyanın iznini, sahibini veya zamanını değiştiremez, TCP kullanamaz. Bu sınır
x86-64 üzerinde Linux 6.7 veya yenisini ister, kurulamazsa program başlatılmaz.
Yanlışlıkla yazmaya karşıdır, güvenmediğiniz programlar için korumalı alan değildir:
okuma, UDP ve unix soketleri açıktır.

RenderDoc 1.47 `~/reverse-tools/renderdoc/` altında beklenir (başka yer için
`REVERSE_RENDERDOC`). Kurulu değilse yalnız bu bölüm çalışmaz.

## 8. Seçim kuralının ACL2 ispatı (isteğe bağlı)

```sh acl2
examples/acl2-ornegi.sh
```

Raporun her iddiaya hangi etiketi vereceğini belirleyen kuralın ACL2 modeli
`proofs/siniflandirma.lisp` dosyasındadır. ACL2, her uzunluktaki geçerli kanıt
listesi için şunları ispatlar: olumlu etiket dayanaksız çıkmaz, çelişki örtülmez,
sıra ve tekrar sonucu değiştirmez, yapay zekâ değerlendirmesi tek başına
`hypothesis`'i aşamaz, kapılardan geçen her girdi bir etiket alır.

İspat **model** hakkındadır. Model elle yazılmıştır; gerçek kodla aynı sonucu
verdiği ispatlanmaz, yaklaşık 180.000 karşılaştırmayla **sınanır**. Rapor bu
varsayımı her `proved` iddiasının yanında gösterir. Karşılaştırma fark bulursa
ispatlar kayda girmez, yalnız fark `contradicted` olarak yazılır ve çıkış kodu 3
olur. Çıktı `build/acl2-ornegi/` altındadır. Komut, `src/`, `proofs/` veya
`examples/` altında commit edilmemiş değişiklik varsa durur.

Kendi kitabınız için: `tools/acl2-ispatla.sh KİTAP.lisp ÇIKTI.txt TEOREM...`.
ACL2 8.7 `~/reverse-tools/acl2/` altında beklenir (başka yer için `REVERSE_ACL2`).
Kurulu değilse yalnız bu bölüm çalışmaz.

## 9. Lisp'ten kullanmak

Repo kökünde yeni bir `sbcl` başlatın:

```lisp
(require :asdf)
(asdf:initialize-source-registry
 '(:source-registry
   (:directory (:home "quicklisp/local-projects/reverse/"))
   (:tree (:home "quicklisp/dists/quicklisp/software/"))
   :ignore-inherited-configuration))
(asdf:load-system "reverse/json")
(multiple-value-bind (baslik iddialar kanitlar kosumlar)
    (reverse-json:read-review-package-file "examples/paket.json")
  (with-open-file (out "build/rapor-lisp.md" :direction :output
                                             :if-exists :error
                                             :external-format :utf-8)
    (write-string (reverse:render-report
                   (reverse:build-report-model baslik iddialar kanitlar kosumlar)
                   :markdown)
                  out)))
```

İlk iki form ASDF'ye projenin ve kurulu bağımlılıkların yerini söyler; yalnız o
oturumu etkiler. `examples/` ve `build/` yolları repo köküne göredir. Derleme
önbelleği ASDF'nin olağan yeridir (`~/.cache/common-lisp/`). Diğer sistemler ve sözleşmeleri:

| Sistem | İşi | Sözleşme |
|---|---|---|
| `reverse` | sınıflandırma, rapor, gözlem karşılaştırma | `contracts/MANUAL-CORE.md` |
| `reverse/json` | paket okuma ve yazma | `contracts/DATA-ADAPTER.md` |
| `reverse/sbcl-trace` | SBCL derleyici izi | `contracts/SBCL-TRACE-ADAPTER.md` |
| `reverse/binutils` | binutils/gcc çapraz kontrolü | `contracts/BINUTILS-ADAPTER.md` |
| `reverse/tool-evidence` | araç sonucunu iddia ve kanıta çevirme | `contracts/TOOL-EVIDENCE.md` |

## 10. Henüz olmayanlar

Canlı model çağrısı yoktur. Güncel durum: `STATUS.md`.

Bu dosyadaki komutları `tests/usage.sh`, isteğe bağlı bölümleri `tests/ghidra.sh`,
`tests/imhex.sh`, `tests/renderdoc.sh` ve `tests/acl2.sh` buradan okuyup çalıştırır.
