#!/usr/bin/env python3
"""PANEL deneyini saklı ham cevaplardan puanlar (S-0052).

    python3 -I tools/panel-deneyi/puanla.py DENEY-DİZİNİ              sonucu JSON yazar
    python3 -I tools/panel-deneyi/puanla.py DENEY-DİZİNİ --paket NN   grubun PANEL paketini yazar

Model çağırmaz.  Ölçüler ve karar kuralı S-0052 kaydında önceden dondurulmuştur.
"""
import json
import math
import os
import pathlib
import re
import stat
import sys

SELF = "tools/panel-deneyi/puanla.py"   # paketteki iddiaları bu betik yazar
STANCES = {"supports", "contradicts", "uncertain"}
CALLS = [(who, order) for who in ("claude", "codex") for order in "ab"]
ARMS = {"panel": (("claude", "a"), ("codex", "b")),
        "claude-iki-kez": (("claude", "a"), ("claude", "b")),
        "codex-iki-kez": (("codex", "a"), ("codex", "b")),
        "panel-ikinci-esleme": (("codex", "a"), ("claude", "b"))}
# Dondurulan tasarım; kaydın kendi beyanı yerine bununla karşılaştırılır.
MODELS, EFFORT = {"claude": "claude-opus-5-5", "codex": "gpt-5.6-sol"}, "low"
MIN_GROUPS, ALPHA, MAX_FLAGGED = 10, 0.05, 0.40


def exact(value):
    """JSON türünü de ayıran karşılaştırma anahtarı: 1, 1.0 ve true farklıdır."""
    return json.dumps(value, sort_keys=True)


def unique_object(pairs):
    if len(dict(pairs)) != len(pairs):
        raise ValueError("yinelenen alan")
    return dict(pairs)


def expected_fields(identity):
    """(neden, alan, beklenen değer); kaydın beyanı değil, donmuş tasarım belirler."""
    group, who, order = identity
    yield from (("wrong-identity", "group", group), ("wrong-identity", "who", who),
                ("wrong-identity", "order", order), ("call-failed", "exit", 0),
                ("call-failed", "error", False),
                # Codex güvenlik durdurmasını ayrı alanla bildirmez.
                ("safety-stop", "safety-stops", 0 if who == "claude" else None),
                ("other-model", "requested-model", MODELS[who]),
                ("other-model", "models", [MODELS[who]]), ("other-effort", "effort", EFFORT))
    # Claude kullandığı effort'u bildirmez; onun için yalnız istenen değer denetlenir.
    if who == "codex":
        yield "other-effort", "effort-used", EFFORT
    yield "tool-use", "turns", 1


def answers(record, ids, identity):
    """(cevaplar, None) veya (None, geçersizlik nedeni)."""
    if not isinstance(record, dict):
        return None, "malformed-record"
    for number, (reason, field, value) in enumerate(expected_fields(identity)):
        if number == 3 and "failure" in record:
            known = record["failure"] in ("timeout", "unreadable-output")
            return None, record["failure"] if known else "malformed-record"
        if field not in record or exact(record[field]) != exact(value):
            return None, reason
    steps = record.get("steps")
    answer = [] if identity[1] == "claude" else ["agent_message"]
    if not isinstance(steps, list) or [x for x in steps if x != "reasoning"] != answer:
        return None, "tool-use"
    try:
        found = re.search(r"\[.*\]", record["text"], re.S)
        rows = json.loads(found.group(0), object_pairs_hook=unique_object)
        result = {row["id"]: row["stance"] for row in rows}
        good = (all(type(row["id"]) is int for row in rows) and len(rows) == len(ids)
                and set(result) == set(ids) and set(result.values()) <= STANCES)
    except (AttributeError, ValueError, KeyError, TypeError, RecursionError):
        good = False
    return (result, None) if good else (None, "malformed-answer")


def read_record(path):
    """(kayıt, None) veya (None, neden); okunamayan yol puanlayıcıyı durdurmaz."""
    try:
        mode = os.lstat(path).st_mode
    except FileNotFoundError:
        return None, "missing-call"
    except OSError:
        return None, "malformed-record"
    if not stat.S_ISREG(mode):
        return None, "malformed-record"
    try:
        return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_object), None
    except (OSError, ValueError, RecursionError):
        return None, "malformed-record"


