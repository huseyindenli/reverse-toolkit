"""ImHex'in ELF aktarımını binutils yakalamasıyla karşılaştırır (examples/imhex-ornegi.sh).

    python3 -I examples/imhex-karsilastir.py YAKALAMA IMHEX.json

Bölüm tablosunu readelf'inkiyle, çalıştırılabilir bölümlerin baytlarını
objcopy'ninkiyle karşılaştırır.  Çıkış: 0 aynı, 3 farklı ya da ImHex aktarımı
okunamıyor, 2 binutils yakalaması okunamadı.
"""
import json
import pathlib
import re
import sys
from urllib.parse import unquote_to_bytes

FLAGS = {"W": "WRITE", "A": "ALLOC", "X": "EXECINSTR", "M": "MERGE", "S": "STRINGS",
         "I": "INFO_LINK", "L": "LINK_ORDER", "O": "OS_NONCONFORMING", "G": "GROUP",
         "T": "TLS", "C": "COMPRESSED"}
ROW = re.compile(r"^  \[ ?(\d+)\] (\S*) +([A-Z_]+) +([0-9a-f]{16}) ([0-9a-f]+) ([0-9a-f]+)"
                 r" ([0-9a-f]+) +([A-Za-z]*) +(\d+) +(\d+) +(\d+)$", re.M)


def readelf(capture):
    text = (capture / "readelf-S.txt").read_text("ascii")
    rows = [(int(m[1]), m[2], m[3], int(m[4], 16), int(m[5], 16), int(m[6], 16),
             int(m[7], 16), "".join(sorted(m[8])), int(m[9]), int(m[10]), int(m[11]))
            for m in ROW.finditer(text)]
    if len(rows) != int(re.search(r"There are (\d+) section headers", text)[1]):
        raise ValueError("readelf tablosu eksik okundu")
    data = {r[0]: (capture / "bolum" / r[1]).read_bytes() for r in rows if "X" in r[7]}
    return rows, data


def number(value):
    """JSON tam sayısı; Python'da False == 0 ve 64.0 == 64 olduğu için tür de denetlenir."""
    if type(value) is not int:
        raise ValueError(f"tam sayı bekleniyordu: {value!r}")
    return value


def imhex(path):
    elf = json.loads(path.read_text("utf-8"))["elf"]
    sections = elf["shdr"]
    if len(sections) != number(elf["ehdr"]["e_shnum"]):
        raise ValueError("bölüm sayısı tutmuyor")
    names = b"".join(unquote_to_bytes(s) for s in
                     sections[number(elf["ehdr"]["e_shstrndx"])]["stringTable"])
    rows, data = [], {}
    for index, s in enumerate(sections):
        flags = s["sh_flags"]
        if any(number(v) not in (0, 1) for k, v in flags.items() if k in FLAGS.values()):
            raise ValueError("bayrak 0 veya 1 olmalı")
        known = "".join(sorted(k for k, v in FLAGS.items() if flags[v]))
        if any(number(v) for k, v in flags.items() if k not in FLAGS.values()):
            known += "?"
        name = names[number(s["sh_name"]):].split(b"\0")[0].decode("ascii")
        kind = unquote_to_bytes(s["sh_type"]).decode("ascii").removeprefix("SHT::")
        addr, offset, size, entsize, link, info, align = (number(s["sh_" + k]) for k in (
            "addr", "offset", "size", "entsize", "link", "info", "addralign"))
        rows.append((index, name, kind, addr, offset, size, entsize, known, link, info, align))
        if flags["EXECINSTR"]:
            data[index] = bytes(map(number, s.get("data", [])))
    return rows, data


def main():
    try:
        left = readelf(pathlib.Path(sys.argv[1]))
        if not left[1]:
            raise ValueError("çalıştırılabilir bölüm yok")
    except (OSError, ValueError, LookupError, TypeError, AttributeError) as error:
        print(f"imhex-karsilastir: {type(error).__name__}: {error}", file=sys.stderr)
        return 2
    try:
        right = imhex(pathlib.Path(sys.argv[2]))
    except (OSError, ValueError, LookupError, TypeError, AttributeError) as error:
        print(f"FARKLI: ImHex aktarımı okunamadı: {type(error).__name__}: {error}")
        return 3
    for tool, x, y in (("binutils", left[0], right[0]), ("ImHex", right[0], left[0])):
        for row in x:
            if row not in y:
                print(f"yalnız {tool}: bölüm {' '.join(map(str, row))}")
    for index in sorted(left[1].keys() | right[1].keys()):
        if left[1].get(index) != right[1].get(index):
            print(f"baytlar farklı: bölüm {index}")
    same = left == right
    print(f"{'aynı' if same else 'FARKLI'}: binutils {len(left[0])} bölüm, "
          f"{sum(map(len, left[1].values()))} kod baytı; ImHex {len(right[0])} bölüm, "
          f"{sum(map(len, right[1].values()))} kod baytı")
    return 0 if same else 3


sys.exit(main())
