#!/bin/bash
# ImHex kabul testi (S-0049 IH1–IH5).  Gerçek ImHex ister; tests/usage.sh istemez.
#
#   tests/imhex.sh OUT        (OUT önceden var olmamalıdır; HEAD sınanır)
set -u
[ $# = 1 ] || { sed -n '4p' "$0" >&2; exit 2; }
kaynak=$(realpath "$(dirname "$0")/..")
deps=$(realpath "${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}")
araclar=$(realpath "$HOME/reverse-tools") || exit 2
unset REVERSE_DEPS REVERSE_IMHEX
export REVERSE_IDDIA_SAHIBI=model:deneme
mkdir "$1" || exit 2
out=$(realpath "$1")
export HOME=$out/home TMPDIR=$out/tmp
repo=$HOME/quicklisp/local-projects/reverse
mkdir -p "$HOME/quicklisp/dists/quicklisp" "${repo%/*}" "$TMPDIR"
ln -s "$deps" "$HOME/quicklisp/dists/quicklisp/software"
ln -s "$araclar" "$HOME/reverse-tools"
git clone -q --no-hardlinks "$kaynak" "$repo" || exit 2
cd "$repo" || exit 2
kusur=0
ok() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "KUSUR $2"; kusur=1; fi; }
etiketler() { sed -n 's/^display-label: `\(.*\)`$/\1/p' "$1" | tr '\n' ' '; }
examples/c-ornegi.sh O0 > /dev/null && examples/c-ornegi.sh O2 > /dev/null || exit 2
sha256sum build/c-ornegi-O?/yakalama/ornek.o > "$out/once"

# Kılavuzun ImHex bloğu, yazıldığı gibi.
awk '$0=="```sh imhex"{b=1;next} /^```/{b=0} b' KULLANIM.md > "$out/kilavuz.sh"
[ "$(wc -l < "$out/kilavuz.sh")" -ge 2 ]; ok $? "kılavuzda ImHex komutları bulundu"
bash -eu "$out/kilavuz.sh" > "$out/kilavuz.log" 2>&1; ok $? "kılavuzun ImHex komutları"
# S-0054-A2 K4: örneğin paketi, iddiaların verilen sahibini taşır.
python3 -I - build/imhex-ornegi*/paket.json <<'P'
import json, sys
assert sys.argv[1:]
for path in sys.argv[1:]:
    package = json.load(open(path))
    for record in [package["header"], *package["claims"]]:
        assert (record["source-kind"], record["source-id"]) == ("model", "deneme"), path
P
ok $? "K4 iddiaların sahibi model:deneme"
for o in O0 O2; do
  d=build/imhex-ornegi-$o
  [ "$(etiketler $d/rapor.md)" = "observed " ] &&
    grep -q '^aynı: binutils 12 bölüm' $d/karsilastirma.txt
  ok $? "IH1/IH2 $o: $(tail -n 1 $d/karsilastirma.txt)"
done
grep -q '"source-id":"ImHex [0-9]' build/imhex-ornegi-O2/paket.json; ok $? "araç sürümü kayıtlı"

# Sahte ImHex: hazır bir aktarımı bırakır.  Yalnız betiklerin tepkisini sınar.
sahte=$out/sahte; mkdir -p "$sahte/usr/share/imhex/patterns"; : > "$sahte/usr/share/imhex/patterns/elf.hexpat"
cp build/imhex-ornegi-O2/imhex.json "$out/iyi.json"
printf '#!/bin/bash\nwhile [ "$1" != --output ]; do shift; done\ncp "%s" "$2"\n' \
  "$out/sahte.json" > "$sahte/AppRun"; chmod +x "$sahte/AppRun"
