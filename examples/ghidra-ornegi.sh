#!/bin/bash
# C örneğinin nesne dosyasını Ghidra ile de çözümler, sonucu binutils ile
# karşılaştırır ve aktarımı kanıt olarak kaydeder.
#
#   examples/ghidra-ornegi.sh O0|O2      (önce: examples/c-ornegi.sh aynı düzey)
#
# Çıktı: build/ghidra-ornegi-O0/ (veya -O2/).  Çıkış: 0 aynı ya da tek fark
# NOP dolgusu, 3 başka fark (rapor yine yazılır).
set -u
dur() { echo "ghidra-ornegi: $1" >&2; exit 2; }
[ $# = 1 ] && { [ "$1" = O0 ] || [ "$1" = O2 ]; } ||
  dur "kullanım: examples/ghidra-ornegi.sh O0|O2"
cd "$(dirname "$0")/.." || exit 2
export LC_ALL=C.UTF-8
y=build/c-ornegi-$1/yakalama d=build/ghidra-ornegi-$1
[ -f "$y/ornek.o" ] || dur "önce çalıştırın: examples/c-ornegi.sh $1"
[ ! -e "$d" ] || dur "çıktı dizini zaten var: $d"
mkdir "$d" || exit 2
tools/ghidra-aktar.sh "$y/ornek.o" "$d/ghidra.txt" || { rmdir "$d"; exit 2; }
python3 -I examples/ghidra-karsilastir.py "$y" "$d/ghidra.txt" > "$d/karsilastirma.txt"
case $? in
  0) ayni=destekliyor dolgu=destekliyor durum=0 ;;
  1) ayni=celisiyor dolgu=destekliyor durum=0 ;;
  3) ayni=celisiyor dolgu=celisiyor durum=3 ;;
  *) exit 2 ;;
esac
ekle() {
  tools/kanit-ekle.sh "$d/paket.json" "$d/ghidra.txt" \
    "Ghidra $(head -n 1 "$d/ghidra.txt" | cut -f2)" "$1" "$2"
}
ekle $ayni "ornek.o ($1): Ghidra ve binutils'in işlev boyutları ve komut baytları birebir aynıdır." &&
  ekle $dolgu "ornek.o ($1): Ghidra ve binutils aynı işlevleri ve komutları bulur; varsa tek fark, işlev içindeki NOP dolgusudur." &&
  tools/rapor.sh "$d/paket.json" "$d/rapor.md" || exit 2
cat "$d/karsilastirma.txt"
exit $durum
