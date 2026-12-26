#!/bin/bash
# JSON inceleme paketini Markdown rapora çevirir.
#
#   tools/rapor.sh PAKET.json RAPOR.md
#
# RAPOR.md önceden var olmamalıdır. Bağımlılıklar (shasht ve gerektirdikleri)
# kurulu Quicklisp ağacından yalnız okunur; ağ kullanılmaz. Başka bir ağaç
# için REVERSE_DEPS ayarlanır.
set -u
dur() { echo "rapor: ${1//[[:cntrl:]]/?}" >&2; exit 2; }
# realpath; $(…) sondaki satır sonlarını sildiği için sonuna bir nokta eklenir.
tamyol() { realpath "$@" && printf .; }
[ $# = 2 ] || dur "kullanım: tools/rapor.sh PAKET.json RAPOR.md"
[ -f "$1" ] || dur "paket bulunamadı: $1"
[ ! -e "$2" ] && [ ! -L "$2" ] || dur "çıktı zaten var, üzerine yazılmaz: $2"
girdi=$(tamyol -- "$1") || dur "paket bulunamadı: $1"
cikti=$(tamyol -- "$2" 2>/dev/null) || dur "çıktı dizini yok: $2"
repo=$(realpath "$(dirname "$0")/..")
deps=${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}
[ -d "$deps" ] || dur "bağımlılık ağacı yok: $deps"
exec sbcl --noinform --non-interactive --no-sysinit --no-userinit \
  --load "$repo/tools/rapor.lisp" --end-toplevel-options \
  "$repo/" "$(realpath "$deps")/" "${girdi%$'\n.'}" "${cikti%$'\n.'}"