def load(directory):
    groups, invalid = [], []
    for path in sorted(directory.glob("grup-*.json")):
        number = int(path.stem[5:])
        items = {i["id"]: i for i in json.loads(path.read_text())["items"]}
        got = {}
        for call in CALLS:
            source = directory / "cevap" / f"{number:02d}-{call[0]}-{call[1]}.json"
            record, why = read_record(source)
            got[call] = None
            if not why:
                got[call], why = answers(record, items, (number, *call))
            if why:
                invalid.append({"call": source.stem, "reason": why})
        groups.append((number, items, got if all(got.values()) else None))
    return groups, invalid


def outcome(first, second, truth):
    if first != second or first == "uncertain":
        return "isaretli"
    return "dogru" if first == truth else "sessiz-yanlis"


def mcnemar(only_first, only_second):
    n = only_first + only_second
    tail = sum(math.comb(n, k) for k in range(min(only_first, only_second) + 1)) / 2**n
    return min(1.0, 2 * tail)


def score(directory):
    groups, invalid = load(directory)
    valid = [(items, got) for _, items, got in groups if got]
    outcomes = {arm: [outcome(got[x][i], got[y][i], items[i]["truth"])
                      for items, got in valid for i in sorted(items)]
                for arm, (x, y) in ARMS.items()}
    total = len(outcomes["panel"])
    single = {f"{who}-{order}": sum(got[who, order][i] == "contradicts" and items[i]["truth"] == "supports"
                                    or got[who, order][i] == "supports" and items[i]["truth"] == "contradicts"
                                    for items, got in valid for i in items)
              for who, order in CALLS}
    tests = {}
    for control in ("claude-iki-kez", "codex-iki-kez"):
        pairs = [(p == "sessiz-yanlis", c == "sessiz-yanlis")
                 for p, c in zip(outcomes["panel"], outcomes[control])]
        panel, other = pairs.count((True, False)), pairs.count((False, True))
        tests[control] = {"yalniz-panel": panel, "yalniz-kontrol": other, "p": mcnemar(panel, other)}
    low, high = sorted(tests.values(), key=lambda t: t["p"])
    low["p-holm"] = min(1.0, 2 * low["p"])
    high["p-holm"] = max(low["p-holm"], high["p"])
    counts = {arm: {k: o.count(k) for k in ("dogru", "isaretli", "sessiz-yanlis")}
              for arm, o in outcomes.items()}
    if len(valid) < MIN_GROUPS:
        decision = "inconclusive"
    elif (all(t["yalniz-panel"] < t["yalniz-kontrol"] and t["p-holm"] < ALPHA for t in tests.values())
          and counts["panel"]["isaretli"] <= MAX_FLAGGED * total):
        decision = "fayda-gosterildi"
    else:
        decision = "fayda-gosterilmedi"
    return {"grup": len(groups), "gecerli-grup": len(valid), "soru": total,
            "gecersiz-cagri": invalid, "kollar": counts, "tek-cevap-yanlis": single,
            "karsilastirma": tests, "karar": decision}


def package(directory, number):
    """Bir grubun PANEL kolu, ürünün paket biçiminde; doğru cevap pakete girmez."""
    _, items, got = next(g for g in load(directory)[0] if g[0] == number)
    if not got:
        raise SystemExit("puanla: grup geçersiz")

    def head(identity, kind, source, mode):
        return {"id": identity, "source-kind": kind, "source-id": source, "review-mode": mode,
                "scope": f"PANEL deneyi, grup {number}", "assumptions": None}
    claims, evidence = [], []
    for i, item in sorted(items.items()):
        ids = []
        for who, order in ARMS["panel"]:
            ids.append(f"D-{i}-{who}")
            evidence.append({**head(ids[-1], "model", who, "panel"), "claim-id": f"I-{i}",
                             "kind": "model-assessment", "execution": "ran",
                             "verdict": "unresolved", "detail": "ham cevap: cevap/ dizini",
                             "artifact-refs": [], "test-id": None, "verification-run-id": None,
                             "proof-model": None, "proof-check-kind": None,
                             "assessment-stance": got[who, order][i]})
        claims.append({**head(f"I-{i}", "tool", SELF, "panel"),
                       "statement": f"Her girdide f(a,b) = {item['claim']}", "evidence-ids": ids})
    return {"format": "reverse-review-package/1",
            "header": {**head("RAPOR", "tool", SELF, "panel"),
                       "title": f"PANEL deneyi, grup {number}"},
            "claims": claims, "evidence": evidence, "runs": []}


if __name__ == "__main__":
    where = pathlib.Path(sys.argv[1])
    result = package(where, int(sys.argv[3])) if sys.argv[2:3] == ["--paket"] else score(where)
    json.dump(result, sys.stdout, indent=1, sort_keys=True, ensure_ascii=False)
    print()
