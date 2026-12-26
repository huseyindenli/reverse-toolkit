#!/bin/bash
# Bir OpenGL programını RenderDoc altında, penceresiz çalıştırır; yakaladığı kareyi
# ve onun çağrı listesini (XML) yazar.
#
#   tools/renderdoc-yakala.sh PROGRAM ÇIKTI-DİZİNİ
#
# PROGRAM ekran istememeli ve yakalamayı RenderDoc'un program içi arayüzüyle
# kendisi başlatıp bitirmelidir (örnek: examples/renderdoc-ornegi.c); tam bir
# yakalama beklenir.  ÇIKTI-DİZİNİ yeni olmalıdır; içine kare.rdc, kare.xml ve
# programın çıktısı program.txt yazılır.
# RenderDoc: REVERSE_RENDERDOC (varsayılan ~/reverse-tools/renderdoc/renderdoc_*).
set -u
dur() { echo "renderdoc-yakala: ${1//[[:cntrl:]]/?}" >&2; exit 2; }
[ $# = 2 ] || dur "kullanım: tools/renderdoc-yakala.sh PROGRAM ÇIKTI-DİZİNİ"
[ -f "$1" ] && [ -x "$1" ] || dur "çalıştırılabilir program bulunamadı: $1"
[ ! -e "$2" ] && [ ! -L "$2" ] || dur "çıktı zaten var, üzerine yazılmaz: $2"
[ -d "$(dirname -- "$2")" ] || dur "üst dizin yok: $2"
rd=${REVERSE_RENDERDOC:-$(printf '%s\n' "$HOME"/reverse-tools/renderdoc/renderdoc_* | tail -n 1)}
[ -x "$rd/bin/renderdoccmd" ] && [ -f "$rd/lib/librenderdoc.so" ] || dur "RenderDoc bulunamadı: $rd"
sinir=$(cd "$(dirname -- "$0")" && pwd)/sinirla.py

# RenderDoc HOME'a bakmadan ev dizinine yazar ve yakalarken bir TCP kapısı açar.
# sinirla.py ikisini de çekirdekte engeller: yalnız bu geçici dizine yazılabilir.
is=$(mktemp -d) || exit 2
hazir=
trap 'rm -rf "$is" ${hazir:+"$hazir"}' EXIT
cp -- "$1" "$is/program" || dur "program okunamadı: $1"
sinirli() {
  (cd "$is" && env -u DISPLAY -u WAYLAND_DISPLAY HOME="$is" TMPDIR="$is" RENDERDOC_TEMP="$is" \
    LIBGL_ALWAYS_SOFTWARE=1 MESA_SHADER_CACHE_DISABLE=true python3 -I "$sinir" "$is" "$@") < /dev/null
}
sinirli env LD_PRELOAD="$rd/lib/librenderdoc.so" ./program > "$is/program.txt" 2> "$is/hata"
durum=$?
[ $durum = 0 ] || dur "program başarısız (çıkış $durum): $(tail -n 1 "$is/hata")"
kareler=("$is"/*.rdc)
[ ${#kareler[@]} = 1 ] && [ -s "${kareler[0]}" ] || dur "tam bir yakalama bekleniyordu"
mv "${kareler[0]}" "$is/kare.rdc" 2>/dev/null
sinirli "$rd/bin/renderdoccmd" convert -f kare.rdc -o kare.xml -c xml > "$is/hata" 2>&1
durum=$?
[ $durum = 0 ] && [ "$(tail -n 1 "$is/kare.xml" 2>/dev/null)" = "</rdc>" ] ||
  dur "çağrı listesi yazılamadı (çıkış $durum): $(tail -n 1 "$is/hata")"
# Dosyalar yanındaki yeni bir dizine hazırlanır ve tek adımda adını alır; o ad bu
# arada alınmışsa mv -n dokunmaz ve hazırlanan dizin yerinde kalır.
hazir=$(mktemp -d -- "$(dirname -- "$2")/.renderdoc-yakala.XXXXXX") && chmod "$(printf '%o' $((0777 & ~$(umask))))" "$hazir" &&
  (set -C; cd -P -- "$hazir" && for f in kare.rdc kare.xml program.txt; do cat "$is/$f" > "$f" || exit 1; done) &&
  mv -nT -- "$hazir" "$2" 2>/dev/null; [ -n "$hazir" ] && [ ! -e "$hazir" ] || dur "çıktı yazılamadı: $2"
hazir=
echo "yakalandı: $(stat -c %s -- "$2/kare.rdc") bayt"