boz() {   # boz AD PYTHON BEKLENEN-ÇIKIŞ [ETİKETLER]   (d: ELF ağacı, t: metin)
  python3 -I - "$out/iyi.json" "$out/sahte.json" "$2" <<'P' || exit 2
import json, sys
t = open(sys.argv[1]).read()
v = {"t": t, "d": json.loads(t)["elf"]}
exec(sys.argv[3], v)
open(sys.argv[2], "w").write(v["t"] if v["t"] != t else json.dumps({"elf": v["d"]}))
P
  rm -rf build/imhex-ornegi-O2
  REVERSE_IMHEX=$sahte examples/imhex-ornegi.sh O2 > "$out/boz.log" 2>&1; local rc=$?
  if [ "$3" = 2 ]; then
    [ $rc = 2 ] && [ ! -e build/imhex-ornegi-O2 ] && [ "$(wc -l < "$out/boz.log")" = 1 ]
  else
    [ $rc = "$3" ] && [ "$(etiketler build/imhex-ornegi-O2/rapor.md)" = "$4" ]
  fi; ok $? "$1: $(tail -n 1 "$out/boz.log" | cut -c1-160)"
}
boz "sahte araç bozulmamış aktarımı kabul eder" "" 0 "observed "
boz "IH3 değişmiş kod baytı" 'd["shdr"][1]["data"][5] ^= 1' 3 "contradicted "
boz "IH3 eksik kod baytı" 'd["shdr"][1]["data"].pop()' 3 "contradicted "
boz "IH3 değişmiş boyut" 'd["shdr"][4]["sh_size"] += 1' 3 "contradicted "
boz "IH3 değişmiş bayrak" 'd["shdr"][2]["sh_flags"]["WRITE"] = 0' 3 "contradicted "
boz "IH3 bilinmeyen bayrak" 'd["shdr"][2]["sh_flags"]["MASKPROC"] = 1' 3 "contradicted "
boz "IH3 değişmiş ad" 'd["shdr"][2]["sh_name"] = d["shdr"][3]["sh_name"]' 3 "contradicted "
boz "IH3 sayı yerine false" 'd["shdr"][0]["sh_addr"] = False' 3 "contradicted "
boz "IH3 sayı yerine ondalık" 'd["shdr"][1]["sh_offset"] = 64.0' 3 "contradicted "
boz "IH3 bayrak yerine true" 'd["shdr"][1]["sh_flags"]["ALLOC"] = True' 3 "contradicted "
boz "IH3 kod baytı yerine false" 'b = d["shdr"][1]["data"]; b[b.index(0)] = False' 3 "contradicted "
boz "IH3 eksik alan" 'del d["shdr"][1]["sh_size"]' 3 "contradicted "
boz "IH3 eksik bölüm" 'd["shdr"].pop()' 3 "contradicted "
boz "IH3 boş kod baytı" 'd["shdr"][1]["data"] = []' 3 "contradicted "
boz "IH1 yarım JSON" 't = t[:-9]' 2

# IH1: gerçek ImHex'in kalıba uyduramadığı girdi ve olmayan kalıp.
red() {   # red AD BEKLENEN KOMUT...
  local ad=$1 neden=$2 rc; shift 2
  "$@" > "$out/red.log" 2>&1; rc=$?
  [ $rc = 2 ] && [ ! -e build/yok.json ] && [ "$(wc -l < "$out/red.log")" = 1 ] &&
    grep -qF -- "$neden" "$out/red.log"; ok $? "$ad: $(cut -c1-160 "$out/red.log")"
}
red "IH1 ELF olmayan dosya" "tamamlanmadı" tools/imhex-aktar.sh KULLANIM.md elf build/yok.json
red "IH1 olmayan kalıp" "kalıp bulunamadı" tools/imhex-aktar.sh KULLANIM.md yokboyle build/yok.json

# IH4: ImHex yok.
rm -rf build/imhex-ornegi-O2; rm "$HOME/reverse-tools"
red "IH4 ImHex yokken" "ImHex bulunamadı" examples/imhex-ornegi.sh O2
[ ! -e build/imhex-ornegi-O2 ]; ok $? "IH4 yarım dizin kalmadı"

# IH5: HOME, geçici dizin ve girdi.
[ "$(find "$HOME" -path "$repo" -prune -o -type f -print | wc -l)" = 0 ]; ok $? "IH5 HOME'a yazılmadı"
[ -z "$(ls -A "$TMPDIR")" ]; ok $? "IH5 geçici dosya kalmadı"
sha256sum --quiet -c "$out/once"; ok $? "IH5 girdiler değişmedi"
[ -z "$(git status --porcelain)" ]; ok $? "çalışma ağacı temiz kaldı"
exit $kusur
