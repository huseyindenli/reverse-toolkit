#!/bin/bash
# ACL2 kabul testi (S-0051 AC1–AC5).  Gerçek ACL2 ister; tests/usage.sh istemez.
#
#   tests/acl2.sh OUT        (OUT önceden var olmamalıdır; HEAD sınanır)
set -u
[ $# = 1 ] || { sed -n '4p' "$0" >&2; exit 2; }
kaynak=$(realpath "$(dirname "$0")/..")
deps=$(realpath "${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}")
araclar=$(realpath "$HOME/reverse-tools") || exit 2
unset REVERSE_DEPS REVERSE_ACL2 REVERSE_ACL2_SURE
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
d=build/acl2-ornegi kitap=proofs/siniflandirma.lisp
teoremler=(rv-proved-is-earned rv-tested-is-earned rv-observed-is-earned
  rv-contradiction-is-never-hidden rv-order-and-repetition-do-not-matter
  rv-models-alone-stay-hypothesis rv-models-do-not-change-technical-results
  rv-gated-input-always-has-a-label)

# Kılavuzun ACL2 bloğu, yazıldığı gibi.
awk '$0=="```sh acl2"{b=1;next} /^```/{b=0} b' KULLANIM.md > "$out/kilavuz.sh"
[ -s "$out/kilavuz.sh" ]; ok $? "kılavuzda ACL2 komutu bulundu"
bash -eu "$out/kilavuz.sh" > "$out/kilavuz.log" 2>&1; ok $? "kılavuzun ACL2 komutu"
# S-0054-A2 K4: örneğin paketi, iddiaların verilen sahibini taşır.
python3 -I - build/acl2-ornegi*/paket.json <<'P'
import json, sys
assert sys.argv[1:]
for path in sys.argv[1:]:
    package = json.load(open(path))
    for record in [package["header"], *package["claims"]]:
        assert (record["source-kind"], record["source-id"]) == ("model", "deneme"), path
P
ok $? "K4 iddiaların sahibi model:deneme"
{ echo reverse-acl2/1; echo "arac ACL2 Version 8.7"
  echo "kitap-sha256 $(sha256sum < $kitap | cut -c1-64)"
  printf 'teorem %s\n' "${teoremler[@]}"; echo "SON 8"; } | cmp -s - $d/ispat.txt
ok $? "AC1 sekiz teorem ispatlandı: $(sed -n 2p $d/ispat.txt)"
grep -q "^aynı: 179810 karşılaştırma" $d/karsilastirma.txt; ok $? "AC3 $(head -n 1 $d/karsilastirma.txt)"
[ "$(etiketler $d/rapor.md)" = "tested proved proved proved proved proved " ]
ok $? "AC5 etiketler: $(etiketler $d/rapor.md)"
[ "$(grep -c 'uyumu ispatlanmadı, yalnız sınandı' $d/rapor.md)" -ge 5 ]; ok $? "AC5 rapor varsayımı gösterir"

red() {   # red AD BEKLENEN KOMUT...
  local ad=$1 neden=$2 rc log; shift 2; log=$(mktemp "$out/red.XXXXXX")
  "$@" > "$log" 2>&1; rc=$?
  [ $rc = 2 ] && [ -z "$(ls build | grep '^yok')" ] && [ "$(wc -l < "$log")" = 1 ] &&
    grep -qF -- "$neden" "$log"; ok $? "$ad: $(cut -c1-170 "$log")"
}
# Bağımsız denemeler dörder dörder koşar; çıktıları sırayla basılır.
es=0
yanda() {
  es=$((es + 1)); while [ "$(jobs -rp | wc -l)" -ge 4 ]; do wait -n; done
  "$@" > "$out/es.$(printf %02d $es)" 2>&1 &
}
topla() { wait; cat "$out"/es.??; ! grep -q '^KUSUR' "$out"/es.?? &&
  [ "$(cat "$out"/es.?? | grep -c '^ok')" = "$1" ]; ok $? "yan yana koşan $1 deneme tamam"; }
kitapla() {   # kitapla AD BEKLENEN KİTAP-GÖVDESİ
  local k; k=$(mktemp "$out/k.XXXXXX"); printf '(in-package "ACL2")\n%s\n' "$3" > "$k"
  red "AC2 $1" "$2" tools/acl2-ispatla.sh "$k" "build/yok-${k##*.}" x
}
yanda kitapla "yanlış teorem" "sertifikalanmadı" '(defthm x (equal (car a) a) :rule-classes nil)'
yanda kitapla "skip-proofs" "sertifikalanmadı" '(skip-proofs (defthm x (equal (car a) a) :rule-classes nil))'
yanda kitapla "aksiyom" "sertifikalanmadı" '(defaxiom x (equal (car a) a) :rule-classes nil)'
yanda kitapla "güven etiketi" "sertifikalanmadı" '(defttag :x) (defthm x (equal a a) :rule-classes nil)'
yanda kitapla "yerel teorem" "ispatlanmış teorem yok: x" '(local (defthm x (equal a a) :rule-classes nil))'
yanda kitapla "teorem yerine tanım" "ispatlanmış teorem yok: x" '(defun x (a) a)'
yanda kitapla "bozuk kitap" "sertifikalanmadı" '(defthm x'
red "AC2 geçersiz teorem adı" "teorem adı geçersiz" tools/acl2-ispatla.sh $kitap build/yok.txt 'x) (quit'
red "AC2 olmayan kitap" "kitap bulunamadı" tools/acl2-ispatla.sh yok.lisp build/yok.txt x

# AC4: modelin mutantları.  Her biri ispatı ve karşılaştırmayı düşürmelidir.
karsilastir() {
  sbcl --noinform --non-interactive --no-sysinit --no-userinit --load examples/acl2-karsilastir.lisp \
    --end-toplevel-options "$repo/" "$deps/" "$1" 2>&1
}
karsilastir $kitap > "$out/kars.log"; ok $? "AC4 bozulmamış model karşılaştırmadan geçer"
model() {   # model AD ESKİ YENİ
  local m; m=$(mktemp "$out/m.XXXXXX")
  python3 -I - $kitap "$m" "$2" "$3" <<'P' || return 2
import sys
s = open(sys.argv[1]).read()
assert s.count(sys.argv[3]) == 1, sys.argv[3]
open(sys.argv[2], "w").write(s.replace(sys.argv[3], sys.argv[4]))
P
  red "AC4 model, $1: ispat" "sertifikalanmadı" tools/acl2-ispatla.sh "$m" "build/yok-${m##*.}" "${teoremler[@]}"
  karsilastir "$m" > "$m.log"; [ $? = 3 ]; ok $? "AC4 model, $1: karşılaştırma: $(head -n 1 "$m.log" | cut -c1-120)"
}
yanda model "destek çelişkiyi örter" "((consp contradicted)" "((and (consp contradicted) (atom supported))"
yanda model "tür ilk kanıttan alınır" "(list (rv-first-kind supported '(:proof :test :observation))" \
  "(list (car (car supported))"
yanda model "context'siz proved" "(not (equal context :complete-with-assumptions)))
               (and (equal kind :claim-only) (equal execution :ran))" "nil)
               (and (equal kind :claim-only) (equal execution :ran))"
