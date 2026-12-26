#!/bin/bash
# examples/ornek.c'yi derler, GNU araçlarının çıktısını yakalar, reverse ile
# çapraz kontrol eder ve rapor üretir.  Derlenen kod hiç çalıştırılmaz.
#
#   examples/c-ornegi.sh O0|O2
#
# Çıktı: build/c-ornegi-O0/ (veya -O2/).  Dizin önceden var olmamalıdır.
# Çıkış: 0 tutarlı, 3 tutarsız (rapor yine yazılır), diğerleri hata.
set -u
dur() { echo "c-ornegi: $1" >&2; exit 2; }
[ $# = 1 ] && { [ "$1" = O0 ] || [ "$1" = O2 ]; } ||
  dur "kullanım: examples/c-ornegi.sh O0|O2"
cd "$(dirname "$0")/.." || exit 2
export LC_ALL=C.UTF-8

# Sözleşme (contracts/BINUTILS-ADAPTER.md §3) yalnız bu iki sürümü tanır.
surum=$(dpkg-query -W -f '${Package}=${Version} ' binutils gcc-13 2>/dev/null)
[ "$surum" = "binutils=2.42-4ubuntu2.12 gcc-13=13.3.0-6ubuntu2~24.04.2 " ] ||
  dur "araç sürümleri sözleşmedekinden farklı: ${surum:-bulunamadı}"

dizin=build/c-ornegi-$1
[ ! -e "$dizin" ] || dur "çıktı dizini zaten var: $dizin"
y=$dizin/yakalama
mkdir -p "$y/bolum" || exit 2
cp examples/ornek.c "$y/" || exit 2
(
  set -e
  cd "$y"
  bayrak="-std=c11 -$1 -Wall -Wextra -Werror -pedantic-errors"
  /usr/bin/gcc-13 $bayrak -c -o ornek.o ornek.c
  /usr/bin/gcc-13 $bayrak -S -o ornek.s ornek.c
  /usr/bin/objdump -d -z -w ornek.o > objdump-d.txt
  /usr/bin/objdump -d -z -w -r ornek.o > objdump-r.txt
  /usr/bin/readelf -S -W ornek.o > readelf-S.txt
  /usr/bin/readelf -s -W ornek.o > readelf-s.txt
  /usr/bin/nm -S ornek.o > nm-S.txt
  # Çalıştırılabilir (X bayraklı) bölümlerin ham baytları.
  for b in $(sed -nE 's/^ *\[ *[0-9]+\] (\.[^ ]+) +PROGBITS +([0-9a-f]+ +){4}[A-Z]*X[A-Z]* .*/\1/p' readelf-S.txt)
  do
    /usr/bin/objcopy -O binary --only-section="$b" ornek.o "bolum/$b"
  done
  {
    echo "$1"
    git rev-parse HEAD
    [ -z "$(git status --porcelain)" ] && echo temiz || echo degisik
    sha256sum ornek.c | cut -c1-64
    sha256sum ornek.o | cut -c1-64
  } > kimlik.txt
) || dur "yakalama başarısız; yarım dizin: $dizin"

deps=${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}
[ -d "$deps" ] || dur "bağımlılık ağacı yok: $deps"
sbcl --noinform --non-interactive --no-sysinit --no-userinit \
  --load examples/c-ornegi.lisp --end-toplevel-options \
  "$PWD/" "$(realpath "$deps")/" "$dizin"
durum=$?
[ $durum = 0 ] || [ $durum = 3 ] || exit $durum
tools/rapor.sh "$dizin/paket.json" "$dizin/rapor.md" || exit
exit $durum
