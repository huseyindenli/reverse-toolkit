#!/usr/bin/python3
"""Teeth S01-S22 and named mutants MS01-MS31 for tools/evidence-secret-scan.py.

Normative source: governance/DECISIONS.md S-0020 + S-0020-A1 (P-0029) and
S-0020-A2 (P-0030).

    tests/evidence-secret-scan.py run --tool T --receipt-dir D
    tests/evidence-secret-scan.py single --tool T --test ID

Both commands require exactly the four environment keys HOME, LANG, LC_ALL
and PATH and refuse UID 0.  ``single`` runs one tooth and prints exactly one
JSON line: {"status":"pass","test":ID} with exit 0, or
{"check":"Sxx.k","observed":OBS,"status":"fail","test":ID} with exit 1, where
OBS comes from the closed vocabulary of A1 3.5.

``run`` runs every tooth against the given tool and every mutant against its
bound tooth, each in its own child.  A mutant is an anchored text
substitution in the tool (target ``tool``) or in this file (target ``test``,
run as a mutated ``single`` against the given tool): the old fragment must
occur exactly once, the copy must compile.  GREEN needs exit 0, the exact
pass line and an empty stderr; RED needs exit 1, the exact expected fail
line and an empty stderr; anything else is a harness error (A2 2).
``run`` writes D/receipt.tsv (schema reverse-evidence-secret-scan-tests/2).

CLI teeth start the tool as a ``/usr/bin/python3 -I -B`` child whose
environment is the four allowlisted keys plus synthetic closed-name values.
Every positive fixture is assembled at run time, so this source itself gives
0 hits in every scanner channel.
"""

from __future__ import annotations

import hashlib
import importlib.util
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile

PYTHON = "/usr/bin/python3"
ALLOWLIST = ("HOME", "LANG", "LC_ALL", "PATH")
CLOSED = (b"ANTHROPIC_API_KEY", b"OPENAI_API_KEY", b"OPENROUTER_API_KEY", b"SAKANA_API_KEY")
PERMITTED_VALUE = b"REDACTED-" + b"R0017-A1"
PERMITTED_TOKEN = b"sk-" + b"synthetic-fixture-1234567890"
RECEIPT_KEYS = {
    "channels",
    "closed-names",
    "hit-paths",
    "inventory",
    "not-run-count",
    "roots",
    "schema",
    "status",
    "value-channel",
}
CHILD_TIMEOUT = 300


class Fail(Exception):
    def __init__(self, check: str, observed: str) -> None:
        super().__init__(check, observed)
        self.check = check
        self.observed = observed


def synthetic(tag: str) -> bytes:
    """A synthetic closed-name value of at least 24 ASCII characters."""
    return b"synthetic-" + tag.encode("ascii") + b"-" + b"Qv7Lm2Xc9Rt4Wb8Nz3Kp"


def runtime_token() -> bytes:
    """A provider-pattern token assembled at run time (24 characters)."""
    return b"sk-" + b"Zq" * 12


def expect(check: str, observed: str, wanted: str) -> None:
    if observed != wanted:
        raise Fail(check, observed)


def require(check: str, condition: bool, observed: str = "mismatch") -> None:
    if not condition:
        raise Fail(check, observed)


def json_line(value: dict) -> bytes:
    return json.dumps(value, sort_keys=True, separators=(",", ":")).encode("ascii") + b"\n"


def green_verdict(proc, test_id: str) -> bool:
    """A2 2.1: exact exit 0, exact pass line, empty stderr."""
    clean = proc is not None and proc.stderr == b""
    return clean and proc.returncode == 0 and proc.stdout == json_line({"status": "pass", "test": test_id})


def red_verdict(proc, wanted: bytes) -> bool:
    """A2 2.2: exact exit 1, exact expected fail line, empty stderr."""
    quiet = proc is not None and proc.stderr == b""
    return quiet and proc.returncode == 1 and proc.stdout == wanted


