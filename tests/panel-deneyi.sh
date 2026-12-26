#!/bin/bash
# PANEL deneyi kabul testi (S-0052 PB1, PB3, PB4).  Model çağırmaz, ağ kullanmaz.
#
#   tests/panel-deneyi.sh OUT        (OUT önceden var olmamalıdır)
set -u
[ $# = 1 ] || { sed -n '4p' "$0" >&2; exit 2; }
cd "$(dirname "$0")/.." || exit 2
mkdir "$1" || exit 2
out=$(realpath "$1") t=tools/panel-deneyi d=experiments/PANEL-002
export LC_ALL=C.UTF-8
kusur=0
ok() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "KUSUR $2"; kusur=1; fi; }

# PB1: sorular seed'lerden aynen çıkar; uzun sürdüğü için öteki sınamalarla yan yana.
seq 1 15 | xargs -P 6 -I{} sh -c \
  'n=$(printf %02d {}); python3 -I -B '$t'/uret.py $((20261225100 + {})) 16 7 | cmp -s - '$d'/grup-$n.json && : > "$0/ayni-$n"' "$out" &
uretim=$!

python3 -I -B tests/panel-dogru-cevap.py $d > "$out/cevap.log"; ok $? "PB1 bağımsız C17 denetimi: $(tr '\n' ' ' < "$out/cevap.log")"
# Denetçinin dişi: reddedilen PANEL-001'de 45 tanımsız iddia (S-0052 F1).
python3 -I -B tests/panel-dogru-cevap.py experiments/PANEL-001 > "$out/eski.log"
[ $? = 1 ] && grep -q '^tanimsiz 45 ' "$out/eski.log"; ok $? "PB1 PANEL-001'in 45 tanımsız iddiası yakalanır"

# Sahte `claude` ve `codex`: doğru cevabı bilir, istenen soruda istenen kusuru yapar.
mkdir "$out/bin"
cat > "$out/bin/claude" <<'P'
#!/usr/bin/env python3
import json, os, pathlib, re, sys
who = pathlib.Path(sys.argv[0]).name
assert not [k for k in os.environ if "KEY" in k], "anahtar aktarıldı"
text = sys.stdin.read()
assert "truth" not in text and "differs" not in text, "doğru cevap soruda"
here = pathlib.Path(sys.argv[0]).parent
truth = json.loads((here / "dogru.json").read_text())
rows = [{"id": int(i), "stance": truth[c]}
        for i, c in re.findall(r"### Item (\d+)\n.*?\nCLAIM: (.*?)\n", text, re.S)]
answer = "```json\n" + json.dumps(rows) + "\n```"
model = sys.argv[sys.argv.index("--model" if who == "claude" else "-m") + 1]
if who == "claude":
    print(json.dumps({"result": answer, "modelUsage": {model: {"outputTokens": 1}}, "num_turns": 1,
                      "is_error": False, "safety_stops": 0, "total_cost_usd": 0}))
else:
    effort = next(a for a in sys.argv if a.startswith("model_reasoning_effort=")).split('"')[1]
    log = pathlib.Path(os.environ["HOME"], ".codex/sessions/2026/12/25"); log.mkdir(parents=True, exist_ok=True)
    thread = f"sahte-{os.getpid()}"
    (log / f"rollout-x-{thread}.jsonl").write_text(json.dumps(
        {"type": "turn_context", "payload": {"model": model, "effort": effort}}) + "\n")
    print(json.dumps({"type": "thread.started", "thread_id": thread}))
    print(json.dumps({"type": "item.completed", "item": {"type": "agent_message", "text": answer}}))
    print(json.dumps({"type": "turn.completed", "usage": {"output_tokens": 1}}))
