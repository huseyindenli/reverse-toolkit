# reverse Emacs UI sözleşmesi — dosya görüntüleyici S1

Bu belge `REV-EMACS-UI-01-S1` için normatif sözleşmedir. Common Lisp
çekirdeğinin public API'si değildir ve çekirdeğe Emacs bağımlılığı eklemez.

## 1. Kapsam ve public komutlar

S1 yalnız açıkça seçilmiş yerel UTF-8 text artefaktını salt-okunur bir Emacs
buffer'ında gösterir. Public yüzey:

- `reverse-ui-view-report FILE` — kullanıcı-beyanlı `report`;
- `reverse-ui-view-evidence FILE` — kullanıcı-beyanlı `evidence`;
- `reverse-ui-quit` — seçili viewer window'unu kapatır ve yalnız viewer
  buffer'ını öldürür;
- `reverse-ui-artifact-mode` — `text-mode`dan normal hook semantiğiyle türemiş
  major mode;
- `reverse-ui-error` — ilk condition-data öğesi kararlı hata kodudur.

Kind içerikten türetilmez. Viewer JSON/Markdown parse, validate veya eval
etmez; label kullanıcı beyanıdır ve şema/geçerlilik iddiası değildir. S1
SLIME/swank, canlı REPL, model, SINGLE/PANEL, refresh/watch, edit/save,
daemon/server, Eglot, ağ, subprocess, timer, package veya credential kullanmaz.

## 2. Yerel dosya kapıları ve UTF-8

Common private açıcı aşağıdaki sırada fail-closed çalışır:

1. kind `report|evidence` değilse `unsupported-kind`;
2. mevcut handler tablosuyla `file-remote-p` non-NIL ise `remote-path`;
3. bundan sonra `file-name-handler-alist` NIL bağlıyken lstat attributes yoksa
   `missing-file`;
4. lstat type string ise `symlink-rejected`;
5. expanded path ile truename farklıysa `noncanonical-path`;
6. lstat type NIL değilse veya regular değilse `not-regular-file`;
7. boyut 4.194.304 byte'tan büyükse `file-too-large`;
8. literal okuma error verirse `read-failed`;
9. okunan byte sayısı veya size/mtime/inode/device değişirse
   `file-changed-during-read`;
10. strict UTF-8 byte kapısı veya `utf-8-unix` decode/encode byte round-trip
    başarısızsa `invalid-utf8`.

Strict byte sınıfları yalnız şunlardır (`CONT=80..BF`): `00..7F`;
`C2..DF CONT`; `E0 A0..BF CONT`; `E1..EC CONT CONT`; `ED 80..9F CONT`;
`EE..EF CONT CONT`; `F0 90..BF CONT CONT`; `F1..F3 CONT CONT CONT`;
`F4 80..8F CONT CONT`. Overlong, surrogate, `>U+10FFFF`, tek continuation,
başka starter ve kesik dizi reddedilir. Coding exact `utf-8-unix`tır; CRLF
byte'ları ve başlangıç BOM'u korunur.

Kaynak unibyte scratch buffer'a `insert-file-contents-literally` ile alınır.
Visited-file, file/local-variable/eval/mode detection ve file hook yolu yoktur.
Raw byte SHA-256'sı hesaplanır; source'a lock, autosave, backup veya write
yapılmaz.

## 3. Buffer, hook, display ve header

Her başarılı açış taze buffer döndürür. Buffer adı
`*reverse <kind>:<basename>*`, çakışmada yeni addır. Buffer dosya ziyaret
etmez; `buffer-file-name` ve `buffer-file-truename` NIL'dir. Buffer-local
alanlar kind, kaçışsız canonical source path, raw byte sayısı ve 64-lowercase
raw SHA-256'dır.

Mode normal `text-mode-hook`, kendi hook'u ve
`after-change-major-mode-hook` sırasını bastırmaz. UI, hook'ların dış
etkileri hakkında iddia kurmaz. Opener mode/hook dönüşünden sonra exact bir
kez `buffer-read-only`ı doğrudan true yapar; `read-only-mode` çağırmaz ve
`view-mode` açmaz.

Noninteractive açış display yapmaz. Interactive komut yalnız
`display-buffer` kullanır; selected window/buffer/point değişmez. `q`,
`reverse-ui-quit`tur. Global keymap, hook, variable, display kuralı veya
frame/window ayarı değiştirilmez.

Header exact:

`<LABEL> | <N> bytes | SHA-256 <HASH> | <PATH>`

Path en sondadır: dar pencerede hash değil yol kesilir (S-0044). Hash'in sonu
en çok 130. sütundadır.

Label `USER-DECLARED REPORT (UNVALIDATED)` veya
`USER-DECLARED EVIDENCE (UNVALIDATED)`dır. `header-line-format` içindeki path
literal `%` byte'larını `%%` yapar; buffer-local source path kaçışsızdır.

## 4. Fixture ve sınırlar

Normatif report fixture 97 byte, SHA-256
`b8247c29791aa07841837c6c968720760f423d072a99de43f343827856429f61`;
evidence fixture 979 byte, SHA-256
`363bc026c72f0e737a9c4bd45a087a99aca4b9b2f68d44dd836e709ee1c47fd4`dır.
Evidence, `contracts/DATA-ADAPTER.md` review golden tek satırı + LF'dir;
production viewer onu parse etmez.

Automated kabul canlı görsel iddia değildir. Nihai görünüm, `%` path render'ı
ve mevcut REPL/window düzeninin korunduğu iddiası yalnız Proje Sahibinin ayrı
canlı kontrolüyle kaydedilebilir.
