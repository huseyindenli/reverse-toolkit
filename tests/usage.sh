#!/bin/bash
# KULLANIM.md'deki komutları kılavuzdan okuyup temiz bir klonda çalıştırır,
# sonra yardımcı komutların hata yollarını sınar (S-0045 U1–U4).
#
#   tests/usage.sh OUT        (OUT önceden var olmamalıdır; HEAD sınanır)
set -u
[ $# = 1 ] || { sed -n '5p' "$0" >&2; exit 2; }
kaynak=$(realpath "$(dirname "$0")/..")
deps=$(realpath "${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}")
unset REVERSE_DEPS REVERSE_IDDIA_SAHIBI CL_SOURCE_REGISTRY ASDF_OUTPUT_TRANSLATIONS
mkdir "$1" || exit 2
out=$(realpath "$1")
export HOME=$out/home
repo=$HOME/quicklisp/local-projects/reverse
mkdir -p "${repo%/*}"
# Kılavuzun söylediği kurulu Quicklisp ağacı; başka hazırlık verilmez.
mkdir -p "$HOME/quicklisp/dists/quicklisp"
ln -s "$deps" "$HOME/quicklisp/dists/quicklisp/software"
git clone -q --no-hardlinks "$kaynak" "$repo" || exit 2
kusur=0
ok() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "KUSUR $2"; kusur=1; fi; }
blok() { awk -v d="\`\`\`$1" '$0==d{b=1;next} /^```/{b=0} b' "$repo/KULLANIM.md"; }
etiket() { grep -c "^display-label: \`$1\`$" "$2"; }

# Kılavuz: her kabuk satırı, Lisp bloğu ve Emacs bloğu.
blok sh > "$out/kilavuz.sh"
[ "$(wc -l < "$out/kilavuz.sh")" -ge 5 ]; ok $? "kılavuzda kabuk komutları bulundu"
bash -eu "$out/kilavuz.sh" > "$out/kilavuz.log" 2>&1; ok $? "kılavuzun kabuk komutları"
cd "$repo" || exit 2
[ ! -e "$HOME/.cache" ]; ok $? "U5 komutlar HOME altında önbellek açmadı"
blok lisp > "$out/kilavuz.lisp"
sbcl --noinform --non-interactive --no-sysinit --no-userinit --load "$out/kilavuz.lisp" \
  > "$out/lisp.log" 2>&1; ok $? "kılavuzun Lisp bloğu"
