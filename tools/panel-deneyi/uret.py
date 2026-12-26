#!/usr/bin/env python3
"""PANEL deneyi sorularını üretir (S-0052).

    python3 -I tools/panel-deneyi/uret.py SEED ADET DERİNLİK > sorular.json

Doğru cevap iki yoldan bulunur: `gcc -O2` nesnesi 65.536 girdinin tamamında
çalıştırılır ve aynı ifade Python'da değerlendirilir.  İkisi uyuşmazsa üreteç durur;
ara sonucu 32-bit `int`e sığmayan veya negatif sayıyı
sola kaydıran (C'de tanımsız) soru atılır.
"""
import json
import pathlib
import random
import re
import subprocess
import sys
import tempfile

BINARY = ["+", "-", "*", "&", "|", "^", "<", "=="]


def tree(rnd, depth):
    if depth == 0:
        return rnd.choice(["a", "b", "a", "b", rnd.randint(1, 31)])
    op = rnd.choice(BINARY + ["<<", ">>", "?"])
    if op == "?":
        test = [rnd.choice(["<", "=="]), tree(rnd, 0), tree(rnd, depth - 1)]
        return ["?", test, tree(rnd, depth - 1), tree(rnd, depth - 1)]
    if op in ("<<", ">>"):
        return [op, tree(rnd, depth - 1), rnd.randint(1, 5)]
    return [op, tree(rnd, depth - 1), tree(rnd, rnd.randint(0, depth - 1))]


def places(node, path=()):
    yield path
    if isinstance(node, list):
        for i in range(1, len(node)):
            yield from places(node[i], path + (i,))


def mutate(rnd, original):
    """Kopyanın tek yerini değiştirir."""
    root = json.loads(json.dumps(original))
    path = rnd.choice(list(places(root)))
    node, parent = root, None
    for i in path:
        parent, node = node, node[i]
    if isinstance(node, list):
        if node[0] == "?":
            node[2], node[3] = node[3], node[2]
        elif node[0] in ("<<", ">>"):
            node[0] = ">>" if node[0] == "<<" else "<<"
        else:
            node[0] = rnd.choice([o for o in BINARY if o != node[0]])
    elif isinstance(node, int):
        parent[path[-1]] = node + rnd.choice([-1, 1]) or 2
    else:
        parent[path[-1]] = "b" if node == "a" else "a"
    return root


def text(node):
    if not isinstance(node, list):
        return str(node)
    if node[0] == "?":
        return f"({text(node[1])} ? {text(node[2])} : {text(node[3])})"
    return f"({text(node[1])} {node[0]} {text(node[2])})"


def python_source(node):
    return source_and_bound(node)[0]


def source_and_bound(node):
    """(Python ifadesi, mutlak değer sınırı); sınır int'e sığıyorsa taşma denetimi gerekmez."""
    if not isinstance(node, list):
        return str(node), 255 if node in ("a", "b") else node
    parts = [source_and_bound(child) for child in node[1:]]
    if node[0] == "?":
        (test, _), (yes, m), (no, n) = parts
        return f"({yes} if {test} else {no})", max(m, n)
    (left, m), (right, n) = parts
    op, body = node[0], f"{left}{node[0]}{right}"
    if op in ("<", "=="):
        return f"(1 if {body} else 0)", 1
    if op == "<<":
        return f"L({left}, {right})", 2**31
    if op == ">>":
        return f"({body})", m
    if op in ("&", "|", "^"):
        return f"({body})", 2 ** max(m, n).bit_length()
    bound = m * n if op == "*" else m + n
    return (f"({body})", bound) if bound < 2**31 else (f"I({body})", 2**31)


def int32(value):
    if not -2**31 <= value < 2**31:
        raise OverflowError
    return value


def shift_left(value, count):
    if value < 0:
        raise OverflowError
    return int32(value << count)


def tables(original, changed, limit):
    """(özgün tablo, fark sayısı); tanımsız davranış veya LIMIT'ten çok fark varsa None."""
    first, second = (eval(f"lambda a: bytes([{python_source(n)} & 255 for b in R])",
                          {"I": int32, "L": shift_left, "R": range(256), "bytes": bytes})
                     for n in (original, changed))
    rows, differs = [], 0
    try:
        for a in range(256):
            row, other = first(a), second(a)
            differs += sum(x != y for x, y in zip(row, other))
            if differs > limit:
                return None
            rows.append(row)
    except OverflowError:
        return None
    return b"".join(rows), differs


