#!/bin/bash
# C örneğinin nesne dosyasını ImHex'in ELF kalıbıyla da okur, sonucu binutils ile
# karşılaştırır ve aktarımı kanıt olarak kaydeder.
#
#   examples/imhex-ornegi.sh O0|O2      (önce: examples/c-ornegi.sh aynı düzey)
#
# Çıktı: build/imhex-ornegi-O0/ (veya -O2/).  Çıkış: 0 aynı, 3 farklı (rapor
# yine yazılır).
set -u
dur() { echo "imhex-ornegi: $1" >&2; exit 2; }
[ $# = 1 ] && { [ "$1" = O0 ] || [ "$1" = O2 ]; } ||
  dur "kullanım: examples/imhex-ornegi.sh O0|O2"
cd "$(dirname "$0")/.." || exit 2
export LC_ALL=C.UTF-8
y=build/c-ornegi-$1/yakalama d=build/imhex-ornegi-$1
[ -f "$y/ornek.o" ] || dur "önce çalıştırın: examples/c-ornegi.sh $1"
[ ! -e "$d" ] || dur "çıktı dizini zaten var: $d"
mkdir "$d" || exit 2
tools/imhex-aktar.sh "$y/ornek.o" elf "$d/imhex.json" || { rmdir "$d"; exit 2; }
python3 -I examples/imhex-karsilastir.py "$y" "$d/imhex.json" > "$d/karsilastirma.txt"
durum=$?
case $durum in
  0) hukum=destekliyor ;;
  3) hukum=celisiyor ;;
  *) exit 2 ;;
esac
surum=$(sed -n 's/^X-AppImage-Version=//p' \
  "${REVERSE_IMHEX:-$HOME/reverse-tools/imhex/squashfs-root}/imhex.desktop")
tools/kanit-ekle.sh "$d/paket.json" "$d/imhex.json" "ImHex ${surum:-(sürümü bilinmiyor)}" $hukum \
  "ornek.o ($1): ImHex ve binutils aynı ELF bölüm tablosunu ve aynı kod baytlarını okur." &&
  tools/rapor.sh "$d/paket.json" "$d/rapor.md" || exit 2
cat "$d/karsilastirma.txt"
exit $durum
