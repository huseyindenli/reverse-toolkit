#!/bin/bash
# reverse canlı SLIME uyum testi (S-0042): izole Emacs + SLIME + SBCL.
#
#   tools/run-emacs-slime-tests.sh EMACS SLIME-DIR viewer-first|slime-first OUT
#
# OUT önceden var olmamalıdır. Gerçek HOME yalnız okunur: Quicklisp istemcisi ve
# ~/.sbclrc OUT/home altına kopyalanır, kurulu software/ symlink ile okunur.
# Her FASL, eln ve geçici dosya OUT altındadır. Quicklisp'in proxy'si kapalı bir
# yerel porta bakar; eksik bağımlılık indirme değil hata olur.
set -eu -o pipefail
[ $# = 4 ] || { sed -n '3,4p' "$0" >&2; exit 2; }
emacs=$1 slime=$(realpath "$2") order=$3 out=$(realpath -m "$4")
case $order in viewer-first|slime-first) ;; *) exit 2 ;; esac
repo=$(realpath "$(dirname "$0")/..")
ql=$HOME/quicklisp
# slime-fancy macrostep'i, macrostep de Emacs 29'da compat'ı ister.
macrostep=$(realpath "$HOME"/.emacs.d/elpa/macrostep-[0-9]*/) || exit 2
compat=$(realpath "$HOME"/.emacs.d/elpa/compat-[0-9]*/) || exit 2

manifest() {   # kurulu ağaçların yol/tür/boyut/mtime + içerik özeti
  { find "$slime" "$macrostep" "$compat" "$ql/setup.lisp" "$ql/quicklisp" "$ql/dists" \
         -printf '%p %y %s %T@ %l\n'
    find "$slime" "$macrostep" "$compat" "$ql/quicklisp" "$ql/dists/quicklisp/installed" \
         -type f -exec sha256sum {} +
    stat -c '%n %s %Y' "$ql/local-projects/system-index.txt"
    stat -c '%n %Y' "$HOME/.slime" "$HOME/.sbclrc" 2>&1 || true
  } | LC_ALL=C sort
}

mkdir "$out"
home=$out/home tree=$out/home/quicklisp/local-projects/reverse
mkdir -p "$home/quicklisp/dists/quicklisp" "$home/quicklisp/config" "$tree" "$out/tmp" "$out/cache"
git -C "$repo" --no-optional-locks ls-files -z |
  tar -C "$repo" --null -T - -cf - | tar -C "$tree" -xf -
cp "$HOME/.sbclrc" "$home/"
cp -r "$ql/setup.lisp" "$ql/asdf.lisp" "$ql/client-info.sexp" "$ql/quicklisp" "$home/quicklisp/"
cp -r "$ql"/dists/quicklisp/*.txt "$ql"/dists/quicklisp/*.cdb "$ql/dists/quicklisp/installed" \
   "$home/quicklisp/dists/quicklisp/"
ln -s "$ql/dists/quicklisp/software" "$home/quicklisp/dists/quicklisp/software"
echo '"http://127.0.0.1:9"' > "$home/quicklisp/config/proxy-url.txt"
{ echo "commit=$(git -C "$repo" --no-optional-locks rev-parse HEAD)"
  echo "dirty=$(git -C "$repo" --no-optional-locks status --porcelain | wc -l)"
  echo "emacs=$(realpath "$emacs")"; echo "slime=$slime"; } > "$out/run.txt"

manifest > "$out/installed-before.txt"
rc=0
env -i HOME="$home" PATH=/usr/local/bin:/usr/bin:/bin LANG=C.UTF-8 TERM=xterm-256color \
  TMPDIR="$out/tmp" XDG_CACHE_HOME="$out/cache" SHELL=/bin/bash \
  RUS_TREE="$tree" RUS_OUT="$out" RUS_SLIME="$slime" RUS_DEPENDENCIES="$macrostep:$compat" \
  RUS_ORDER="$order" RUS_DEPS="$ql/dists/quicklisp/software/" RUS_EMACS="$emacs" \
  timeout -k 10 1200 script -qefc \
  'stty rows 50 cols 160; cd "$HOME"; exec "$RUS_EMACS" -Q -nw -l "$RUS_TREE/tests/emacs/reverse-ui-slime-tests.el" -f rus-main' \
  "$out/terminal.log" < /dev/null > /dev/null || rc=$?
manifest > "$out/installed-after.txt"
cmp -s "$out/installed-before.txt" "$out/installed-after.txt" ||
  { echo "installed-tree-changed" >> "$out/result.txt"; rc=1; }
cat "$out/result.txt" || rc=1
exit "$rc"
