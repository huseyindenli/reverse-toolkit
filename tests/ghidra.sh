#!/bin/bash
# Ghidra kabul testi (S-0048 GH1–GH6).  Gerçek Ghidra ister; tests/usage.sh istemez.
#
#   tests/ghidra.sh OUT        (OUT önceden var olmamalıdır; HEAD sınanır)
set -u
[ $# = 1 ] || { sed -n '4p' "$0" >&2; exit 2; }
kaynak=$(realpath "$(dirname "$0")/..")
deps=$(realpath "${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}")
araclar=$(realpath "$HOME/reverse-tools") || exit 2
unset REVERSE_DEPS REVERSE_GHIDRA REVERSE_JDK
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
# İki iddianın etiketi, sırayla: "birebir aynı" ve "tek fark dolgu".
etiketler() { sed -n 's/^display-label: `\(.*\)`$/\1/p' "$1" | tr '\n' ' '; }
examples/c-ornegi.sh O0 > /dev/null && examples/c-ornegi.sh O2 > /dev/null || exit 2
sha256sum build/c-ornegi-O?/yakalama/ornek.o > "$out/once"

# Kılavuzun Ghidra bloğu, yazıldığı gibi.
awk '$0=="```sh ghidra"{b=1;next} /^```/{b=0} b' KULLANIM.md > "$out/kilavuz.sh"
[ "$(wc -l < "$out/kilavuz.sh")" -ge 2 ]; ok $? "kılavuzda Ghidra komutları bulundu"
bash -eu "$out/kilavuz.sh" > "$out/kilavuz.log" 2>&1; ok $? "kılavuzun Ghidra komutları"
# S-0054-A2 K4: örneğin paketi, iddiaların verilen sahibini taşır.
python3 -I - build/ghidra-ornegi*/paket.json <<'P'
import json, sys
assert sys.argv[1:]
for path in sys.argv[1:]:
    package = json.load(open(path))
    for record in [package["header"], *package["claims"]]:
        assert (record["source-kind"], record["source-id"]) == ("model", "deneme"), path
P
ok $? "K4 iddiaların sahibi model:deneme"
for o in O0 O2; do
  d=build/ghidra-ornegi-$o
  [ "$(cut -f1 $d/ghidra.txt | LC_ALL=C sort -u | tr '\n' ' ')" = "C FUNC INSN PROGRAM SON reverse-ghidra-export/1 " ] &&
    [ "$(grep -c '^FUNC' $d/ghidra.txt)" = 2 ] &&
    grep -q "$(sha256sum < build/c-ornegi-$o/yakalama/ornek.o | cut -c1-64)" $d/ghidra.txt
  ok $? "GH1 $o aktarımı eksiksiz ve doğru nesnenin"
  case $o in O0) b="observed observed " ;; O2) b="contradicted observed " ;; esac
  [ "$(etiketler $d/rapor.md)" = "$b" ]; ok $? "GH2 $o: $b— $(tail -n 1 $d/karsilastirma.txt)"
done

# Sahte Ghidra: hazır bir aktarımı bırakır.  Yalnız betiklerin tepkisini sınar.
sahte=$out/sahte; mkdir -p "$sahte/support"; iyi=$out/iyi.txt
cp build/ghidra-ornegi-O0/ghidra.txt "$iyi"
printf '#!/bin/bash\nwhile [ "$1" != ReverseDisaAktar.java ]; do shift; done\ncp "%s" "$2"\n' \
  "$out/sahte.txt" > "$sahte/support/analyzeHeadless"; chmod +x "$sahte/support/analyzeHeadless"
