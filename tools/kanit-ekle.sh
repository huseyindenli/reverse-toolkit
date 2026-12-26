#!/bin/bash
# Bir araç çıktısını inceleme paketine gözlem kanıtı olarak ekler.
#
#   tools/kanit-ekle.sh PAKET.json DOSYA ARAÇ HÜKÜM "İDDİA"
#
# HÜKÜM: destekliyor, celisiyor veya belirsiz.  Hükmü siz verirsiniz; komut
# DOSYA'nın içeriğini yorumlamaz, yalnız SHA-256 özetini ve boyutunu kaydeder.
# PAKET yoksa oluşturulur.  DOSYA çalışılan dizinin altında olmalıdır; pakete
# yolu bu dizine göre yazılır.  Aynı cümleli iddia varsa kanıt ona eklenir.
#
# İddianın sahibi REVERSE_IDDIA_SAHIBI ile verilir: insan:AD veya model:AD
# (varsayılan insan:kullanici).  İddiayı bir yapay zekâ yazıyorsa model:AD verin.
# Var olan başlığın ve var olan iddianın sahibi değişmez.
set -u
dur() { echo "kanit-ekle: ${1//[[:cntrl:]]/?}" >&2; exit 2; }
# realpath; $(…) sondaki satır sonlarını sildiği için sonuna bir nokta eklenir.
tamyol() { realpath "$@" && printf .; }
[ $# = 5 ] || dur 'kullanım: tools/kanit-ekle.sh PAKET.json DOSYA ARAÇ destekliyor|celisiyor|belirsiz "İDDİA"'
case $4 in
  destekliyor) hukum=supported ;;
  celisiyor) hukum=contradicted ;;
  belirsiz) hukum=inconclusive ;;
  *) dur "hüküm destekliyor, celisiyor veya belirsiz olmalı: $4" ;;
esac
sahip=${REVERSE_IDDIA_SAHIBI-insan:kullanici}
ad=${sahip#*:}
case $sahip in
  insan:?*) tur=human ;;
  model:?*) tur=model ;;
  *) dur "iddia sahibi insan:AD veya model:AD olmalı: $sahip" ;;
esac
[[ $ad != *[[:cntrl:]]* ]] && [ "$(printf %s "$ad" | wc -c)" -le 256 ] ||
  dur "iddia sahibinin adı denetim karakteri taşıyamaz, 256 baytı aşamaz"
[ -f "$2" ] || dur "dosya bulunamadı: $2"
[ -r "$2" ] || dur "dosya okunamıyor: $2"
[ ! -e "$1" ] || [ -f "$1" ] || dur "paket bir dosya değil: $1"
yol=$(tamyol --relative-to=. -- "$2") || dur "dosya bulunamadı: $2"
yol=${yol%$'\n.'}
case $yol in ../*) dur "dosya bu dizinin altında değil: $2" ;; esac
paket=$(tamyol -- "$1" 2>/dev/null) || dur "paket dizini yok: $1"
paket=${paket%$'\n.'}
[ ! "$paket" -ef "$2" ] || dur "paket kendisine kanıt olamaz: $1"
repo=$(realpath "$(dirname "$0")/..")
deps=${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}
[ -d "$deps" ] || dur "bağımlılık ağacı yok: $deps"

# Aynı dizindeki paketlere eklemeler sırayla yapılır (kilit dosyası bırakmaz).
exec 9< "${paket%/*}/" && flock 9 || dur "paket dizini kilitlenemedi"
hal() { stat -Lc '%s %d:%i %y' -- "$1"; }
once=$(hal "$2") && ozet=$(sha256sum < "$2") && sonra=$(hal "$2") || dur "dosya okunamadı: $2"
[ "$once" = "$sonra" ] || dur "dosya okunurken değişti: $2"
yeni=$(mktemp -u "$paket.yeni.XXXXXX")
trap 'rm -f "$yeni"' EXIT
# --end-runtime-options: "--version" gibi bir iddia SBCL seçeneği sayılmasın.
sbcl --noinform --end-runtime-options --non-interactive --no-sysinit --no-userinit \
  --load "$repo/tools/kanit-ekle.lisp" --end-toplevel-options \
  "$repo/" "$(realpath "$deps")/" "$paket" "$yeni" \
  "$yol" "${ozet%% *}" "${once%% *}" "$3" "$hukum" "$5" "$tur" "$ad" || exit
# Paket ancak yeni hâli eksiksiz yazıldıktan sonra tek adımda değişir.
[ ! -e "$paket" ] || chmod --reference="$paket" "$yeni"
mv -f "$yeni" "$paket" || dur "paket yazılamadı: $1"
