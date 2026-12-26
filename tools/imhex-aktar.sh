#!/bin/bash
# ImHex'i penceresiz çalıştırır: bir dosyaya bir kalıp (.hexpat) uygular ve
# sonucu JSON olarak yazar.
#
#   tools/imhex-aktar.sh DOSYA KALIP ÇIKTI.json
#
# KALIP bir .hexpat dosyası veya ImHex'le gelen kalıbın adıdır (ör. elf, png, zip).
# ImHex: REVERSE_IMHEX (varsayılan ~/reverse-tools/imhex/squashfs-root), yani
# AppImage'ın --appimage-extract ile açılmış hâli.
set -u
dur() { echo "imhex-aktar: ${1//[[:cntrl:]]/?}" >&2; exit 2; }
[ $# = 3 ] || dur "kullanım: tools/imhex-aktar.sh DOSYA KALIP ÇIKTI.json"
[ -f "$1" ] && [ -r "$1" ] || dur "dosya bulunamadı veya okunamıyor: $1"
[ ! -e "$3" ] && [ ! -L "$3" ] || dur "çıktı zaten var, üzerine yazılmaz: $3"
[ -d "$(dirname -- "$3")" ] || dur "çıktı dizini yok: $3"
imhex=${REVERSE_IMHEX:-$HOME/reverse-tools/imhex/squashfs-root}
[ -x "$imhex/AppRun" ] || dur "ImHex bulunamadı: $imhex"
paylasim=$imhex/usr/share/imhex
kalip=$2
[ -f "$kalip" ] || kalip=$paylasim/patterns/$2.hexpat
[ -f "$kalip" ] || dur "kalıp bulunamadı: $2"

# ImHex ayar ve günlüklerini yalnız bu geçici dizine yazar; ekran verilmez.
is=$(mktemp -d) || exit 2
trap 'rm -rf "$is"' EXIT
mkdir "$is/home" "$is/tmp"
cp -- "$1" "$is/girdi" && cp -- "$kalip" "$is/kalip.hexpat" || dur "girdi okunamadı"
env -u DISPLAY -u WAYLAND_DISPLAY HOME="$is/home" XDG_CONFIG_HOME="$is/home/config" \
    XDG_DATA_HOME="$is/home/data" XDG_CACHE_HOME="$is/home/cache" TMPDIR="$is/tmp" \
    "$imhex/AppRun" --pl format --input "$is/girdi" --pattern "$is/kalip.hexpat" \
    --includes "$paylasim/includes" --formatter json --output "$is/aktarim" \
    > "$is/gunluk" 2>&1 < /dev/null
durum=$?
if [ $durum != 0 ] || ! python3 -I -m json.tool "$is/aktarim" /dev/null 2>/dev/null; then
  dur "aktarım tamamlanmadı (çıkış $durum): $(grep -a -m 1 -i error "$is/gunluk")"
fi
(set -C; cat "$is/aktarim" > "$3") 2>/dev/null || dur "çıktı yazılamadı: $3"
echo "aktarıldı: $(stat -c %s -- "$3") bayt"