muhurle() {   # SON satırının özetini, aracın kendisi yazmış gibi yeniler
  sed -i '$d' "$1" && printf 'SON\t%s\t%s\n' "$(grep -c '^FUNC' "$1")" "$(sha256sum < "$1" | cut -c1-64)" >> "$1"
}
boz() {   # boz AD SED BEKLENEN-ÇIKIŞ [ETİKETLER]; 3 beklenirse özet yenilenir
  sed "$2" "$iyi" > "$out/sahte.txt"; rm -rf build/ghidra-ornegi-O0
  if [ "$3" = 3 ] || [ "${5:-}" = muhurlu ]; then muhurle "$out/sahte.txt"; fi
  rm -rf build/ghidra-ornegi-O0
  REVERSE_GHIDRA=$sahte examples/ghidra-ornegi.sh O0 > "$out/boz.log" 2>&1; local rc=$?
  if [ "$3" = 2 ]; then
    [ $rc = 2 ] && [ ! -e build/ghidra-ornegi-O0 ] && [ "$(wc -l < "$out/boz.log")" = 1 ]
  else
    [ $rc = "$3" ] && [ "$(etiketler build/ghidra-ornegi-O0/rapor.md)" = "$4" ]
  fi; ok $? "$1: $(tail -n 1 "$out/boz.log" | cut -c1-160)"
}
hepsi="contradicted contradicted "
boz "sahte araç bozulmamış aktarımı kabul eder" "" 0 "observed observed "
boz "GH3 değişmiş komut baytı" '0,/\tc3\t/s//\tc2\t/' 3 "$hepsi"
boz "GH3 eksik komut" '0,/\tc3\t/{/\tc3\t/d}' 3 "$hepsi"
boz "GH3 fazla komut" '0,/^INSN/s/^INSN.*/&\nINSN\t1\t90\tNOP/' 3 "$hepsi"
boz "GH3 yinelenen komut" '0,/^INSN/s/^INSN.*/&\n&/' 3 "$hepsi"
boz "GH3 değişmiş işlev boyutu" '/^FUNC\ten_buyuk/s/[0-9]*$/99/' 3 "$hepsi"
boz "GH3 değişmiş işlev adı" 's/^FUNC\ten_buyuk/FUNC\tFUN_0/' 3 "$hepsi"
boz "GH1 yarım aktarım" '$d' 2
boz "GH1 bozuk SON satırı" '$s/^SON/SONBOZUK/' 2
boz "GH1 özet tutmuyor: değişmiş C satırı" '0,/^C\t{/s//C\t(/' 2
boz "GH1 özet tutmuyor: değişmiş komut baytı" '0,/\tc3\t/s//\tc2\t/' 2
boz "GH1 C satırları yok, özet geçerli" '/^C\t/d' 2 "" muhurlu
boz "GH1 bir işlevin C satırları yok, özet geçerli" '/^FUNC\tdizi/,$ {/^C\t/d}' 2 "" muhurlu
boz "GH1 başka dosyanın aktarımı, özet geçerli" '/^PROGRAM/s/\t[0-9a-f]\{8\}/\t00000000/' 2 "" muhurlu
# Biçimi bozuk satırlar, özet geçerli (S-0048-A2): dosya bırakılmadan reddedilir.
bicim() { boz "GH1 biçim: $1" "$2" 2 "" muhurlu; }
bicim "okunamayan adres" '0,/^INSN\t0/s//INSN\tx/'
bicim "çıplak C satırı" '0,/^C\t.*/s//C/'
bicim "boş C satırı" '0,/^C\t.*/s//C\t /'
bicim "komut metni yok" '0,/^INSN/s/^\(INSN\t[^\t]*\t[^\t]*\)\t.*/\1/'
bicim "komut metni boş" '0,/^INSN/s/^\(INSN\t[^\t]*\t[^\t]*\t\).*/\1/'
bicim "komutta fazla alan" '0,/^INSN/s/^INSN.*/&\tx/'
bicim "yarım bayt" '0,/^INSN/s/^\(INSN\t[^\t]*\t[0-9a-f]\)/\1a/'
bicim "komut baytları boş" '0,/^INSN/s/^\(INSN\t[^\t]*\t\)[0-9a-f]*/\1/'
bicim "adres başında sıfır" '0,/^INSN\t/s//INSN\t0/'
bicim "işlevde eksik alan" '0,/^FUNC/s/^\(FUNC.*\)\t[0-9]*$/\1/'
bicim "işlevde fazla alan" '0,/^FUNC/s/^FUNC.*/&\t1/'
bicim "adsız işlev" 's/^FUNC\ten_buyuk/FUNC\t/'
bicim "işlev boyutu sayı değil" '/^FUNC\ten_buyuk/s/[0-9]*$/0x1/'
bicim "C satırından sonra komut" '0,/^C\t.*/s//&\nINSN\t0\t90\tNOP/'
bicim "bilinmeyen satır" '0,/^C\t.*/s//&\nNOT\tx/'
bicim "boş satır" '0,/^C\t.*/s//&\n/'
bicim "satır sonunda CR" '0,/^FUNC.*/s//&\r/'
bicim "sürümsüz başlık" '1s/\t.*//'
bicim "PROGRAM satırında dil yok" '/^PROGRAM/s/\t[^\t]*$//'
bicim "UTF-8 olmayan bayt" '0,/^C\t/s//C\t\xff/'
boz "GH1 SON satırında fazla alan" '$s/$/\tx/' 2
boz "GH1 SON sayısı yanlış" '$s/^SON\t2/SON\t3/' 2
boz "GH1 SON'dan sonra satır" '$s/$/\nC\tx/' 2
boz "GH1 boş aktarım" 'd' 2

printf '%s' "$(cat "$iyi")" > "$out/sahte.txt"; rm -rf build/ghidra-ornegi-O0
REVERSE_GHIDRA=$sahte examples/ghidra-ornegi.sh O0 > "$out/boz.log" 2>&1
[ $? = 2 ] && [ ! -e build/ghidra-ornegi-O0 ]; ok $? "GH1 son satır sonu yok"

# GH1: gerçek Ghidra'nın açamadığı girdi.
: > build/bos.o
tools/ghidra-aktar.sh build/bos.o build/bos.txt > "$out/bos.log" 2>&1; rc=$?
[ $rc = 2 ] && [ ! -e build/bos.txt ] && [ "$(wc -l < "$out/bos.log")" = 1 ]
ok $? "GH1 açılamayan program: $(cut -c1-160 "$out/bos.log")"

# GH4: Ghidra yok.
rm -rf build/ghidra-ornegi-O2; rm "$HOME/reverse-tools"
examples/ghidra-ornegi.sh O2 > "$out/yok.log" 2>&1; rc=$?
[ $rc = 2 ] && [ ! -e build/ghidra-ornegi-O2 ] && [ "$(wc -l < "$out/yok.log")" = 1 ] &&
  grep -q 'Ghidra bulunamadı' "$out/yok.log"; ok $? "GH4 Ghidra yokken: $(cat "$out/yok.log")"

# GH5: HOME, geçici dizin ve girdi.
[ "$(find "$HOME" -path "$repo" -prune -o -type f -print | wc -l)" = 0 ]; ok $? "GH5 HOME'a yazılmadı"
[ -z "$(ls -A "$TMPDIR")" ]; ok $? "GH5 geçici dosya kalmadı"
sha256sum --quiet -c "$out/once"; ok $? "GH5 girdiler değişmedi"
[ -z "$(git status --porcelain)" ]; ok $? "çalışma ağacı temiz kaldı"
exit $kusur
