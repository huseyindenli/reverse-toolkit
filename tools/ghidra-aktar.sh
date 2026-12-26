#!/bin/bash
# Bir programı Ghidra'nın komut satırı kipinde açar; işlevleri, komutları ve
# decompiler yorumunu metin dosyasına aktarır.  Programı çalıştırmaz.
#
#   tools/ghidra-aktar.sh PROGRAM ÇIKTI.txt
#
# Ghidra ve JDK 25 kurulumları: REVERSE_GHIDRA (varsayılan
# ~/reverse-tools/ghidra/ghidra_*) ve REVERSE_JDK (varsayılan ~/reverse-tools/jdk).
# Yalnız incelemeye izniniz olan programlarda kullanın.
set -u
dur() { echo "ghidra-aktar: ${1//[[:cntrl:]]/?}" >&2; exit 2; }
[ $# = 2 ] || dur "kullanım: tools/ghidra-aktar.sh PROGRAM ÇIKTI.txt"
[ -f "$1" ] && [ -r "$1" ] || dur "program bulunamadı veya okunamıyor: $1"
[ ! -e "$2" ] && [ ! -L "$2" ] || dur "çıktı zaten var, üzerine yazılmaz: $2"
[ -d "$(dirname -- "$2")" ] || dur "çıktı dizini yok: $2"
ghidra=${REVERSE_GHIDRA:-$(printf '%s\n' "$HOME"/reverse-tools/ghidra/ghidra_* | sort -V | tail -n 1)}
jdk=${REVERSE_JDK:-$HOME/reverse-tools/jdk}
[ -x "$ghidra/support/analyzeHeadless" ] || dur "Ghidra bulunamadı: $ghidra"
[ -x "$jdk/bin/javac" ] || dur "JDK bulunamadı: $jdk"
betik=$(realpath "$(dirname "$0")/ghidra") || exit 2

# Ghidra ayar, önbellek ve proje dosyalarını yalnız bu geçici dizine yazar.
is=$(mktemp -d) || exit 2
trap 'rm -rf "$is"' EXIT
mkdir "$is/home" "$is/proje" "$is/tmp"
cp -- "$1" "$is/program" || dur "program okunamadı: $1"
env HOME="$is/home" XDG_CONFIG_HOME="$is/home/config" XDG_CACHE_HOME="$is/home/cache" \
    XDG_DATA_HOME="$is/home/data" TMPDIR="$is/tmp" JAVA_HOME="$jdk" PATH="$jdk/bin:$PATH" \
    GHIDRA_HEADLESS_JAVA_OPTIONS="-Duser.home=$is/home -Djava.io.tmpdir=$is/tmp" \
    "$ghidra/support/analyzeHeadless" "$is/proje" reverse -import "$is/program" \
    -scriptPath "$betik" -postScript ReverseDisaAktar.java "$is/aktarim" \
    -deleteProject -analysisTimeoutPerFile 300 > "$is/gunluk" 2>&1 9>&-
durum=$?
# analyzeHeadless betik hatasında da 0 dönebilir; ölçüt eksiksiz aktarımdır: her
# satır tam olarak ReverseDisaAktar.java'nın yazdığı biçimde, program bu program,
# her işlevin C satırları var, SON'daki sayı ve özet doğru.
tam() {
  python3 -I - "$is/aktarim" "$is/program" 2>/dev/null <<'P'
import hashlib, pathlib, re, sys
data, program = (pathlib.Path(p).read_bytes() for p in sys.argv[1:])
digest = hashlib.sha256(program).hexdigest()
field, number = r"[^\t\r\n]*[^\s][^\t\r\n]*", r"(?:0|[1-9a-f][0-9a-f]*)"
form = {name: re.compile(name + r"\t" + rest) for name, rest in {
    "reverse-ghidra-export/1": field,
    "PROGRAM": rf"{field}\t{digest}\t{field}",
    "FUNC": rf"{field}\t{field}\t{number}\t[1-9][0-9]*",
    "INSN": rf"{number}\t(?:[0-9a-f]{{2}})+\t{field}",
    "C": r"[^\r\n]*[^\s][^\r\n]*",
    "SON": r"(0|[1-9][0-9]*)\t([0-9a-f]{64})"}.items()}
follows = {"FUNC": ("PROGRAM", "C"), "INSN": ("FUNC", "INSN"), "C": ("FUNC", "INSN", "C"),
           "SON": ("PROGRAM", "C"), "PROGRAM": ("reverse-ghidra-export/1",),
           "reverse-ghidra-export/1": (None,)}
*lines, rest = data.decode("utf-8").split("\n")
before, count = None, 0
for line in lines:
    name = line.split("\t")[0]
    match = form[name].fullmatch(line)
    if not match or before not in follows[name]:
        sys.exit(1)
    before, count = name, count + (name == "FUNC")
body = data[:data.rindex(b"SON\t")]
sys.exit(rest != "" or before != "SON" or int(match[1]) != count
         or match[2] != hashlib.sha256(body).hexdigest())
P
}
if [ $durum != 0 ] || ! tam; then
  dur "aktarım tamamlanmadı (çıkış $durum): $(grep -m 1 -E 'ERROR|Exception' "$is/gunluk")"
fi
(set -C; cat "$is/aktarim" > "$2") 2>/dev/null || dur "çıktı yazılamadı: $2"
echo "aktarıldı: $(tail -n 1 "$is/aktarim" | cut -f2) işlev"
