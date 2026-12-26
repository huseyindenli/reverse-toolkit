#!/bin/bash
# Penceresiz OpenGL örneğini derler, RenderDoc altında çalıştırır, RenderDoc'un
# kaydını programın kendi günlüğüyle karşılaştırır ve kanıt olarak kaydeder.
#
#   examples/renderdoc-ornegi.sh
#
# Çıktı: build/renderdoc-ornegi/.  Çıkış: 0 aynı, 3 farklı (rapor yine yazılır).
set -u
dur() { echo "renderdoc-ornegi: $1" >&2; exit 2; }
[ $# = 0 ] || dur "kullanım: examples/renderdoc-ornegi.sh"
cd "$(dirname "$0")/.." || exit 2
export LC_ALL=C.UTF-8
d=build/renderdoc-ornegi
[ ! -e "$d" ] || dur "çıktı dizini zaten var: $d"
rd=${REVERSE_RENDERDOC:-$(printf '%s\n' "$HOME"/reverse-tools/renderdoc/renderdoc_* | tail -n 1)}
[ -f "$rd/include/renderdoc_app.h" ] || dur "RenderDoc bulunamadı: $rd"
gecici=$(mktemp -d) || exit 2
trap 'rm -rf "$gecici"' EXIT
gcc -std=c11 -Wall -Wextra -O1 -I"$rd/include" examples/renderdoc-ornegi.c \
  -o "$gecici/ornek" -lEGL -lGL -ldl 2> "$gecici/hata" ||
  dur "örnek derlenemedi: $(grep -m 1 -E 'error|ld:|gcc' "$gecici/hata")"
mkdir -p build
REVERSE_RENDERDOC=$rd tools/renderdoc-yakala.sh "$gecici/ornek" "$d" || exit 2
python3 -I examples/renderdoc-karsilastir.py "$d/program.txt" "$d/kare.xml" > "$d/karsilastirma.txt"
durum=$?
case $durum in
  0) hukum=destekliyor ;;
  3) hukum=celisiyor ;;
  *) exit 2 ;;
esac
surum=$(basename -- "$rd"); surum=${surum#renderdoc_}
tools/kanit-ekle.sh "$d/paket.json" "$d/kare.xml" "RenderDoc $surum" $hukum \
  "renderdoc-ornegi.c: RenderDoc, programın kare içinde yaptığı OpenGL çağrılarını ve gölgelendirici kaynaklarını aynen kaydetti." &&
  tools/rapor.sh "$d/paket.json" "$d/rapor.md" || exit 2
cat "$d/karsilastirma.txt"
exit $durum
