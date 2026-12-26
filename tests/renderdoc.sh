#!/bin/bash
# RenderDoc kabul testi (S-0050 RD1–RD5).  Gerçek RenderDoc ister; tests/usage.sh istemez.
#
#   tests/renderdoc.sh OUT        (OUT önceden var olmamalıdır; HEAD sınanır)
set -u
[ $# = 1 ] || { sed -n '4p' "$0" >&2; exit 2; }
kaynak=$(realpath "$(dirname "$0")/..")
deps=$(realpath "${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}")
araclar=$(realpath "$HOME/reverse-tools") || exit 2
unset REVERSE_DEPS REVERSE_RENDERDOC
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
# RenderDoc HOME'a değil parola kaydındaki ev dizinine yazar; gerçek yerler izlenir.
ev=$(getent passwd "$(id -u)" | cut -d: -f6)
izler() { stat -c '%n %Y %s' "$ev/.renderdoc" "$ev"/.renderdoc/* /tmp/RenderDoc /tmp/RenderDoc/* 2>/dev/null; }
izler > "$out/once"

# Kılavuzun RenderDoc bloğu, yazıldığı gibi.
awk '$0=="```sh renderdoc"{b=1;next} /^```/{b=0} b' KULLANIM.md > "$out/kilavuz.sh"
[ -s "$out/kilavuz.sh" ]; ok $? "kılavuzda RenderDoc komutu bulundu"
bash -eu "$out/kilavuz.sh" > "$out/kilavuz.log" 2>&1; ok $? "kılavuzun RenderDoc komutu"
# S-0054-A2 K4: örneğin paketi, iddiaların verilen sahibini taşır.
python3 -I - build/renderdoc-ornegi*/paket.json <<'P'
import json, sys
assert sys.argv[1:]
for path in sys.argv[1:]:
    package = json.load(open(path))
    for record in [package["header"], *package["claims"]]:
        assert (record["source-kind"], record["source-id"]) == ("model", "deneme"), path
P
ok $? "K4 iddiaların sahibi model:deneme"
d=build/renderdoc-ornegi
[ "$(etiketler $d/rapor.md)" = "observed " ] &&
  grep -q '^aynı: program 2 gölgelendirici, 4 çağrı;' $d/karsilastirma.txt
ok $? "RD2: $(tail -n 1 $d/karsilastirma.txt)"
[ -s $d/kare.rdc ] && [ "$(head -c 4 $d/kare.rdc)" = RDOC ]; ok $? "RD1 yakalama dosyası yazıldı"
grep -q '"source-id":"RenderDoc [0-9]' $d/paket.json; ok $? "araç sürümü kayıtlı"
[ "$(grep -c '^PIKSEL' $d/program.txt)" = 2 ] &&
  grep -qx 'PIKSEL 3 8 ff0000ff' $d/program.txt && grep -qx 'PIKSEL 12 8 4080bfff' $d/program.txt
ok $? "örnek gerçekten çizdi (program kendi okudu)"

# Sahte dönüştürücü: gerçek yakalama, bozulmuş çağrı listesi.
gercek=$(printf '%s\n' "$HOME"/reverse-tools/renderdoc/renderdoc_* | tail -n 1)
sahte=$out/renderdoc_sahte; mkdir -p "$sahte/bin"
ln -s "$gercek/lib" "$gercek/include" "$sahte/"
cp $d/kare.xml "$out/iyi.xml"
printf '#!/bin/bash\nwhile [ "$1" != -o ]; do shift; done\ncat "%s" > "$2"\n' \
  "$out/sahte.xml" > "$sahte/bin/renderdoccmd"; chmod +x "$sahte/bin/renderdoccmd"
boz() {   # boz AD PYTHON BEKLENEN-ÇIKIŞ [ETİKETLER]   (t: XML metni, r(eski, yeni): bir kez değiştir)
  python3 -I - "$out/iyi.xml" "$out/sahte.xml" "$2" <<'P' || exit 2
import re, sys
v = {"t": open(sys.argv[1]).read(), "re": re}
def r(old, new):
    assert old in v["t"], old
    v["t"] = v["t"].replace(old, new, 1)
v["r"] = r
exec(sys.argv[3], v)
open(sys.argv[2], "w").write(v["t"])
P
  rm -rf $d
  REVERSE_RENDERDOC=$sahte examples/renderdoc-ornegi.sh > "$out/boz.log" 2>&1; local rc=$?
  if [ "$3" = 2 ]; then
    [ $rc = 2 ] && [ ! -e $d ] && [ "$(wc -l < "$out/boz.log")" = 1 ]
  else
    [ $rc = "$3" ] && [ "$(etiketler $d/rapor.md)" = "$4" ]
  fi; ok $? "$1: $(tail -n 1 "$out/boz.log" | cut -c1-160)"
}
cagri='re.search(r"\t\t<chunk [^>]*name=\"glClear\".*?</chunk>\n", t, re.S)[0]'
boz "sahte araç bozulmamış listeyi kabul eder" "" 0 "observed "
boz "RD3 değişmiş argüman" 'r(">0.75</float>", ">0.7</float>")' 3 "contradicted "
boz "RD3 çok az değişmiş argüman" 'r(">0.75</float>", ">0.7500001</float>")' 3 "contradicted "
boz "RD3 değişmiş çizim türü değeri" 'r("string=\"GL_TRIANGLE_STRIP\">5<", "string=\"GL_TRIANGLE_STRIP\">4<")' 3 "contradicted "
boz "RD3 değişmiş argüman adı" 'r("name=\"first\"", "name=\"last\"")' 3 "contradicted "
boz "RD3 fazladan gizli argüman" 'r("<array name=\"DebugMessages\" typename=\"DebugMessage\" hidden=\"true\" />", "<int name=\"y\" hidden=\"true\">1</int>")' 3 "contradicted "
boz "RD3 iki kare başlangıcı" 'r("Internal::Frame Metadata", "Internal::Beginning of Capture")' 3 "contradicted "
boz "RD3 başlangıcı olmayan kare" 'r("Internal::Beginning of Capture", "Internal::Frame Metadata")' 3 "contradicted "
boz "RD3 iki kare sonu" 'r("Internal::Context Configuration", "Internal::End of Capture")' 3 "contradicted "
boz "RD3 değişmiş çizim türü" 'r("string=\"GL_TRIANGLE_STRIP\"", "string=\"GL_TRIANGLES\"")' 3 "contradicted "
boz "RD3 eksik çağrı" "r($cagri, '')" 3 "contradicted "
boz "RD3 yinelenen çağrı" "r($cagri, $cagri * 2)" 3 "contradicted "
boz "RD3 değişmiş sıra" "c = $cagri; r(c, ''); i = t.index('<chunk', t.index('name=\"glClearColor\"') - 60); i = t.rindex('\t\t<chunk', 0, i + 1); t = t[:i] + c + t[i:]" 3 "contradicted "
boz "RD3 değişmiş gölgelendirici" 'r("vec4(1.0, 0.0", "vec4(0.0, 0.0")' 3 "contradicted "
boz "RD1 yarım çağrı listesi" 't = t[:-9]' 2

# RD1: başarısız, yakalama yapmayan ve çalıştırılamayan program.
red() {   # red AD BEKLENEN KOMUT...
  local ad=$1 neden=$2 rc; shift 2
  "$@" > "$out/red.log" 2>&1; rc=$?
  [ $rc = 2 ] && [ ! -e build/yok ] && [ "$(wc -l < "$out/red.log")" = 1 ] &&
    grep -qF -- "$neden" "$out/red.log"; ok $? "$ad: $(cut -c1-160 "$out/red.log")"
}
red "RD1 başarısız program" "program başarısız" tools/renderdoc-yakala.sh /bin/false build/yok
red "RD1 yakalama yapmayan program" "bir yakalama bekleniyordu" tools/renderdoc-yakala.sh /bin/true build/yok
red "RD1 olmayan program" "program bulunamadı" tools/renderdoc-yakala.sh build/program-yok build/yok

# RD1: çıktı yeri son anda başka bir dizine bağlanırsa oradaki dosyalar korunur.
mkdir "$out/baska" "$out/yol"; echo eski > "$out/baska/kare.rdc"
printf '#!/bin/bash\nif [ "$2" = "%s" ]; then rm -rf "$2"; fi\n/usr/bin/mkdir "$@" && if [ "$2" = "%s" ]; then rmdir "$2" && ln -s "%s" "$2"; fi\n' \
  "$out/hedef" "$out/hedef" "$out/baska" > "$out/yol/mkdir"
printf '#!/bin/bash\n[ "${!#}" != "%s" ] || ln -s "%s" "%s"\nexec /usr/bin/mv "$@"\n' \
  "$out/hedef" "$out/baska" "$out/hedef" > "$out/yol/mv"
chmod +x "$out/yol/"*
gcc -I"$gercek/include" examples/renderdoc-ornegi.c -o "$out/ornek" -lEGL -lGL -ldl
PATH=$out/yol:$PATH tools/renderdoc-yakala.sh "$out/ornek" "$out/hedef" > "$out/hedef.log" 2>&1; rc=$?
[ $rc = 2 ] && [ -L "$out/hedef" ] && [ "$(ls "$out/baska")" = kare.rdc ] && [ "$(cat "$out/baska/kare.rdc")" = eski ] &&
  [ -z "$(find "$out" -maxdepth 1 -name '.*' ! -name . -print)" ]
ok $? "RD1 araya giren dizinin üzerine yazılmaz: $(tail -n 1 "$out/hedef.log")"

# RD5: sınırın kendisi.  Aynı işler sınırsız yapılabilir, sınır altında yapılamaz.
mkdir "$out/acik" "$out/kapali"
kapi='import socket; socket.socket().bind(("127.0.0.1", 0))'
s() { python3 -I tools/sinirla.py "$out/acik" "$@" > /dev/null 2>&1; }
yaz() { bash -c 'echo yeni > "$1"' - "$1"; }; export -f yaz
echo eski > "$out/kapali/a"; ! s bash -c 'yaz "$1"' - "$out/kapali/b" && ! s bash -c 'yaz "$1"' - "$out/kapali/a" &&
  ! s rm "$out/kapali/a" && ! s mv "$out/kapali/a" "$out/acik/" &&
  [ "$(ls "$out/kapali")" = a ] && [ "$(cat "$out/kapali/a")" = eski ]; ok $? "RD5 sınır dışına yazılamaz"
touch "$out/kapali/a"; once=$(stat -c '%a %Y' "$out/kapali/a")
ustveri='import os, sys, ctypes
p = sys.argv[1]; fd = os.open(p, os.O_RDONLY); kalan = []
for ad, f in {"chmod": lambda: os.chmod(p, 0o600), "fchmod": lambda: os.fchmod(fd, 0o600),
              "chown": lambda: os.chown(p, os.getuid(), os.getgid()),
              "utime": lambda: os.utime(p, (1, 1)), "futime": lambda: os.utime(fd, (1, 1)),
              "setxattr": lambda: os.setxattr(p, "user.a", b"1")}.items():
    try: f(); kalan.append(ad)
    except PermissionError: pass
print(*kalan); sys.exit(bool(kalan))'
python3 -I tools/sinirla.py "$out/acik" python3 -I -c "$ustveri" "$out/kapali/a" > "$out/ustveri.log" 2>&1 &&
  [ "$(stat -c '%a %Y' "$out/kapali/a")" = "$once" ]
ok $? "RD5 izin, sahip, zaman ve ek öznitelik değiştirilemez: $(tail -n 1 "$out/ustveri.log")"
s bash -c 'yaz "$1"' - "$out/acik/a" && [ "$(cat "$out/acik/a")" = yeni ]; ok $? "RD5 verilen dizine yazılır"
python3 -I -c "$kapi" && ! s python3 -I -c "$kapi"; ok $? "RD5 TCP kapısı açılamaz"
python3 -I tools/sinirla.py "$out/yok" touch "$out/kapali/c" 2> "$out/sinir.log"
[ $? = 126 ] && [ ! -e "$out/kapali/c" ] && [ "$(wc -l < "$out/sinir.log")" = 1 ]
ok $? "RD5 sınır kurulamazsa program başlamaz: $(cat "$out/sinir.log")"

# RD4: RenderDoc yok.
rm -rf $d; rm "$HOME/reverse-tools"
red "RD4 RenderDoc yokken" "RenderDoc bulunamadı" examples/renderdoc-ornegi.sh
[ ! -e $d ]; ok $? "RD4 yarım dizin kalmadı"

# RD5: gerçek ev dizini, /tmp/RenderDoc, HOME ve geçici dizin.
izler | cmp -s - "$out/once"; ok $? "RD5 $ev/.renderdoc ve /tmp/RenderDoc değişmedi"
[ "$(find "$HOME" -path "$repo" -prune -o -type f -print | wc -l)" = 0 ]; ok $? "RD5 HOME'a yazılmadı"
[ -z "$(ls -A "$TMPDIR")" ]; ok $? "RD5 geçici dosya kalmadı"
[ -z "$(git status --porcelain)" ]; ok $? "çalışma ağacı temiz kaldı"
exit $kusur