def load_tool(path: str):
    spec = importlib.util.spec_from_file_location("evidence_secret_scan_under_test", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def receipt_of(stdout: bytes):
    """The parsed CLI receipt, or None when stdout is not a valid receipt."""
    if not stdout.endswith(b"\n") or stdout.count(b"\n") != 1:
        return None
    try:
        document = json.loads(stdout)
    except ValueError:
        return None
    if not isinstance(document, dict) or set(document) != RECEIPT_KEYS:
        return None
    if document["schema"] != "reverse-evidence-secret-scan/1":
        return None
    return document


def observe(proc) -> str:
    """Closed CLI vocabulary: exit=0, exit=1, exit=73:<code>; else mismatch."""
    if proc is None:
        return "mismatch"
    if proc.returncode == 73:
        err = proc.stderr
        if proc.stdout == b"" and err.startswith(b"failure-code=") and err.count(b"\n") == 1 and err.endswith(b"\n"):
            code = err[len(b"failure-code=") : -1].split(b" ", 1)[0]
            return "exit=73:" + code.decode("ascii", "replace")
        return "mismatch"
    if proc.returncode in (0, 1):
        if proc.stderr != b"" or receipt_of(proc.stdout) is None:
            return "mismatch"
        return "exit=%d" % proc.returncode
    return "mismatch"


def observe_call(module, function, *args) -> str:
    """Closed internal vocabulary: no-error, error:<code>, exception."""
    try:
        function(*args)
    except module.ScanError as error:
        return "error:" + error.code
    except Exception:
        return "exception"
    return "no-error"


def channel(document: dict, name: str) -> list:
    for triple in document["channels"]:
        if triple[0] == name:
            return triple[1:]
    return []


class Context:
    """Fresh temporary fixtures for one tooth."""

    def __init__(self, tool: str, module) -> None:
        self.tool = tool
        self.module = module
        self.base = tempfile.mkdtemp(prefix="ess-")
        self.count = 0

    def root(self, files: dict | None = None) -> str:
        self.count += 1
        path = os.path.join(self.base, "root%d" % self.count)
        os.mkdir(path, 0o700)
        for name, data in (files or {}).items():
            with open(os.path.join(os.fsencode(path), name), "wb") as handle:
                handle.write(data)
        return path

    def named_root(self, name: bytes) -> bytes:
        path = os.path.join(os.fsencode(self.base), name)
        os.mkdir(path, 0o700)
        return path

    def cli(self, roots: list, values: dict, cwd: str | None = None):
        environment = {key.encode("ascii"): os.environb[key.encode("ascii")] for key in ALLOWLIST}
        environment.update(values)
        try:
            return subprocess.run(
                [PYTHON, "-I", "-B", self.tool, "scan", *roots],
                env=environment,
                cwd=cwd or self.base,
                stdin=subprocess.DEVNULL,
                capture_output=True,
                timeout=CHILD_TIMEOUT,
            )
        except subprocess.TimeoutExpired:
            return None

    def close(self) -> None:
        for directory, names, files in os.walk(self.base):
            for name in names + files:
                path = os.path.join(directory, name)
                if not os.path.islink(path):
                    os.chmod(path, 0o700)
        shutil.rmtree(self.base)


def receipt(check: str, proc) -> dict:
    document = receipt_of(proc.stdout)
    require(check, document is not None)
    return document


# --------------------------------------------------------------------------
# Teeth


def tooth_s01(ctx: Context) -> None:
    value = synthetic("s01")
    environment = {CLOSED[2]: value}
    root = ctx.root({b"a.txt": b"prefix " + value + b" suffix\n"})
    proc = ctx.cli([root], environment)
    expect("S01.1", observe(proc), "exit=1")
    document = receipt("S01.1", proc)
    require(
        "S01.1",
        channel(document, "current-value") == [1, 1]
        and channel(document, "assignment") == [0, 0]
        and channel(document, "provider-pattern") == [0, 0],
    )
    require("S01.2", value not in proc.stdout and value not in proc.stderr, "value-present")
    os.unlink(os.path.join(root, "a.txt"))
    expect("S01.3", observe(ctx.cli([root], environment)), "exit=0")


def tooth_s02(ctx: Context) -> None:
    name = CLOSED[1]
    value = synthetic("s02")
    escaped = name[:-1] + b"\\u%04x" % name[-1]

    def member(key: bytes, text: bytes) -> bytes:
        return b'{"' + key + b'": "' + text + b'"}\n'

    proc = ctx.cli([ctx.root({b"m.json": member(name, value)})], {})
    expect("S02.1", observe(proc), "exit=1")
    require("S02.1", channel(receipt("S02.1", proc), "assignment") == [1, 1])
    expect("S02.2", observe(ctx.cli([ctx.root({b"m.json": member(escaped, value)})], {})), "exit=1")
    expect("S02.3", observe(ctx.cli([ctx.root({b"m.json": member(name, b"")})], {})), "exit=0")
    expect("S02.4", observe(ctx.cli([ctx.root({b"m.json": member(name, PERMITTED_VALUE)})], {})), "exit=0")
    longer = member(name, PERMITTED_VALUE + b"X")
    expect("S02.5", observe(ctx.cli([ctx.root({b"m.json": longer})], {})), "exit=1")
    shifted = b'x "a": "' + name + b'": "' + value + b'"\n'
    expect("S02.6", observe(ctx.cli([ctx.root({b"m.txt": shifted})], {})), "exit=1")


def tooth_s03(ctx: Context) -> None:
    name = CLOSED[3]
    value = synthetic("s03")
    exported = b"export " + name + b"=" + value + b"\n"
    expect("S03.1", observe(ctx.cli([ctx.root({b"e.sh": exported})], {})), "exit=1")
    indented = b"  " + name + b"='" + value + b"'\n"
    expect("S03.2", observe(ctx.cli([ctx.root({b"e.sh": indented})], {})), "exit=1")
    declared = b"declare -x " + name + b'="' + value + b'"\n'
    expect("S03.3", observe(ctx.cli([ctx.root({b"e.sh": declared})], {})), "exit=1")
    quiet = name + b"=\n" + name + b'=""\n' + name + b"=" + PERMITTED_VALUE + b"\n"
    expect("S03.4", observe(ctx.cli([ctx.root({b"e.sh": quiet})], {})), "exit=0")


def tooth_s04(ctx: Context) -> None:
    name = CLOSED[0]
    value = synthetic("s04")
    single = b"environ({'" + name + b"': '" + value + b"'})\n"
    expect("S04.1", observe(ctx.cli([ctx.root({b"r.txt": single})], {})), "exit=1")
    double = b"{'" + name + b"': \"" + value + b"\"}\n"
    expect("S04.2", observe(ctx.cli([ctx.root({b"r.txt": double})], {})), "exit=1")
    blank = b"{'" + name + b"': ''}\n"
    expect("S04.3", observe(ctx.cli([ctx.root({b"r.txt": blank})], {})), "exit=0")


def tooth_s05(ctx: Context) -> None:
    token = runtime_token()
    expect("S05.1", observe(ctx.cli([ctx.root({b"t.txt": b"token " + token + b"\n"})], {})), "exit=1")
    permitted = b"token " + PERMITTED_TOKEN + b"\n"
    expect("S05.2", observe(ctx.cli([ctx.root({b"t.txt": permitted})], {})), "exit=0")
    longer = b"token " + PERMITTED_TOKEN + b"Z\n"
    expect("S05.3", observe(ctx.cli([ctx.root({b"t.txt": longer})], {})), "exit=1")


def tooth_s06(ctx: Context) -> None:
    text = b"MONKEY KEYBOARD TOKENIZE PASSWORDLESS SECRETARY API_KEY\n"
    expect("S06.1", observe(ctx.cli([ctx.root({b"w.txt": text})], {})), "exit=0")


def tooth_s07(ctx: Context) -> None:
    name = CLOSED[2]
    value = synthetic("s07")
    text = (
        b"text `" + name + b"=" + value + b"` text\n"
        + b"| " + name + b" | cell |\n"
        + b'["' + name + b'", "other"]\n'
        + b'{"name": "' + name + b'"}\n'
        + b'getenv("' + name + b'")\n'
        + b"see " + name + b"=" + value + b" here\n"
    )
    expect("S07.1", observe(ctx.cli([ctx.root({b"ledger.md": text})], {})), "exit=0")


def tooth_s08(ctx: Context) -> None:
    root = ctx.root({b"locked.txt": b"clean\n"})
    path = os.path.join(root, "locked.txt")
    os.chmod(path, 0)
    expect("S08.1", observe(ctx.cli([root], {})), "exit=73:unreadable-file")
    os.chmod(path, 0o600)
    expect("S08.2", observe(ctx.cli([root], {})), "exit=0")


def tooth_s09(ctx: Context) -> None:
    module = ctx.module
    root = ctx.root({b"f.txt": b"stable\n"})
    full = os.fsencode(os.path.join(root, "f.txt"))
    expected = module.identity(os.lstat(full))

    def grow() -> None:
        with open(full, "ab") as handle:
            handle.write(b"grown\n")

    observed = observe_call(module, module.stable_read, full, expected, 0, b"f.txt", grow)
    expect("S09.1", observed, "error:file-changed-during-scan")


def tooth_s10(ctx: Context) -> None:
    module = ctx.module
    root = ctx.root({b"f.txt": b"clean\n"})

    def add() -> None:
        with open(os.path.join(root, "late.txt"), "wb") as handle:
            handle.write(b"late\n")

    observed = observe_call(module, module.scan_roots, [os.fsencode(root)], [], add)
    expect("S10.1", observed, "error:root-changed-during-scan")


def tooth_s11(ctx: Context) -> None:
    module = ctx.module
    token = runtime_token()
    outside = ctx.root({b"secret.txt": b"token " + token + b"\n"})
    root = ctx.root()
    os.symlink(os.path.join(outside, "secret.txt"), os.path.join(root, "link"))
    proc = ctx.cli([root], {})
    expect("S11.1", observe(proc), "exit=0")
    require("S11.1", receipt("S11.1", proc)["inventory"]["symlinks"] == 1)
    named = ctx.root()
    # "/" is outside the token character class, so the token boundary holds.
    os.symlink(b"dangling/" + token, os.path.join(os.fsencode(named), b"link"))
    expect("S11.2", observe(ctx.cli([named], {})), "exit=1")
    real = ctx.root()
    linked_root = os.path.join(ctx.base, "root-link")
    os.symlink(real, linked_root)
    expect("S11.3", observe(ctx.cli([linked_root], {})), "exit=73:root-symlink")
    moving_root = ctx.root()
    moving = os.fsencode(os.path.join(moving_root, "moving"))
    os.symlink(b"t1", moving)

    def retarget() -> None:
        os.unlink(moving)
        os.symlink(b"target-two-is-longer", moving)

    observed = observe_call(module, module.symlink_entry, 0, moving, b"moving", retarget)
    expect("S11.4", observed, "error:symlink-changed-during-scan")


def tooth_s12(ctx: Context) -> None:
    module = ctx.module
    statuses, values = module.value_channel({CLOSED[0]: b""})
    if "ran" in statuses:
        raise Fail("S12.1", "ran-present")
    require("S12.1", statuses == ["not-run"] * 4 and values == [] and statuses.count("not-run") == 4)
    value = synthetic("s12")
    statuses, values = module.value_channel({CLOSED[3]: value})
    require("S12.2", statuses == ["not-run", "not-run", "not-run", "ran"] and values == [value])
    proc = ctx.cli([ctx.root({b"clean.txt": b"clean\n"})], {CLOSED[0]: b""})
    expect("S12.3", observe(proc), "exit=0")
    document = receipt("S12.3", proc)
    require("S12.3", document["value-channel"] == ["not-run"] * 4 and document["not-run-count"] == 4)


def tooth_s13(ctx: Context) -> None:
    module = ctx.module
    value = synthetic("s13")
    out, err = io.BytesIO(), io.BytesIO()
    observed = observe_call(module, module.emit, out, err, b"x" + value + b"\n", b"", [value])
    expect("S13.1", observed, "error:output-self-hit")
    require("S13.1", out.getvalue() == b"" and err.getvalue() == b"")
    out, err = io.BytesIO(), io.BytesIO()
    observed = observe_call(module, module.emit, out, err, b"clean\n", b"", [value])
    expect("S13.2", observed, "no-error")
    require("S13.2", out.getvalue() == b"clean\n" and err.getvalue() == b"")


def tooth_s14(ctx: Context) -> None:
    value = synthetic("s14")
    root = ctx.root({value: b"clean\n"})
    proc = ctx.cli([root], {CLOSED[1]: value})
    expect("S14.1", observe(proc), "exit=1")
    require("S14.2", receipt("S14.2", proc)["hit-paths"] == [[0, "redacted"]], "not-redacted")
    require("S14.3", value not in proc.stdout and value not in proc.stderr, "value-present")


def tooth_s15(ctx: Context) -> None:
    root = ctx.root()
    expect("S15.1", observe(ctx.cli([root, root], {})), "exit=73:root-duplicate")
    parent = ctx.root()
    child = os.path.join(parent, "sub")
    os.mkdir(child)
    expect("S15.2", observe(ctx.cli([parent, child], {})), "exit=73:root-overlap")
    relative = ctx.root()
    observed = observe(ctx.cli([os.path.basename(relative)], {}, cwd=ctx.base))
    expect("S15.3", observed, "exit=73:root-not-canonical")
    real = ctx.root()
    os.mkdir(os.path.join(real, "sub"))
    ancestor = os.path.join(ctx.base, "ancestor-link")
    os.symlink(real, ancestor)
    observed = observe(ctx.cli([os.path.join(ancestor, "sub")], {}))
    expect("S15.4", observed, "exit=73:root-not-canonical")
    holder = ctx.root({b"plain.txt": b"clean\n"})
    observed = observe(ctx.cli([os.path.join(holder, "plain.txt")], {}))
    expect("S15.5", observed, "exit=73:root-not-directory")


def tooth_s16(ctx: Context) -> None:
    root = ctx.root()
    os.mkfifo(os.path.join(root, "pipe"))
    expect("S16.1", observe(ctx.cli([root], {})), "exit=73:special-file")


def tooth_s17(ctx: Context) -> None:
    module = ctx.module
    other = os.path.join(ctx.base, "other-interpreter")
    with open(other, "wb") as handle:
        handle.write(b"not the frozen interpreter\n")
    observed = observe_call(module, module.verify_runtime, other, module.EXPECTED_VERSION)
    expect("S17.1", observed, "error:runtime-mismatch")
    observed = observe_call(module, module.verify_runtime, sys.executable, (3, 12, 4))
    expect("S17.2", observed, "error:runtime-mismatch")


def tooth_s18(ctx: Context) -> None:
    module = ctx.module

    def record(rel: bytes, kind: str = "f"):
        return module.Entry(0, rel, kind, 0, 0, 0, 0)

    # Codex's two inventories from the S-0020 review (finding F4).
    first = [record(b"", "d"), record(b"a\n0\tf\tb"), record(b"c")]
    second = [record(b"", "d"), record(b"a"), record(b"b\n0\tf\tc")]
    if module.path_list_sha256(first) == module.path_list_sha256(second):
        raise Fail("S18.1", "equal")


def tooth_s19(ctx: Context) -> None:
    value = b"synthetic-\xff\xfe-" + b"Qv7Lm2Xc9Rt4Wb8Nz3Kp"
    root = ctx.root({b"raw.bin": b"x" + value + b"x\n"})
    proc = ctx.cli([root], {CLOSED[2]: value})
    expect("S19.1", observe(proc), "exit=1")
    require("S19.2", value not in proc.stdout and value not in proc.stderr, "value-present")


def tooth_s20(ctx: Context) -> None:
    module = ctx.module
    root = ctx.root()
    out, err = io.BytesIO(), io.BytesIO()

    def fault() -> None:
        raise RuntimeError("synthetic fault")

    try:
        code = module.main(["scan", root], {}, out, err, fault)
    except Exception:
        raise Fail("S20.1", "exception") from None
    require(
        "S20.1",
        code == 73 and out.getvalue() == b"" and err.getvalue() == b"failure-code=internal-error\n",
    )


def tooth_s21(ctx: Context) -> None:
    raw_value = b"synthetic-\xff\xfe-" + b"Qv7Lm2Xc9Rt4Wb8Nz3Kp"
    raw_root = ctx.named_root(b"root-" + raw_value)
    proc = ctx.cli([raw_root], {CLOSED[2]: raw_value})
    expect("S21.1", observe(proc), "exit=73:output-self-hit")
    text_value = "synthetic-éè-Qv7Lm2Xc9Rt4Wb8Nz3Kp".encode("utf-8")
    text_root = ctx.named_root(b"root-" + text_value)
    proc = ctx.cli([text_root], {CLOSED[1]: text_value})
    expect("S21.2", observe(proc), "exit=73:output-self-hit")
    proc = ctx.cli([raw_root], {})
    expect("S21.3", observe(proc), "exit=0")
    require("S21.3", os.fsencode(receipt("S21.3", proc)["roots"][0]) == raw_root)


def tooth_s22(ctx: Context) -> None:
    test_id = "S00-SYNTHETIC"
    passing = json_line({"status": "pass", "test": test_id})
    wanted = json_line({"check": "S00.1", "observed": "exit=0", "status": "fail", "test": test_id})

    def result(code: int, out: bytes, err: bytes):
        return subprocess.CompletedProcess([], code, out, err)

    if green_verdict(result(0, passing, b"noise\n"), test_id):
        raise Fail("S22.1", "accepted")
    if red_verdict(result(73, wanted, b""), wanted):
        raise Fail("S22.2", "accepted")
    if red_verdict(result(1, wanted, b"Traceback\n"), wanted):
        raise Fail("S22.3", "accepted")
    if not green_verdict(result(0, passing, b""), test_id):
        raise Fail("S22.4", "rejected")
    if not red_verdict(result(1, wanted, b""), wanted):
        raise Fail("S22.5", "rejected")


TEETH = (
    ("S01-CURRENT-VALUE-RED", tooth_s01),
    ("S02-JSON-ASSIGNMENT-RED", tooth_s02),
    ("S03-SHELL-ASSIGNMENT-RED", tooth_s03),
    ("S04-PYTHON-REPR-RED", tooth_s04),
    ("S05-PROVIDER-PATTERN-RED", tooth_s05),
    ("S06-BARE-SUBSTRING-GREEN", tooth_s06),
    ("S07-LEDGER-MENTION-GREEN", tooth_s07),
    ("S08-UNREADABLE-FAIL-CLOSED", tooth_s08),
    ("S09-CHANGED-FILE-FAIL-CLOSED", tooth_s09),
    ("S10-ROOT-CHANGED-FAIL-CLOSED", tooth_s10),
    ("S11-SYMLINK", tooth_s11),
    ("S12-NOT-RUN-LABELLING", tooth_s12),
    ("S13-OUTPUT-SELF-SCAN", tooth_s13),
    ("S14-PATH-REDACTION", tooth_s14),
    ("S15-ROOT-VALIDATION", tooth_s15),
    ("S16-SPECIAL-FILE-FAIL-CLOSED", tooth_s16),
    ("S17-RUNTIME-ENVELOPE-RED", tooth_s17),
    ("S18-PATH-LIST-INJECTIVE", tooth_s18),
    ("S19-NON-UTF8-VALUE", tooth_s19),
    ("S20-INTERNAL-ERROR-ENVELOPE", tooth_s20),
    ("S21-ROOT-VALUE-SELF-SCAN", tooth_s21),
    ("S22-HARNESS-VERDICT", tooth_s22),
)

# (id, target, old fragment, new fragment, bound tooth, expected check, expected observation).
# Test-target fragments are assembled with + so that this table never repeats
# its own anchor (the anchor must occur exactly once in the mutated file).
MUTANTS = (
    (
        "MS01-CURRENT-VALUE-DISABLED",
        "tool",
        "return sum(data.count(value) for value in values)",
        "return 0",
        "S01-CURRENT-VALUE-RED",
        "S01.1",
        "exit=0",
    ),
    (
        "MS02-JSON-GRAMMAR-DISABLED",
        "tool",
        "return count_json_members(data) + count_shell(data)",
        "return count_shell(data)",
        "S02-JSON-ASSIGNMENT-RED",
        "S02.1",
        "exit=0",
    ),
    (
        "MS03-JSON-KEY-DECODE-DISABLED",
        "tool",
        'key = json.loads(found.group(1).decode("utf-8"))',
        'key = found.group(1)[1:-1].decode("utf-8")',
        "S02-JSON-ASSIGNMENT-RED",
        "S02.2",
        "exit=0",
    ),
    (
        "MS04-JSON-ALIGNED-ONLY",
        "tool",
        "start = data.find(b'\"', start + 1)",
        "start = data.find(b'\"', found.end() if found is not None else start + 1)",
        "S02-JSON-ASSIGNMENT-RED",
        "S02.6",
        "exit=0",
    ),
    (
        "MS05-PERMITTED-VALUE-PREFIX",
        "tool",
        'return value != "" and value != PERMITTED_TEXT',
        'return value != "" and not value.startswith(PERMITTED_TEXT)',
        "S02-JSON-ASSIGNMENT-RED",
        "S02.5",
        "exit=0",
    ),
    (
        "MS06-SHELL-GRAMMAR-DISABLED",
        "tool",
        " + count_shell(data) + ",
        " + ",
        "S03-SHELL-ASSIGNMENT-RED",
        "S03.1",
        "exit=0",
    ),
    (
        "MS07-SHELL-DECLARE-PREFIX-DISABLED",
        "tool",
        r"|declare[ \t]+-[A-Za-z]*x[A-Za-z]*[ \t]+",
        "",
        "S03-SHELL-ASSIGNMENT-RED",
        "S03.3",
        "exit=0",
    ),
    (
        "MS08-PYTHON-REPR-DISABLED",
        "tool",
        " + count_python(data)",
        "",
        "S04-PYTHON-REPR-RED",
        "S04.1",
        "exit=0",
    ),
    (
        "MS09-PROVIDER-PATTERN-DISABLED",
        "tool",
        "return sum(1 for token in PROVIDER_PATTERN.findall(data) if token != PERMITTED_TOKEN)",
        "return 0",
        "S05-PROVIDER-PATTERN-RED",
        "S05.1",
        "exit=0",
    ),
    (
        "MS10-ALLOWLIST-PREFIX-MATCH",
        "tool",
        "if token != PERMITTED_TOKEN)",
        "if not token.startswith(PERMITTED_TOKEN))",
        "S05-PROVIDER-PATTERN-RED",
        "S05.3",
        "exit=0",
    ),
    (
        "MS11-BARE-SUBSTRING-SCAN",
        "tool",
        "counts[1] += count_assignments(data)",
        'counts[1] += count_assignments(data) + len(re.findall(rb"KEY|TOKEN|SECRET|PASSWORD", data))',
        "S06-BARE-SUBSTRING-GREEN",
        "S06.1",
        "exit=1",
    ),
    (
        "MS12-PROSE-MENTION-AS-ASSIGNMENT",
        "tool",
        "counts[1] += count_assignments(data)",
        'counts[1] += count_assignments(data) + len(re.findall(rb"(?:" + _NAMES + rb")[=:]", data))',
        "S07-LEDGER-MENTION-GREEN",
        "S07.1",
        "exit=1",
    ),
    (
        "MS13-UNREADABLE-IGNORED",
        "tool",
        'raise ScanError("unreadable-file", index, rel) from None',
        'return b""',
        "S08-UNREADABLE-FAIL-CLOSED",
        "S08.1",
        "exit=0",
    ),
    (
        "MS14-FILE-CHANGE-CHECK-DISABLED",
        "tool",
        "return observed != expected or identity(opened) != observed or identity(after) != observed or length != opened.st_size",
        "return False",
        "S09-CHANGED-FILE-FAIL-CLOSED",
        "S09.1",
        "no-error",
    ),
    (
        "MS15-REINVENTORY-DISABLED",
        "tool",
        "if again != records:",
        "if False:",
        "S10-ROOT-CHANGED-FAIL-CLOSED",
        "S10.1",
        "no-error",
    ),
    (
        "MS16-SYMLINK-FOLLOWED",
        "tool",
        "link_bytes = entry.target",
        'link_bytes = entry.target + open(full, "rb").read()',
        "S11-SYMLINK",
        "S11.1",
        "exit=1",
    ),
    (
        "MS17-SYMLINK-TARGET-UNSCANNED",
        "tool",
        "link_bytes = entry.target",
        'link_bytes = b""',
        "S11-SYMLINK",
        "S11.2",
        "exit=0",
    ),
    (
        "MS18-SYMLINK-BRACKET-DISABLED",
        "tool",
        "second = os.lstat(full)",
        "second = first",
        "S11-SYMLINK",
        "S11.4",
        "no-error",
    ),
    (
        "MS19-EMPTY-VALUE-AS-RAN",
        "tool",
        "        if current:\n",
        "        if current is not None:\n",
        "S12-NOT-RUN-LABELLING",
        "S12.1",
        "ran-present",
    ),
    (
        "MS20-SELF-SCAN-DISABLED",
        "tool",
        "if self_hits(out_bytes, values) or self_hits(err_bytes, values):",
        "if False:",
        "S13-OUTPUT-SELF-SCAN",
        "S13.1",
        "no-error",
    ),
    (
        "MS21-PATH-REDACTION-DISABLED",
        "tool",
        'shown = "redacted" if path_carries_hit(entry.rel, values) else os.fsdecode(entry.rel)',
        "shown = os.fsdecode(entry.rel)",
        "S14-PATH-REDACTION",
        "S14.1",
        "exit=73:output-self-hit",
    ),
    (
        "MS22-OVERLAP-CHECK-DISABLED",
        "tool",
        'raise ScanError("root-overlap")',
        "pass",
        "S15-ROOT-VALIDATION",
        "S15.2",
        "exit=0",
    ),
    (
        "MS23-SPECIAL-FILE-IGNORED",
        "tool",
        'raise ScanError("special-file", index, child_rel)',
        "continue",
        "S16-SPECIAL-FILE-FAIL-CLOSED",
        "S16.1",
        "exit=0",
    ),
    (
        "MS24-RUNTIME-CHECK-DISABLED",
        "tool",
        "if version != EXPECTED_VERSION or file_sha256(executable) != EXPECTED_PYTHON_SHA256:",
        "if False:",
        "S17-RUNTIME-ENVELOPE-RED",
        "S17.1",
        "no-error",
    ),
    (
        "MS25-PATH-LIST-UNFRAMED",
        "tool",
        'digest.update(b"%d:%s:%d:%s" % (entry.root_index, entry.kind.encode("ascii"), len(entry.rel), entry.rel))',
        r'digest.update(b"%d\t%s\t%s\n" % (entry.root_index, entry.kind.encode("ascii"), entry.rel))',
        "S18-PATH-LIST-INJECTIVE",
        "S18.1",
        "equal",
    ),
    (
        "MS26-ENVIRON-STR-ENCODE",
        "tool",
        "environ = os.environb",
        'environ = {key.encode("utf-8"): item.encode("utf-8") for key, item in os.environ.items()}',
        "S19-NON-UTF8-VALUE",
        "S19.1",
        "exit=73:internal-error",
    ),
    (
        "MS27-INTERNAL-HANDLER-REMOVED",
        "tool",
        "except BaseException:",
        "except GeneratorExit:",
        "S20-INTERNAL-ERROR-ENVELOPE",
        "S20.1",
        "exception",
    ),
    (
        "MS28-ROOT-RAW-CHECK-DISABLED",
        "tool",
        "if path_carries_hit(root, values):",
        "if False:",
        "S21-ROOT-VALUE-SELF-SCAN",
        "S21.1",
        "exit=0",
    ),
    (
        "MS29-HARNESS-GREEN-STDERR-IGNORED",
        "test",
        "clean = proc is not None " + 'and proc.stderr == b""',
        "clean = proc is not None",
        "S22-HARNESS-VERDICT",
        "S22.1",
        "accepted",
    ),
    (
        "MS30-HARNESS-RED-ANY-NONZERO",
        "test",
        "return quiet and proc.returncode " + "== 1 and proc.stdout == wanted",
        "return quiet and proc.returncode != 0 and proc.stdout == wanted",
        "S22-HARNESS-VERDICT",
        "S22.2",
        "accepted",
    ),
    (
        "MS31-HARNESS-RED-STDERR-IGNORED",
        "test",
        "quiet = proc is not None " + 'and proc.stderr == b""',
        "quiet = proc is not None",
        "S22-HARNESS-VERDICT",
        "S22.3",
        "accepted",
    ),
)


# --------------------------------------------------------------------------
# Commands


def refuse(code: str) -> int:
    sys.stderr.write("failure-code=%s\n" % code)
    return 73


def environment_ok() -> str | None:
    if sorted(os.environ) != sorted(ALLOWLIST):
        return "environment-not-allowlisted"
    if os.getuid() == 0:
        return "root-uid"
    return None


def single(tool: str, test_id: str) -> int:
    teeth = dict(TEETH)
    if test_id not in teeth:
        return refuse("unknown-test")
    module = load_tool(tool)
    ctx = Context(tool, module)
    try:
        teeth[test_id](ctx)
    except Fail as failure:
        sys.stdout.buffer.write(
            json_line({"check": failure.check, "observed": failure.observed, "status": "fail", "test": test_id})
        )
        return 1
    finally:
        ctx.close()
    sys.stdout.buffer.write(json_line({"status": "pass", "test": test_id}))
    return 0


def child(tool: str, test_id: str, test_path: str | None = None):
    """One ``single`` child in the exact allowlisted environment."""
    environment = {key: os.environ[key] for key in ALLOWLIST}
    script = test_path or os.path.abspath(__file__)
    try:
        return subprocess.run(
            [PYTHON, "-I", "-B", script, "single", "--tool", tool, "--test", test_id],
            env=environment,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            timeout=CHILD_TIMEOUT * 20,
        )
    except subprocess.TimeoutExpired:
        return None


def shown(proc) -> str:
    """Value-free child summary for the receipt (A2 2.4)."""
    if proc is None:
        return "timeout"
    return json.dumps(
        {
            "exit": proc.returncode,
            "stderr-empty": proc.stderr == b"",
            "stdout": proc.stdout.decode("utf-8", "replace").rstrip("\n"),
        },
        sort_keys=True,
        separators=(",", ":"),
    )


def sha256_of(path: str) -> str:
    with open(path, "rb") as handle:
        return hashlib.sha256(handle.read()).hexdigest()


def run(tool: str, receipt_dir: str) -> int:
    tool = os.path.abspath(tool)
    test = os.path.abspath(__file__)
    sources = {}
    for target, path in (("tool", tool), ("test", test)):
        with open(path, "r", encoding="utf-8") as handle:
            sources[target] = handle.read()
    os.mkdir(receipt_dir, 0o700)
    rows = [
        ("schema", "reverse-evidence-secret-scan-tests/2"),
        ("tool-sha256", sha256_of(tool)),
        ("test-sha256", sha256_of(test)),
    ]
    green = 0
    for test_id, _ in TEETH:
        proc = child(tool, test_id)
        passed = green_verdict(proc, test_id)
        green += passed
        rows.append(("tooth", test_id, "green" if passed else "not-green", shown(proc)))
    red = 0
    for mutant_id, target, old, new, tooth, check, observation in MUTANTS:
        head = ("mutant", mutant_id, target, tooth, check, observation)
        source = sources[target]
        anchors = source.count(old)
        if anchors != 1:
            rows.append(head + ("anchor-count-%d" % anchors, "not-run"))
            continue
        mutated = source.replace(old, new, 1)
        try:
            compile(mutated, mutant_id, "exec")
        except SyntaxError:
            rows.append(head + ("compile-error", "not-run"))
            continue
        directory = tempfile.mkdtemp(prefix="ess-mutant-")
        try:
            path = os.path.join(directory, "evidence-secret-scan.py")
            with open(path, "w", encoding="utf-8") as handle:
                handle.write(mutated)
            if target == "tool":
                proc = child(path, tooth)
            else:
                proc = child(tool, tooth, path)
        finally:
            shutil.rmtree(directory)
        wanted = json_line({"check": check, "observed": observation, "status": "fail", "test": tooth})
        is_red = red_verdict(proc, wanted)
        red += is_red
        rows.append(head + ("red" if is_red else "not-red", shown(proc)))
    rows.append(("result", "green=%d/%d" % (green, len(TEETH)), "red=%d/%d" % (red, len(MUTANTS))))
    data = "".join("\t".join(row) + "\n" for row in rows).encode("utf-8")
    descriptor = os.open(
        os.path.join(receipt_dir, "receipt.tsv"), os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_CLOEXEC, 0o600
    )
    with os.fdopen(descriptor, "wb") as handle:
        handle.write(data)
    sys.stdout.write("teeth-green=%d/%d mutants-red=%d/%d\n" % (green, len(TEETH), red, len(MUTANTS)))
    return 0 if green == len(TEETH) and red == len(MUTANTS) else 1


def main(argv: list) -> int:
    problem = environment_ok()
    if problem is not None:
        return refuse(problem)
    if len(argv) == 5 and argv[0] == "run" and argv[1] == "--tool" and argv[3] == "--receipt-dir":
        return run(argv[2], argv[4])
    if len(argv) == 5 and argv[0] == "single" and argv[1] == "--tool" and argv[3] == "--test":
        return single(argv[2], argv[4])
    return refuse("usage")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
