#!/usr/bin/env python3
"""Bir PANEL deneyinin bütün çağrılarını yapar, ham cevapları saklar (S-0052).

    python3 -I tools/panel-deneyi/sor.py DENEY-DİZİNİ

Okur: grup-NN.json.  Yazar: cevap/NN-{claude,codex}-{a,b}.json; var olan cevap yeniden
sorulmaz ve üzerine yazılmaz.  Çağrılar `claude` ve `codex` komutlarının kendi abonelik
oturumuyla, araçlar kapalı ve boş bir dizinde yapılır; API anahtarları aktarılmaz.
Bu dosya geçerliliğe karar vermez, yalnız olanı yazar; kararı puanla.py verir.
"""
import concurrent.futures
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time

MODELS = {"claude": "claude-opus-5-5", "codex": "gpt-5.6-sol"}
EFFORT = "low"
TIMEOUT = 600
CODEX_OFF = ("shell_tool", "unified_exec", "apps", "plugins", "multi_agent", "browser_use",
             "computer_use", "hooks", "image_generation")
INTRO = """Each item shows the x86-64 machine code (Intel syntax, System V ABI) of a function
unsigned char f(unsigned char a, unsigned char b), and a claim: a C expression over a and b.
The claim says that for ALL 65536 inputs f(a,b) == (unsigned char)(EXPRESSION), with normal C
integer promotions; the code was compiled by gcc, where >> of a negative int is arithmetic. No claim
has undefined behaviour on any input. Some claims are true and some are false; a false claim may differ on very
few inputs. Work only by reasoning; do not use any tools.
Answer with only a JSON array, one object per item:
{"id": <id>, "stance": "supports" | "contradicts" | "uncertain"}
"""


def prompt(group, order):
    items = {i["id"]: i for i in group["items"]}
    ids = sorted(items) if order == "a" else group["order-b"]
    return INTRO + "".join(
        f"\n### Item {i}\n" + "\n".join(items[i]["code"]) + f"\nCLAIM: {items[i]['claim']}\n"
        for i in ids)


def command(who):
    if who == "claude":
        return ["claude", "-p", "--safe-mode", "--strict-mcp-config", "--tools", "",
                "--no-session-persistence", "--model", MODELS[who], "--effort", EFFORT,
                "--output-format", "json"]
    off = [x for name in CODEX_OFF for x in ("--disable", name)]
    return ["codex", "exec", "--skip-git-repo-check", "-s", "read-only", "--json",
            "-m", MODELS[who], "-c", f'model_reasoning_effort="{EFFORT}"',
            "-c", 'web_search="disabled"', *off, "-"]


def read_claude(stdout):
    data = json.loads(stdout)
    return {"text": data["result"], "models": sorted(data["modelUsage"]),
            "safety-stops": data.get("safety_stops"), "turns": data["num_turns"],
            "steps": [], "error": bool(data["is_error"]),
            "output-tokens": sum(m["outputTokens"] for m in data["modelUsage"].values()),
            "list-price-usd": data.get("total_cost_usd")}


def codex_log(thread):
    """Codex'in kendi oturum kaydı: kullanılan model, effort ve model değişimi."""
    path, = pathlib.Path(os.environ["HOME"], ".codex", "sessions").glob(f"*/*/*/rollout-*-{thread}.jsonl")
    rows = [json.loads(line) for line in path.read_text().splitlines()]
    models, efforts, events = set(), set(), set()
    for row in rows:
        payload = row.get("payload") or {}
        if row["type"] == "turn_context":
            models.add(payload["model"])
            efforts.add(payload["effort"])
        elif row["type"] == "event_msg":
            events.add(payload["type"])
            if "reroute" in payload["type"]:
                models |= {payload.get("from_model"), payload.get("to_model")}
    return sorted(map(str, models)), "+".join(sorted(map(str, efforts))), sorted(events)


def read_codex(stdout):
    events = [json.loads(line) for line in stdout.splitlines() if line.startswith("{")]
    done = [e["item"] for e in events if e["type"] == "item.completed"]
    texts = [i["text"] for i in done if i["type"] == "agent_message"]
    turns = [e for e in events if e["type"] == "turn.completed"]
    thread, = [e["thread_id"] for e in events if e["type"] == "thread.started"]
    models, effort, log_events = codex_log(thread)
    return {"text": texts[-1] if texts else "", "models": models, "effort-used": effort,
            "log-events": log_events, "safety-stops": None,
            "turns": len(turns), "steps": [i["type"] for i in done],
            "error": any(e["type"] in ("error", "turn.failed") for e in events),
            "output-tokens": sum(t["usage"]["output_tokens"] for t in turns),
            "list-price-usd": None}


def ask(directory, number, who, order):
    target = directory / "cevap" / f"{number:02d}-{who}-{order}.json"
    if target.exists():
        return f"var     {target.name}"
    group = json.loads((directory / f"grup-{number:02d}.json").read_text())
    environment = {k: os.environ[k] for k in ("HOME", "PATH", "LANG") if k in os.environ}
    record = {"group": number, "who": who, "order": order, "requested-model": MODELS[who],
              "effort": EFFORT}
    start = time.time()
    with tempfile.TemporaryDirectory() as empty:
        try:
            done = subprocess.run(command(who), input=prompt(group, order), cwd=empty,
                                  env=environment, capture_output=True, text=True, timeout=TIMEOUT)
            record["exit"] = done.returncode
            record.update((read_claude if who == "claude" else read_codex)(done.stdout))
        except subprocess.TimeoutExpired:
            record.update({"exit": None, "failure": "timeout"})
        except (ValueError, KeyError, TypeError):
            record["failure"] = "unreadable-output"
    record["seconds"] = round(time.time() - start)
    with open(target, "x") as out:
        json.dump(record, out, indent=1, sort_keys=True, ensure_ascii=False)
        out.write("\n")
    return f"{record['seconds']:4d} s  {target.name} {record.get('failure', '')}"


def main():
    directory = pathlib.Path(sys.argv[1])
    (directory / "cevap").mkdir(exist_ok=True)
    numbers = sorted(int(p.stem[5:]) for p in directory.glob("grup-*.json"))
    calls = [(directory, n, who, order) for n in numbers for order in "ab" for who in MODELS]
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        for line in pool.map(lambda c: ask(*c), calls):
            print(line, flush=True)


if __name__ == "__main__":
    main()