def run(*command):
    return subprocess.run(command, check=True, capture_output=True).stdout


def function(name, node):
    return (f"__attribute__((noinline)) unsigned char {name}(unsigned char a, unsigned char b)"
            f" {{ return (unsigned char){text(node)}; }}\n")


def compiled_tables(work, nodes):
    """Her ifadeyi `gcc -O2` ile ayrı işleve derler, tablolarını ve komutlarını verir."""
    (work / "f.c").write_text("".join(function(f"f{i}", n) for i, n in enumerate(nodes)))
    names = ",".join(f"f{i}" for i in range(len(nodes)))
    (work / "m.c").write_text(
        "#include <stdio.h>\ntypedef unsigned char (*fn)(unsigned char, unsigned char);\n"
        f"extern unsigned char {names.replace(',', '(unsigned char, unsigned char), ')}"
        "(unsigned char, unsigned char);\n"
        f"static fn F[] = {{{names}}};\n"
        "int main(void) { for (unsigned i = 0; i < sizeof F / sizeof *F; i++)\n"
        "  for (int a = 0; a < 256; a++) for (int b = 0; b < 256; b++)\n"
        "    putchar(F[i]((unsigned char)a, (unsigned char)b));\n  return 0; }\n")
    f, m, exe = str(work / "f.o"), str(work / "m.c"), str(work / "m")
    run("gcc", "-O2", "-w", "-c", "-o", f, str(work / "f.c"))
    run("gcc", "-O1", "-o", exe, m, f)
    data = run(exe)
    listing = run("objdump", "-d", "--no-show-raw-insn", "-M", "intel", f).decode()
    result = []
    for i in range(len(nodes)):
        block = re.search(rf"^[0-9a-f]+ <f{i}>:\n(.*?)(?:\n\n|\Z)", listing, re.S | re.M).group(1)
        lines = [re.match(r"\s*([0-9a-f]+):\s*(.*?)\s*$", l).groups() for l in block.splitlines()]
        base = int(lines[0][0], 16)
        code = []
        for address, instruction in lines:
            instruction = re.sub(r"\s+", " ", instruction)
            instruction = re.sub(rf"\b([0-9a-f]+) <f{i}(\+0x[0-9a-f]+)?>",
                                 lambda x: f"{int(x.group(1), 16) - base:x}", instruction)
            code.append(f"{int(address, 16) - base:x}: {instruction}")
        while code[-1].split(": ")[1].startswith(("nop", "cs nop", "data16", "xchg ax,ax")):
            code.pop()
        if any("<" in line for line in code):
            raise SystemExit("uret: işlev dışına giden komut")
        result.append((data[i << 16:(i + 1) << 16], code))
    return result


def generate(seed, count, depth):
    rnd = random.Random(seed)
    chosen = []
    while len(chosen) < count:
        original = tree(rnd, depth)
        changed = mutate(rnd, original)
        if not isinstance(original, list):
            continue
        found = tables(original, changed, 1024)
        if found and found[1] and len(set(found[0])) >= 8:
            chosen.append((original, changed, *found))
    with tempfile.TemporaryDirectory() as work:
        compiled = compiled_tables(pathlib.Path(work), [c[0] for c in chosen])
    items = []
    for index, ((original, changed, right, differs), (measured, code)) in enumerate(zip(chosen, compiled)):
        if measured != right:
            raise SystemExit("uret: derlenmiş kod ile Python değerlendirmesi farklı")
        true = index < count // 2
        items.append({"code": code, "claim": text(original if true else changed),
                      "truth": "supports" if true else "contradicts",
                      "differs": 0 if true else differs})
    rnd.shuffle(items)
    order = list(range(1, count + 1))
    rnd.shuffle(order)
    for number, item in enumerate(items, 1):
        item["id"] = number
    return {"seed": seed, "depth": depth, "order-b": order, "items": items}


if __name__ == "__main__":
    json.dump(generate(*map(int, sys.argv[1:4])), sys.stdout, indent=1, sort_keys=True)
    print()