yanda model "yapay zekâ hükmü destek sayılır" "((rv-ran-model-p l) (list :model-assessment :ran :inconclusive))" \
  "((rv-ran-model-p l) (list :model-assessment :ran :supported))"
topla 15

# AC4: gerçek kodun mutantları (klonda commit edilir).  İspatlar kayda girmez.
kod() {   # kod AD DOSYA ESKİ YENİ
  python3 -I - "$2" "$3" "$4" <<'P' || exit 2
import sys
s = open(sys.argv[1]).read()
assert s.count(sys.argv[2]) == 1, sys.argv[2]
open(sys.argv[1], "w").write(s.replace(sys.argv[2], sys.argv[3]))
P
  rm -rf $d; git -c user.name=t -c user.email=t@t.invalid commit -qam mutant
  examples/acl2-ornegi.sh > "$out/kod.log" 2>&1
  [ $? = 3 ] && [ "$(etiketler $d/rapor.md)" = "contradicted " ]
  ok $? "AC4 kod, $1: $(tail -n 1 "$out/kod.log" | cut -c1-120)"
  git reset -q --hard HEAD~1
}
kod "destek çelişkiyi örter" src/classify.lisp "(cond (contradicted
" "(cond ((and contradicted (null supported))
"
kod "öncelik sırası" src/classify.lisp "(first-kind-by-priority supported '(:proof :test :observation))" \
  "(first-kind-by-priority supported '(:test :proof :observation))"
kod "etiket satırı" src/labels.lisp "       :tested)" "       :observed)"
kod "geçerli biçimler" src/records.lisp \
  "(unless (eq execution :ran) (add :record :observation-must-be-ran))" "(progn)"

# Kayıt exact commit taşır: değişmiş kaynakla üretilmez.
rm -rf $d; echo >> src/labels.lisp
red "commit edilmemiş kaynak" "HEAD'den farklı" examples/acl2-ornegi.sh; git checkout -q src/labels.lisp

# AC5: ACL2 yok; karşılaştırma onsuz çalışır.
rm "$HOME/reverse-tools"
red "AC5 ACL2 yokken" "ACL2 bulunamadı" examples/acl2-ornegi.sh
[ ! -e $d ]; ok $? "AC5 yarım dizin kalmadı"
karsilastir $kitap > "$out/kars.log"; ok $? "AC5 karşılaştırma ACL2'siz çalışır"
[ "$(find "$HOME" -path "$repo" -prune -o -type f -print | wc -l)" = 0 ]; ok $? "HOME'a yazılmadı"
[ -z "$(ls -A "$TMPDIR")" ]; ok $? "geçici dosya kalmadı"
[ -z "$(git status --porcelain)" ]; ok $? "çalışma ağacı temiz kaldı"
exit $kusur
