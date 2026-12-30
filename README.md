# reverse

*[Türkçe açıklama aşağıda.](#türkçe)*

`reverse` is a small Common Lisp toolkit for keeping reverse-engineering claims
honest. You record a claim ("this function has no branches at -O2") together with
its evidence: tool output, a test run, a proof, a model's opinion. `reverse`
then derives a label from that evidence and writes a report. You never write the
label yourself, and an AI saying "this is correct" does not count as evidence.

| What backs the claim | Label |
|---|---|
| a passing test | `tested` |
| a failing test, or tool output that disagrees | `contradicted` |
| an observation taken from tool output | `observed` |
| a proof, with its assumptions listed | `proved` |
| only a model's opinion | `hypothesis` |
| a test that was never run | `not-run` |

It is not a disassembler or a decompiler. It sits next to tools such as Ghidra
and compares and records what they report.

## What is in here

- The core: claim classification and Markdown reports, with no dependencies (`src/`)
- JSON packages in and out (`reverse/json`)
- A cross-check of `objdump`, `readelf`, `nm`, `objcopy` and `gcc -S` output for the same object file (`reverse/binutils`)
- A reader for SBCL compiler traces (`reverse/sbcl-trace`)
- Optional comparisons with Ghidra, ImHex and RenderDoc
- An ACL2 model of the labelling rule, with proofs about the model (`proofs/`)
- A read-only Emacs viewer for reports (`integrations/emacs/`)
- An experiment on how well two AI models judge claims about C code (`experiments/`)

## Test results

[Quake III Arena in Common Lisp](QUAKE3-RESULTS.md): speed and correctness
measurements of a rewrite compared with the original game. Results only, no game
files and no code.

## Quick start

You need SBCL and an installed Quicklisp tree that contains `shasht` and its
dependencies (`(ql:quickload "shasht")` once is enough). The commands below use
no network.

```
git clone https://github.com/huseyindenli/reverse-toolkit.git ~/quicklisp/local-projects/reverse
cd ~/quicklisp/local-projects/reverse
mkdir -p build
tools/rapor.sh examples/paket.json build/rapor.md
```

The full guide, [KULLANIM.md](KULLANIM.md), is in Turkish, and so are the
contracts, code comments and most messages. The shell commands in it can be
copied as they are.

## Status and limits

- Developed and tested on one x86-64 Linux machine with SBCL 2.6.3. Other systems are untested.
- The C example accepts only the binutils and gcc versions named in `contracts/BINUTILS-ADAPTER.md`, and stops on any other version.
- The ACL2 proofs are about a hand-written model. The link to the real Lisp code is tested, not proved.
- Performance has not been measured or tuned.
- Most of the code and text was written by AI models (Claude and Codex) under the direction of the project owner. No independent human review has been done.
- Comments refer to an internal decision log (`governance/DECISIONS.md`, records such as `S-0014`). That log is not published.

Use it only on programs you have the right to examine.

## Licence

MIT, see [LICENSE](LICENSE).

---

## Türkçe

`reverse`, tersine mühendislik iddialarını kanıtlarıyla birlikte kaydeden küçük
bir Common Lisp aracıdır. Bir iddiayı kanıtıyla yazarsınız: araç çıktısı, test
sonucu, ispat veya model görüşü. Program etiketi bu kanıttan kendisi türetir ve
rapor yazar. Etiketi siz yazmazsınız. Bir yapay zekânın "doğru" demesi kanıt
sayılmaz.

Disassembler veya decompiler değildir. Ghidra gibi araçların yanında çalışır,
onların söylediklerini karşılaştırır ve kaydeder.

Başlamak için [KULLANIM.md](KULLANIM.md) dosyasına bakın. SBCL ve içinde
`shasht` bulunan bir Quicklisp kurulumu gerekir.

Test sonuçları: [Quake III Arena, Common Lisp ile](QUAKE3-RESULTS.md#türkçe).

**Sınırlar:** Tek bir x86-64 Linux makinesinde, SBCL 2.6.3 ile denendi. Kodun ve
metnin çoğunu, proje sahibinin yönlendirmesiyle yapay zekâ modelleri (Claude ve
Codex) yazdı. Bağımsız insan incelemesi yapılmadı. Yorumlarda adı geçen
`governance/DECISIONS.md` iç karar defteridir ve yayımlanmamıştır.

Yalnız incelemeye izniniz olan programlarda kullanın. Lisans: MIT.