cmp build/rapor.md build/rapor-lisp.md; ok $? "U1 rapor.sh = doğrudan public API"
blok elisp > "$out/kilavuz.el"
cat >> "$out/kilavuz.el" <<'L'
(let ((b (seq-find (lambda (b) (eq (buffer-local-value 'major-mode b)
                                   'reverse-ui-artifact-mode))
                   (buffer-list))))
  (with-current-buffer b
    (unless (and buffer-read-only
                 (save-excursion (goto-char (point-min))
                                 (search-forward "RAPOR-ORNEK" nil t)))
      (kill-emacs 1))))
L
emacs -Q --batch -l "$out/kilavuz.el" > "$out/emacs.log" 2>&1; ok $? "kılavuzun Emacs bloğu"
for e in tested contradicted observed hypothesis not-run; do
  [ "$(etiket $e build/rapor.md)" = 1 ]; ok $? "örnek paket: $e etiketi bir kez"
done
for o in O0 O2; do
  [ "$(etiket tested build/c-ornegi-$o/rapor.md)" = 1 ]; ok $? "U3 C örneği $o tested"
done

# U2: hata yolları.  Nonzero çıkış, stderr'de beklenen tek satır, çıktı dosyası yok.
red() {   # red AD BEKLENEN KOMUT...
  local ad=$1 neden=$2 rc; shift 2
  "$@" > "$out/red.out" 2> "$out/red.err"; rc=$?
  [ $rc != 0 ] && [ ! -s "$out/red.out" ] && [ "$(wc -l < "$out/red.err")" = 1 ] &&
    grep -qF -- "$neden" "$out/red.err" && [ ! -e build/yok.md ]; ok $? "$ad: $(head -c 200 "$out/red.err")"
}
red "U2 eksik paket" "paket bulunamadı" tools/rapor.sh build/olmayan.json build/yok.md
echo '{' > "$out/a.json"; red "U2 bozuk JSON" "invalid-json" tools/rapor.sh "$out/a.json" build/yok.md
sed 's/"id": "K1"/"id": "K9"/' examples/paket.json > "$out/b.json"
red "U2 kopuk kanıt" "claims / 0 / evidence-ids / 0" tools/rapor.sh "$out/b.json" build/yok.md
red "U2 eksik argüman" "kullanım:" tools/rapor.sh examples/paket.json
red "U2 olmayan dizin" "çıktı dizini yok" tools/rapor.sh examples/paket.json build/yok/yok.md
once=$(sha256sum build/rapor.md)
red "U2 var olan çıktı" "üzerine yazılmaz" tools/rapor.sh examples/paket.json build/rapor.md
[ -n "$once" ] && [ "$once" = "$(sha256sum build/rapor.md)" ]; ok $? "U2 var olan rapor değişmedi"
red "U3 yanlış düzey" "kullanım:" examples/c-ornegi.sh O3
red "U3 var olan dizin" "çıktı dizini zaten var" examples/c-ornegi.sh O0

# U3: farklı araç sürümü derlemeden önce durur.
mkdir "$out/bin"; printf '#!/bin/sh\necho "binutils=9 gcc-13=9 "\n' > "$out/bin/dpkg-query"
chmod +x "$out/bin/dpkg-query"; mv build/c-ornegi-O0 build/iyi
PATH=$out/bin:$PATH red "U3 farklı araç sürümü" "sözleşmedekinden farklı" examples/c-ornegi.sh O0
[ ! -e build/c-ornegi-O0 ]; ok $? "U3 farklı sürümde çıktı yok"

# U3: bozulmuş yakalama "tested" üretemez.
coz() { sbcl --noinform --non-interactive --no-sysinit --no-userinit \
  --load examples/c-ornegi.lisp --end-toplevel-options \
  "$repo/" "$deps/" "$1"; }
boz() { mkdir "build/$1"; cp -r build/iyi/yakalama "build/$1/"; }
boz bayt; sed -i '0,/\tret/s/c3 /c2 /' build/bayt/yakalama/objdump-[dr].txt
! cmp -s build/{iyi,bayt}/yakalama/objdump-d.txt; ok $? "bozma uygulandı"
coz build/bayt > "$out/bayt.log" 2>&1; [ $? = 3 ]; ok $? "U3 değişmiş bayt: çıkış 3"
tools/rapor.sh build/bayt/paket.json build/bayt/rapor.md > /dev/null
[ "$(etiket contradicted build/bayt/rapor.md)" = 1 ] &&
  [ "$(etiket tested build/bayt/rapor.md)" = 0 ]; ok $? "U3 değişmiş bayt: contradicted"
boz kesik; truncate -s -9 build/kesik/yakalama/nm-S.txt
red "U3 kesik çıktı" "nm-symbols" coz build/kesik
[ ! -e build/kesik/paket.json ]; ok $? "U3 kesik çıktıdan paket yok"

# S-0047: kanıt ekleme.
p=build/inceleme.json
[ "$(etiket observed build/inceleme.md)" = 1 ] &&
  [ "$(etiket contradicted build/inceleme.md)" = 1 ]; ok $? "E1 kılavuz: observed ve contradicted"
grep -q "sha256=$(sha256sum < build/c-ornegi-O2/yakalama/objdump-d.txt | cut -c1-64)" $p
ok $? "E1 kayıtlı özet dosyanınkiyle eş"
atlama() { sed -n "/<$1>:/,/^\$/p" build/c-ornegi-O2/yakalama/objdump-d.txt |
  cut -f3 | grep -cE '^j[^m]'; }
[ "$(atlama en_buyuk)" = 0 ] && [ "$(atlama dizi_toplami)" -gt 0 ]
ok $? "kılavuzdaki iki iddianın hükmü doğru"
ekle() { tools/kanit-ekle.sh "$@"; }
echo bir > build/bir.txt; echo iki > build/iki.txt
cp examples/paket.json build/eski.json
{ ekle build/eski.json build/bir.txt A belirsiz "yeni iddia" &&
  ekle build/eski.json build/iki.txt "B 'x' \"y\"" belirsiz "yeni iddia" &&
  ekle build/eski.json build/iki.txt A celisiyor --version; } > "$out/ekle.log" 2>&1
ok $? "E1 var olan pakete ekleme"
python3 -I - examples/paket.json build/eski.json <<'P'; ok $? "E2 eski kayıtlar aynı, aynı cümle tek iddia"
import json, sys
a, b = (json.load(open(f)) for f in sys.argv[1:])
n = b["claims"][5:]
assert a["header"] == b["header"] and a["runs"] == b["runs"]
assert a["claims"] == b["claims"][:5] and a["evidence"] == b["evidence"][:5]
assert [c["statement"] for c in n] == ["yeni iddia", "--version"]
assert [len(c["evidence-ids"]) for c in n] == [2, 1]
assert b["evidence"][6]["source-id"] == "B 'x' \"y\""
P
once=$(sha256sum $p build/eski.json "$out/a.json")
kirmizi() { red "E3 $1" "$2" tools/kanit-ekle.sh "${@:3}"; }
kirmizi "eksik argüman" "kullanım:" $p build/bir.txt A belirsiz
kirmizi "eksik dosya" "dosya bulunamadı" $p build/yok.txt A belirsiz x
kirmizi "dizin dışı dosya" "altında değil" $p "$out/a.json" A belirsiz x
kirmizi "yanlış hüküm" "hüküm" $p build/bir.txt A evet x
kirmizi "bozuk paket" "invalid-json" "$out/a.json" build/bir.txt A belirsiz x
kirmizi "boş iddia" "statement" $p build/bir.txt A belirsiz ""
kirmizi "yinelenen ekleme" "zaten eklenmiş" build/eski.json build/iki.txt A celisiyor --version
kirmizi "paketin kendisi" "kendisine" $p $p A belirsiz x
kirmizi "bozuk ada yeni paket" "source-id" build/yok.md build/bir.txt "" belirsiz x
kirmizi "satır sonlu hüküm" "hüküm" $p build/bir.txt A $'evet\nhayır' x
kirmizi "satır sonlu eksik dosya" "bulunamadı" $p $'build/yok\nyok' A belirsiz x
red "U2 satır sonlu eksik paket" "bulunamadı" tools/rapor.sh $'build/yok\nyok' build/yok.md
[ "$once" = "$(sha256sum $p build/eski.json "$out/a.json")" ]; ok $? "E3 paketler değişmedi"
# Satır sonuyla biten adlar: kısaltılmış addaki dosyaya dokunulmaz.
n=$'\n'; cp build/eski.json build/ad.json; cp examples/paket.json "build/ad.json$n"
echo baska > build/ad.txt; echo satir > "build/ad.txt$n"
ekle "build/ad.json$n" "build/ad.txt$n" A belirsiz "satır sonlu ad" > "$out/ad.log" 2>&1 &&
  [ "$(wc -l < "$out/ad.log")" = 1 ] && cmp -s build/ad.json build/eski.json &&
  python3 -I - "build/ad.json$n" "$(sha256sum < "build/ad.txt$n" | cut -c1-64)" <<'P'
import json, sys
e = json.load(open(sys.argv[1]))["evidence"][5]
assert e["artifact-refs"] == ["build/ad.txt\n"] and sys.argv[2] in e["detail"]
P
ok $? "E1/E2 satır sonuyla biten adlar"
tools/rapor.sh "build/ad.json$n" "build/ad.md$n" > "$out/ad.log" 2>&1 &&
  [ "$(wc -l < "$out/ad.log")" = 1 ] && [ ! -e build/ad.md ] &&
  grep -q "satır sonlu ad" "build/ad.md$n"; ok $? "U1 satır sonuyla biten adlarla rapor"
for i in 1 2 3 4 5 6; do ekle build/es.json build/bir.txt A belirsiz "iddia $i" & done > /dev/null 2>&1
wait
[ "$(grep -o '"statement":"iddia [1-6]"' build/es.json | sort -u | wc -l)" = 6 ]
ok $? "E4 altı eşzamanlı ekleme"
[ -z "$(find build "$out" -maxdepth 1 -name '*.yeni.*')" ]; ok $? "geçici paket kalmadı"

# E6: başka SBCL sürümünün önbelleği komutu durdurmaz; damga gerçek dizindir.
damga=$(grep -o '"fasl-cache-directory":"[^"]*"' build/c-ornegi-O2/paket.json | cut -d'"' -f4)
[ -n "$damga" ] && [ -n "$(find "$damga" -name 'package.fasl' | head -1)" ]; ok $? "E6 damga: $damga"
baska=$(for s in /usr/bin/sbcl /usr/local/bin/sbcl; do
          [ -x $s ] && [ "$($s --version)" != "$(sbcl --version)" ] && echo $s; done | head -1)
if [ -n "$baska" ]; then
  ln -s "$baska" "$out/bin/sbcl"; mv "$out/bin/dpkg-query" "$out/"
  LC_ALL=C PATH=$out/bin:$PATH tools/kanit-ekle.sh build/baska.json build/bir.txt A belirsiz "ığüşöç" \
    > "$out/baska.log" 2>&1 && grep -q '"statement":"ığüşöç"' build/baska.json
  ok $? "E6 $("$baska" --version) ile ekleme"
else echo "not-run E6 ikinci bir SBCL sürümü yok"; fi

# S-0054-A2: iddianın sahibi.
sahip() {   # sahip PAKET BEKLENEN: başlık ve iddiaların kaynağı, sırayla
  [ "$(python3 -I -c 'import json, sys
p = json.load(open(sys.argv[1]))
print(*(r["source-kind"] + ":" + r["source-id"] for r in [p["header"], *p["claims"]]), sep=", ")' "$1")" = "$2" ]
}
rm -f build/sahip*; s=REVERSE_IDDIA_SAHIBI
ekle build/sahip1.json build/bir.txt A belirsiz "bir" > /dev/null 2>&1 &&
  env $s=model:claude tools/kanit-ekle.sh build/sahip1.json build/bir.txt A belirsiz "iki" > /dev/null 2>&1 &&
  env $s=model:claude tools/kanit-ekle.sh build/sahip1.json build/bir.txt B belirsiz "bir" > /dev/null 2>&1
sahip build/sahip1.json "human:kullanici, human:kullanici, model:claude"; ok $? "K1/K3 varsayılan insan; var olan başlık ve iddia değişmez"
env $s=model:claude tools/kanit-ekle.sh build/sahip2.json build/bir.txt A belirsiz "bir" > /dev/null 2>&1 &&
  env $s="insan:Ayşe Ö: 2" tools/kanit-ekle.sh build/sahip2.json build/bir.txt A belirsiz "iki" > /dev/null 2>&1
sahip build/sahip2.json "model:claude, model:claude, human:Ayşe Ö: 2" &&
  tools/rapor.sh build/sahip2.json build/sahip2.md > /dev/null; ok $? "K1 model ve insan sahipler, rapor"
once=$(sha256sum build/sahip2.json)
for k in claude model model: tool:x human:x :x "" $'model:a\nb' "model:$(printf '%0257d' 0)"; do
  red "K2 geçersiz sahip" "sahib" env $s="$k" tools/kanit-ekle.sh build/sahip2.json build/bir.txt A belirsiz "üç"
done
[ "$once" = "$(sha256sum build/sahip2.json)" ]; ok $? "K2 reddedilen sahip paketi değiştirmez"

# S-0053: boş önbellekle yan yana başlayan raporlar.
fasl=build/fasl
tur() {   # tur SAYI: sekiz raporu yan yana üretir, tekiyle karşılaştırır
  local i; rm -rf "$out/yan"; mkdir "$out/yan"
  for i in 1 2 3 4 5 6 7 8; do
    tools/rapor.sh examples/paket.json "$out/yan/$i.md" > "$out/yan/$i.log" 2>&1 &
  done; wait
  for i in 1 2 3 4 5 6 7 8; do cmp -s build/rapor.md "$out/yan/$i.md" || return 1; done
}
for t in 1 2 3; do rm -rf "$fasl"; tur; ok $? "L1 boş önbellek, 8 eşzamanlı rapor, tur $t"; done
kilit=$(find "$fasl" -maxdepth 1 -name '*.kilit')
[ -f "$kilit" ]; ok $? "L2 kilit dosyası önbelleğin yanında"
# Kilidi tutan süreç öldürülünce bekleyen rapor ilerler.
[ -z "$kilit" ] || {
  python3 -I -c 'import fcntl, sys, time
f = open(sys.argv[1], "r+"); fcntl.lockf(f, fcntl.LOCK_EX); print("tutuldu", flush=True); time.sleep(60)' \
    "$kilit" > "$out/tutan.log" & tutan=$!
  until [ -s "$out/tutan.log" ]; do sleep 0.1; done
  tools/rapor.sh examples/paket.json "$out/bekleyen.md" > /dev/null 2>&1 & bekleyen=$!
  sleep 3; [ ! -e "$out/bekleyen.md" ]; ok $? "L2 kilit tutulurken yükleme bekler"
  kill -9 $tutan; wait $bekleyen; ok $? "L2 tutan süreç ölünce rapor üretilir"
  chmod a-w "$fasl"; rm -f "$kilit" 2> /dev/null; chmod a-w "$kilit"
  tools/rapor.sh examples/paket.json "$out/salt.md" > "$out/salt.log" 2>&1 && cmp -s build/rapor.md "$out/salt.md"
  ok $? "L3 kilit açılamazken rapor"; chmod u+w "$fasl" "$kilit"
}

# U5: HOME altında klon ve Lisp bloğunun olağan ASDF önbelleği dışında dosya yok.
[ "$(find "$HOME" \( -path "$repo" -o -path "$HOME/.cache/common-lisp" \) -prune \
      -o -type f -print | wc -l)" = 0 ]; ok $? "U5 HOME altında başka dosya yok"
[ -z "$(git status --porcelain)" ]; ok $? "çalışma ağacı temiz kaldı"
exit $kusur
