#!/usr/bin/env python3
"""PANEL sorularının doğru cevabını üreteçten bağımsız denetler (S-0052 PB1).

    python3 -I -B tests/panel-dogru-cevap.py DENEY-DİZİNİ

Modele gösterilen makine kodu yeniden çevrilir, iddia C17 olarak UBSan ile derlenir ve
65.536 girdinin tamamında karşılaştırılır.  Çıktı: soru sayısı, iddiası tanımsız davranış
içeren sorular, kayıtlı doğru cevabı veya fark sayısı tutmayan sorular.
Çıkış: 0 kusur yok, 1 kusur var.
"""
import json
import pathlib
import re
import subprocess
import sys
import tempfile

items = [(p.stem[5:], i) for p in sorted(pathlib.Path(sys.argv[1]).glob("grup-*.json"))
         for i in json.loads(p.read_text())["items"]]
assembly, claims = [".intel_syntax noprefix", ".text"], []
for n, (_, item) in enumerate(items):
    assembly += [f".globl kod{n}", f"kod{n}:"]
    for line in item["code"]:
        address, instruction = line.split(": ", 1)
        instruction = re.sub(r"^(j\w+) ([0-9a-f]+)$", rf"\1 .L{n}_\2", instruction)
        assembly.append(f".L{n}_{address}: {instruction}")
    claims.append(f"unsigned char kod{n}(unsigned char, unsigned char);\n"
                  f"static unsigned char iddia{n}(unsigned char a, unsigned char b)"
                  f" {{ return (unsigned char){item['claim']}; }}\n")
assembly.append('.section .note.GNU-stack,"",@progbits\n')
main = """#include <stdio.h>
#include <stdlib.h>
static int tanimsiz;
void __ubsan_on_report(void) { tanimsiz = 1; }
typedef unsigned char (*fn)(unsigned char, unsigned char);
""" + "".join(claims) + "".join(
    f"static fn {name}[] = {{{','.join(f'{stem}{n}' for n in range(len(items)))}}};\n"
    for name, stem in (("K", "kod"), ("I", "iddia"))) + """
int main(void) {
  for (unsigned n = 0; n < sizeof K / sizeof *K; n++) {
    int fark = 0; tanimsiz = 0;
    for (int a = 0; a < 256; a++) for (int b = 0; b < 256; b++)
      fark += K[n]((unsigned char)a, (unsigned char)b) != I[n]((unsigned char)a, (unsigned char)b);
    printf("%d %d\\n", tanimsiz, fark);
  }
  return 0;
}
"""
with tempfile.TemporaryDirectory() as work:
    work = pathlib.Path(work)
    (work / "k.s").write_text("\n".join(assembly))
    (work / "m.c").write_text(main)
    subprocess.run(["gcc", "-std=c17", "-O0", "-w", "-fsanitize=undefined", "-o", work / "m",
                    work / "m.c", work / "k.s"], check=True)
    rows = subprocess.run([work / "m"], check=True, stdout=subprocess.PIPE, text=True,
                          stderr=subprocess.DEVNULL).stdout.split("\n")[:-1]
undefined, wrong = [], []
for (group, item), row in zip(items, rows, strict=True):
    ub, differs = map(int, row.split())
    name = f"{group}/{item['id']}"
    if ub:
        undefined.append(name)
    if differs != item["differs"] or (differs == 0) != (item["truth"] == "supports"):
        wrong.append(name)
print(f"soru {len(items)}\ntanimsiz {len(undefined)} {' '.join(undefined)}\nyanlis {len(wrong)} {' '.join(wrong)}")
sys.exit(bool(undefined or wrong or not items))
