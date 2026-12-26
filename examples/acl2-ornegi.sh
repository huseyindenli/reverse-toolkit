#!/bin/bash
# Etiket seçim kuralının ACL2 ispatını çalıştırır, modeli gerçek kodla karşılaştırır
# ve ikisini kanıt olarak kaydeder.
#
#   examples/acl2-ornegi.sh
#
# Çıktı: build/acl2-ornegi/{ispat.txt,karsilastirma.txt,paket.json,rapor.md}.
# Çıkış: 0 ispat ve karşılaştırma tamam; 3 model gerçek koddan farklı (ispatlar
# kayda girmez, yalnız fark girer); 2 ispat veya araç yok (dizin bırakılmaz).
set -u
dur() { echo "acl2-ornegi: $1" >&2; exit 2; }
[ $# = 0 ] || dur "kullanım: examples/acl2-ornegi.sh"
cd "$(dirname "$0")/.." || exit 2
export LC_ALL=C.UTF-8
sahip=${REVERSE_IDDIA_SAHIBI-insan:kullanici}   # tools/kanit-ekle.sh'teki gibi
[[ $sahip =~ ^(insan|model):[^[:cntrl:]]+$ ]] || dur "iddia sahibi insan:AD veya model:AD olmalı"
d=build/acl2-ornegi kitap=proofs/siniflandirma.lisp
deps=${REVERSE_DEPS:-$HOME/quicklisp/dists/quicklisp/software}
[ ! -e "$d" ] || dur "çıktı dizini zaten var: $d"
[ -d "$deps" ] || dur "bağımlılık ağacı yok: $deps"
# Kayda exact commit yazılır; değişmiş dosya onunla damgalanmaz.
git diff --quiet HEAD -- src proofs examples || dur "src/, proofs/ veya examples/ HEAD'den farklı"
mkdir -p build && mkdir "$d" || exit 2
tools/acl2-ispatla.sh "$kitap" "$d/ispat.txt" rv-proved-is-earned rv-tested-is-earned \
  rv-observed-is-earned rv-contradiction-is-never-hidden rv-order-and-repetition-do-not-matter \
  rv-models-alone-stay-hypothesis rv-models-do-not-change-technical-results \
  rv-gated-input-always-has-a-label || { rmdir "$d"; exit 2; }
sbcl --noinform --non-interactive --no-sysinit --no-userinit \
  --load examples/acl2-karsilastir.lisp --end-toplevel-options \
  "$PWD/" "$(realpath "$deps")/" "$kitap" > "$d/karsilastirma.txt"
durum=$?
[ $durum = 0 ] || [ $durum = 3 ] || { rm -r "$d"; exit 2; }
python3 -I - "$d" $durum "$(git rev-parse HEAD)" "$(sbcl --version | cut -d' ' -f2)" \
  "$(sha256sum < "$kitap" | cut -c1-64)" "$sahip" <<'P' || exit 2
import json, pathlib, sys
d, status, commit, sbcl, book, owner = sys.argv[1:]
kind, name = owner.split(":", 1)
author = ({"insan": "human", "model": "model"}[kind], name)
same = status == "0"
scope = "src/classify.lisp ve src/labels.lisp: etiket seçimi"
tool = pathlib.Path(d, "ispat.txt").read_text().splitlines()[1].removeprefix("arac ")
assume = ["Teorem, proofs/siniflandirma.lisp'teki elle yazılmış model hakkındadır; modelin "
          "gerçek kodla uyumu ispatlanmadı, yalnız sınandı.",
          f"{tool} ve SBCL {sbcl} doğru çalışır."]
head = lambda i, kind, source, a=None: {
    "id": i, "source-kind": kind, "source-id": source, "review-mode": "manual",
    "scope": scope, "assumptions": a}
run = lambda i, config, code, failure: {
    "run-id": i, "exact-commit": commit, "sbcl-version": sbcl, "platform": "x86-64-linux",
    "profile": "correctness", "fasl-cache-directory": "build/fasl/", "seed": None,
    "input-version": f"sha256:{book}", "configuration-id": config, "metrics": None,
    "exit-code": code, "failure-code": failure}
claims, evidence, runs = [], [], []


def add(text, a, **fields):
    n = len(claims) + 1
    claims.append({**head(f"IDDIA-{n}", *author, a),
                   "statement": text, "evidence-ids": [f"KANIT-{n}"]})
    evidence.append({**head(f"KANIT-{n}", "tool", fields.pop("source"), a),
                     "claim-id": f"IDDIA-{n}", "execution": "ran", "test-id": None,
                     "proof-model": None, "proof-check-kind": None,
                     "assessment-stance": None, **fields})


add("ACL2 modeli ile gerçek kod, denenen bütün kanıt listelerinde aynı sonucu verir.", None,
    source="acl2-karsilastir", kind="test", verdict="supported" if same else "contradicted",
    detail=pathlib.Path(d, "karsilastirma.txt").read_text().splitlines()[0],
    **{"artifact-refs": [f"{d}/karsilastirma.txt"], "test-id": "acl2-karsilastir",
       "verification-run-id": "KOSUM-KARSILASTIRMA"})
runs.append(run("KOSUM-KARSILASTIRMA", "acl2-karsilastir", int(status),
                None if same else "tests-failed"))
if same:
    runs.append(run("KOSUM-ISPAT", "acl2-ispatla", 0, None))
    for text, names in (
        ("Modelde proved, tested ve observed etiketleri ancak o türden çalışmış ve destekleyen "
         "kanıt varsa ve çalışmış teknik kanıt çelişmiyorsa çıkar; proved ayrıca tam context ister.",
         "rv-proved-is-earned, rv-tested-is-earned, rv-observed-is-earned"),
        ("Modelde etiket, çelişen çalışmış teknik kanıt varsa ve yalnız o zaman contradicted olur.",
         "rv-contradiction-is-never-hidden"),
        ("Modelde sonuç kanıtların sırasına ve tekrarına bağlı değildir.",
         "rv-order-and-repetition-do-not-matter"),
        ("Modelde yalnız model değerlendirmesi olan iddia hypothesis kalır; değerlendirme "
         "eklemek çalışmış teknik kanıtın sonucunu değiştirmez.",
         "rv-models-alone-stay-hypothesis, rv-models-do-not-change-technical-results"),
        ("Modelde kapılardan geçen her girdi bir etiket alır; geçersiz tuple oluşmaz.",
         "rv-gated-input-always-has-a-label")):
        add(text, assume, source=tool, kind="proof", verdict="supported",
            detail=f"teoremler: {names}",
            **{"artifact-refs": [f"{d}/ispat.txt"], "proof-model": "proofs/siniflandirma.lisp",
               "proof-check-kind": "checker-run", "verification-run-id": "KOSUM-ISPAT"})
package = {"format": "reverse-review-package/1",
           "header": {**head("RAPOR", *author),
                      "title": "Etiket seçim kuralı: ACL2 pilotu"},
           "claims": claims, "evidence": evidence, "runs": runs}
with open(pathlib.Path(d, "paket.json"), "x", encoding="utf-8") as out:
    json.dump(package, out, ensure_ascii=False, indent=1)
    out.write("\n")
P
tools/rapor.sh "$d/paket.json" "$d/rapor.md" || exit 2
head -n 1 "$d/karsilastirma.txt"
exit $durum
