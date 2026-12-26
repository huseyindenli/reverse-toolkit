"""Ghidra aktarımını binutils yakalamasıyla karşılaştırır (examples/ghidra-ornegi.sh).

    python3 -I examples/ghidra-karsilastir.py YAKALAMA GHIDRA.txt

İki kaynağı da aynı listeye indirir: işlevler (ad, adres, boyut) ve işlevlerin
içindeki komutlar (adres, baytlar).  Farkları yazar.  Çıkış:
  0  listeler birebir aynı
  1  tek fark, binutils'in işlev boyutuna saydığı NOP dolgusu
  3  başka fark var ya da aktarım okunamıyor
  2  binutils yakalaması okunamadı
"""
import pathlib
import re
import sys

NOP = re.compile(r"(?:(?:data16|cs) )*nop[wl]?(?: |$)|xchg +%ax,%ax$")


def binutils(capture):
    functions = [(m[3], int(m[1], 16), int(m[2], 16)) for m in re.finditer(
        r"^([0-9a-f]{16}) ([0-9a-f]{16}) [tT] (\S+)$",
        (capture / "nm-S.txt").read_text("ascii"), re.M)]
    rows = [(int(m[1], 16), m[2].replace(" ", ""), m[3]) for m in re.finditer(
        r"^ *([0-9a-f]+):\t((?:[0-9a-f]{2} )+) *\t(.*)$",
        (capture / "objdump-d.txt").read_text("ascii"), re.M)]
    rows = [r for r in rows if any(a <= r[0] < a + n for _, a, n in functions)]
    return functions, [r[:2] for r in rows], {r[:2] for r in rows if NOP.match(r[2])}


def ghidra(path):
    rows = [line.split("\t") for line in path.read_bytes().decode("utf-8").split("\n")[:-1]]
    if rows[0][0] != "reverse-ghidra-export/1" or rows[-1][0] != "SON":
        raise ValueError("aktarım eksik")
    functions = [(r[1], int(r[3], 16), int(r[4])) for r in rows if r[0] == "FUNC"]
    if len(functions) != int(rows[-1][1]):
        raise ValueError("işlev sayısı tutmuyor")
    if {r[2] for r in rows if r[0] == "FUNC"} != {".text"}:
        raise ValueError("yalnız .text bölümü karşılaştırılır")
    return functions, [(int(r[1], 16), r[2]) for r in rows if r[0] == "INSN"]


def only_padding(left, right, nops):
    """Tek fark, işlev içindeki NOP'lar ve onların boyutu mu?"""
    extra = set(left[1]) - set(right[1])
    if not extra <= nops or len(left[1]) - len(extra) != len(right[1]):
        return False
    if set(right[1]) - set(left[1]):
        return False
    padded = [(name, start, size - sum(len(h) // 2 for a, h in extra
                                       if start <= a < start + size))
              for name, start, size in left[0]]
    return sorted(padded) == sorted(right[0])


def main():
    try:
        *left, nops = binutils(pathlib.Path(sys.argv[1]))
        if not left[0] or not left[1]:
            raise ValueError("binutils listesi boş")
    except (OSError, ValueError, IndexError) as error:
        print(f"ghidra-karsilastir: {error}", file=sys.stderr)
        return 2
    try:
        right = ghidra(pathlib.Path(sys.argv[2]))
    except (OSError, ValueError, IndexError) as error:
        print(f"FARKLI: Ghidra aktarımı okunamadı: {error}")
        return 3
    for name, a, b in zip(("işlev", "komut"), left, right):
        for tool, x, y in (("binutils", a, b), ("Ghidra", b, a)):
            for row in sorted(set(x) - set(y)):
                print(f"yalnız {tool}: {name} {' '.join(map(str, row))}")
    if [sorted(x) for x in left] == [sorted(x) for x in right]:
        status, text = 0, "birebir aynı"
    elif only_padding(left, right, nops):
        status, text = 1, "tek fark NOP dolgusu"
    else:
        status, text = 3, "FARKLI"
    print(f"{text}: binutils {len(left[0])} işlev, {len(left[1])} komut; "
          f"Ghidra {len(right[0])} işlev, {len(right[1])} komut")
    return status


sys.exit(main())