P
cp "$out/bin/claude" "$out/bin/codex"; chmod +x "$out"/bin/*
python3 -I -B - $d "$out/bin/dogru.json" <<'P'
import json, pathlib, sys
json.dump({i["claim"]: i["truth"] for p in pathlib.Path(sys.argv[1]).glob("grup-*.json")
           for i in json.loads(p.read_text())["items"]}, open(sys.argv[2], "w"))
P
mkdir "$out/s" "$out/ev"; cp $d/grup-*.json "$out/s/"
HOME=$out/ev OPENAI_API_KEY=x ANTHROPIC_API_KEY=x PATH="$out/bin:$PATH" python3 -I -B $t/sor.py "$out/s" > "$out/sor.log" 2>&1
[ "$(ls "$out/s/cevap" | wc -l)" = 60 ]; ok $? "60 sahte çağrı saklandı, anahtar aktarılmadı, soruda doğru cevap yok"
sha256sum "$out"/s/cevap/* > "$out/once"
HOME=$out/ev PATH="$out/bin:$PATH" python3 -I -B $t/sor.py "$out/s" > /dev/null; sha256sum -c --quiet "$out/once"; ok $? "PB2 var olan cevap değişmez"

# Puanlayıcı: bilinen cevaplarla beklenen sayılar.
sina() {   # sina AD BEKLENEN-İFADE DEĞİŞİKLİK   (r: çağrı kayıtları, g: gruplar, s: sonuç)
  python3 -I -B - "$out" $t "$2" "$3" <<'P'
import importlib.util, json, pathlib, shutil, sys, tempfile
out, tools, expect, change = sys.argv[1:]
spec = importlib.util.spec_from_file_location("puanla", tools + "/puanla.py")
puanla = importlib.util.module_from_spec(spec); spec.loader.exec_module(puanla)
with tempfile.TemporaryDirectory(dir=out) as work:
    work = pathlib.Path(work) / "d"; shutil.copytree(out + "/s", work)
    r = {p.stem: json.loads(p.read_text()) for p in (work / "cevap").iterdir()}
    g = {p.stem: json.loads(p.read_text()) for p in work.glob("grup-*.json")}

    def cevir(call, count):
        """Çağrının doğru cevabı `contradicts` olan ilk COUNT sorusunu yanlış yapar."""
        rows = json.loads(r[call]["text"][8:-4])
        bad = [i["id"] for i in g["grup-" + call[:2]]["items"] if i["truth"] == "contradicts"][:count]
        for row in rows:
            if row["id"] in bad:
                row["stance"] = "supports"
        r[call]["text"] = json.dumps(rows)
    exec(change)
    for name, data in r.items():
        (work / "cevap" / f"{name}.json").write_text(json.dumps(data))
    for name, data in g.items():
        (work / f"{name}.json").write_text(json.dumps(data))
    s = puanla.score(work)
    if not eval(expect):
        print(json.dumps(s, ensure_ascii=False)); sys.exit(1)
P
  ok $? "$1"
}
gecersiz() { sina "PB3 $1" "s['gecersiz-cagri'] == [{'call': '03-$2-a', 'reason': '$3'}] and s['soru'] == 224" "x = r['03-$2-a']; $4"; }
sina "hepsi doğru: fayda gösterilmez" "s['soru'] == 240 and s['kollar']['panel']['dogru'] == 240 and s['karar'] == 'fayda-gosterilmedi'" "pass"
hatali='for n in range(1, 16):
    for c in ("claude", "codex"):
        for o in "ab": cevir(f"{n:02d}-{c}-{o}", 1 if (c == "claude") == (n % 2 == 0) else 0)'
sina "PB3 modeller farklı sorularda yanılınca fayda" "s['kollar']['claude-iki-kez']['sessiz-yanlis'] == 7 and s['kollar']['codex-iki-kez']['sessiz-yanlis'] == 8 and s['kollar']['panel'] == {'dogru': 225, 'isaretli': 15, 'sessiz-yanlis': 0} and s['karsilastirma']['claude-iki-kez'] == {'yalniz-panel': 0, 'yalniz-kontrol': 7, 'p': 2/2**7, 'p-holm': 2/2**7} and s['karsilastirma']['codex-iki-kez']['p-holm'] == 4/2**8 and s['karar'] == 'fayda-gosterildi'" "$hatali"
sina "PB3 aynı sorularda yanılınca fayda yok" "s['kollar']['panel']['sessiz-yanlis'] == 30 and s['karar'] == 'fayda-gosterilmedi'" \
  'for c in r: cevir(c, 2)'
sina "PB3 çok işaretleyen panel fayda sayılmaz" "s['kollar']['panel']['isaretli'] > 96 and s['karar'] == 'fayda-gosterilmedi'" \
  'for n in range(1, 16):
    for o in "ab": cevir("%02d-%s-%s" % (n, ("claude", "codex")[n % 2], o), 8)'
sina "PB3 ters doğru cevap görülür" "s['kollar']['panel']['sessiz-yanlis'] == 240" \
  'for x in g.values():
    for i in x["items"]: i["truth"] = {"supports": "contradicts", "contradicts": "supports"}[i["truth"]]'
sina "PB3 uncertain işaretlenir" "s['kollar']['panel']['isaretli'] == 16 and s['tek-cevap-yanlis']['claude-a'] == 0" \
  'for c in ("03-claude-a", "03-codex-b"): r[c]["text"] = r[c]["text"].replace("supports", "uncertain").replace("contradicts", "uncertain")'
gecersiz "eksik cevap" codex malformed-answer 'x["text"] = json.dumps(json.loads(x["text"][8:-4])[1:])'
gecersiz "yinelenen cevap" codex malformed-answer 'x["text"] = json.dumps(json.loads(x["text"][8:-4]) + [{"id": 1, "stance": "supports"}])'
gecersiz "bilinmeyen hüküm" claude malformed-answer 'x["text"] = x["text"].replace("supports", "yes")'
gecersiz "araç kullanımı" codex tool-use 'x["steps"] = ["command_execution", "agent_message"]'
gecersiz "ikinci tur" claude tool-use 'x["turns"] = 2'
gecersiz "başka model" claude other-model 'x["models"] = ["claude-opus-5-5", "claude-opus-5-6"]'
gecersiz "kayıtta tutarlı ama dondurulmamış model" claude other-model 'x["models"] = ["baska"]; x["requested-model"] = "baska"'
gecersiz "Codex'in kullandığı başka model" codex other-model 'x["models"] = ["gpt-5.6-sol", "baska"]'
gecersiz "Codex modeli bilinmiyor" codex other-model 'x["models"] = None'
gecersiz "dondurulmamış effort" codex other-effort 'x["effort"] = "high"'
gecersiz "Codex'in kullandığı başka effort" codex other-effort 'x["effort-used"] = "high"'
gecersiz "Codex effort'u bilinmiyor" codex other-effort 'del x["effort-used"]'
gecersiz "başka grubun kaydı" claude wrong-identity 'x["group"] = 4'
gecersiz "başka sıranın kaydı" claude wrong-identity 'x["order"] = "b"'
gecersiz "başka katılımcının kaydı" codex wrong-identity 'x["who"] = "claude"'
gecersiz "güvenlik durdurması" claude safety-stop 'x["safety-stops"] = 1'
gecersiz "başarısız çağrı" codex call-failed 'x["exit"] = 1'
gecersiz "süre aşımı" codex timeout 'x["failure"] = "timeout"'
gecersiz "soru numarası yerine true" codex malformed-answer 'x["text"] = x["text"].replace("\"id\": 1,", "\"id\": true,")'
gecersiz "soru numarası yerine 1.0" codex malformed-answer 'x["text"] = x["text"].replace("\"id\": 1,", "\"id\": 1.0,")'
gecersiz "iki kez yazılmış alan" codex malformed-answer 'x["text"] = x["text"].replace("\"id\": 1,", "\"id\": 2, \"id\": 1,")'
gecersiz "nesne olmayan satır" codex malformed-answer 'x["text"] = "[1, 2]"'
gecersiz "nesne olmayan kayıt" claude malformed-record 'r["03-claude-a"] = []'
gecersiz "cevap metni yok" codex malformed-answer 'del x["text"]'
# Denetlenen her alan: silinmiş veya yabancı değer yalnız o çağrıyı düşürür.
python3 -I -B - "$out" $t <<'P'
import importlib.util, json, pathlib, shutil, sys, tempfile
out, tools = sys.argv[1:]
spec = importlib.util.spec_from_file_location("puanla", tools + "/puanla.py")
puanla = importlib.util.module_from_spec(spec); spec.loader.exec_module(puanla)
fields = ["group", "who", "order", "requested-model", "models", "effort", "exit", "error",
          "safety-stops", "turns", "steps", "text"]
tried = 0
with tempfile.TemporaryDirectory(dir=out) as work:
    work = pathlib.Path(work) / "d"; shutil.copytree(out + "/s", work)
    for name in ("03-claude-a", "03-codex-a"):
        path = work / "cevap" / f"{name}.json"; good = path.read_text()
        for field in fields + (["effort-used"] if "codex" in name else []):
            for value in ("SİL", None, True, False, 0.0, 1.0, "x", {}):
                record = json.loads(good)
                if value == "SİL":
                    del record[field]
                elif json.dumps(record[field]) == json.dumps(value):
                    continue
                else:
                    record[field] = value
                path.write_text(json.dumps(record)); tried += 1
                try:
                    s = puanla.score(work)
                    fine = s["soru"] == 224 and [c["call"] for c in s["gecersiz-cagri"]] == [name]
                except Exception as error:
                    fine, s = False, repr(error)
                if not fine:
                    print("kaçan:", name, field, value, str(s)[:80]); tried = -10**6
        path.write_text("{bozuk"); tried += 1
        try:
            assert puanla.score(work)["gecersiz-cagri"] == [{"call": name, "reason": "malformed-record"}]
        except Exception as error:
            print("kaçan: okunamayan dosya", repr(error)[:80]); tried = -10**6
        path.write_text(good)
sys.exit(tried < 190)
P
ok $? "PB3 alan alan bozulan kayıtlar yalnız o çağrıyı düşürür"
gecersiz "adım kaydı yok" codex tool-use 'x["steps"] = []'
gecersiz "iki cevap adımı" codex tool-use 'x["steps"] = ["agent_message", "agent_message"]'
gecersiz "Claude kaydında adım" claude tool-use 'x["steps"] = ["agent_message"]'
gecersiz "bilinmeyen hata adı" codex malformed-record 'x["failure"] = "\ud800"'
# Okunamayan yollar; puanlayıcı ayrı süreçte ve süre sınırıyla koşar (FIFO bekletmemelidir).
yol() {   # yol AD NEDEN KOMUT   ($f: kaydın yolu)
  local k f; k=$(mktemp -d "$out/yol.XXXXXX"); cp -r "$out/s" "$k/d"; f=$k/d/cevap/03-codex-a.json
  rm "$f"; eval "$3"
  timeout 20 python3 -I -B $t/puanla.py "$k/d" 2> /dev/null | python3 -I -c 'import json, sys
s = json.load(sys.stdin)
sys.exit(s["gecersiz-cagri"] != [{"call": "03-codex-a", "reason": sys.argv[1]}] or s["soru"] != 224)' "$2" 2> /dev/null
  ok $? "PB3 yol: $1"
}
yol "dosya yok" missing-call :
yol "kopuk bağ" malformed-record 'ln -s yok "$f"'
yol "dizin" malformed-record 'mkdir "$f"'
yol "FIFO" malformed-record 'mkfifo "$f"'
if [ "$(id -u)" != 0 ]; then
  yol "izinsiz dosya" malformed-record 'cp "$out/s/cevap/03-codex-a.json" "$f"; chmod 000 "$f"'
else echo "atlandı: izinsiz dosya sınaması root ile anlamsızdır"; fi
yol "UTF-8 olmayan dosya" malformed-record 'printf "\377" > "$f"'
sina "PB3 az geçerli grup inconclusive" "s['gecerli-grup'] == 9 and s['karar'] == 'inconclusive'" \
  'for n in range(1, 7): r[f"{n:02d}-codex-a"]["exit"] = 1'

# Saklanan gerçek sonuç, ham cevaplardan yeniden çıkar; ürünün raporu aynı ayrımı gösterir.
if [ -e $d/sonuc.json ]; then
  python3 -I -B $t/puanla.py $d | cmp -s - $d/sonuc.json; ok $? "PB3 saklı sonuç ham cevaplardan aynen çıkar"
  veri=$d
else
  echo "ölçüm yapılmamış: PB4 sahte cevaplarla sınanır"; veri=$out/s
fi
python3 -I -B - $t $veri "$out" <<'P'
import importlib.util, json, pathlib, sys
tools, data, out = sys.argv[1:]
spec = importlib.util.spec_from_file_location("puanla", tools + "/puanla.py")
puanla = importlib.util.module_from_spec(spec); spec.loader.exec_module(puanla)
for number, items, got in puanla.load(pathlib.Path(data))[0]:
    if got:
        x, y = puanla.ARMS["panel"]
        (pathlib.Path(out) / f"beklenen-{number:02d}").write_text("".join(
            "agreement\n" if got[x][i] == got[y][i] else "disagreement\n" for i in sorted(items)))
        (pathlib.Path(out) / f"paket-{number:02d}.json").write_text(
            json.dumps(puanla.package(pathlib.Path(data), number), ensure_ascii=False))
        package = puanla.package(pathlib.Path(data), number)
        assert {(r["source-kind"], r["source-id"]) for r in [package["header"], *package["claims"]]} \
            == {("tool", "tools/panel-deneyi/puanla.py")}, "K4 kaynak"
P
ok $? "S-0054-A2 K4 paketin iddiaları betiğin adını taşır"
# İlk rapor tek başına koşar; soğuk derleme önbelleği yarışa girmez (S-0052 A1).
rapor() { tools/rapor.sh "$out/paket-$1.json" "$out/isinma.md" > "$out/isinma.log" 2>&1; }
rapor "$(ls "$out" | sed -n 's/^paket-\(..\)\.json$/\1/p' | head -n 1)"; ok $? "ilk rapor üretildi"
ls "$out" | sed -n 's/^paket-\(..\)\.json$/\1/p' | xargs -P 4 -I{} sh -c \
  'tools/rapor.sh "$0/paket-{}.json" "$0/rapor-{}.md" > "$0/rapor-{}.log" 2>&1 &&
   sed -n "s/^panel-claim-state: \`\(.*\)\`$/\1/p" "$0/rapor-{}.md" | cmp -s - "$0/beklenen-{}" && : > "$0/esit-{}"' "$out"
n=$(ls "$out" | grep -c '^paket-')
[ "$n" -ge 1 ] && [ "$(ls "$out" | grep -c '^esit-')" = "$n" ]
ok $? "PB4 ürünün PANEL raporu $n grupta aynı ayrımı gösterir ($(cat "$out"/beklenen-* | grep -c disagreement) disagreement)"
wait $uretim; [ "$(ls "$out" | grep -c '^ayni-')" = 15 ]; ok $? "PB1 15 grup seed'den byte-eş üretildi"
exit $kusur
