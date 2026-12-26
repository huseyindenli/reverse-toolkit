#!/usr/bin/python3
"""Shared evidence secret scanner, contract ``reverse-evidence-secret-scan/1``.

Normative source: governance/DECISIONS.md S-0020 as corrected by S-0020-A1
(ratified in P-0029).  The only invocation is

    /usr/bin/python3 -I -B tools/evidence-secret-scan.py scan ROOT [ROOT ...]

The scanner is the single exception to the clean-environment rule of
AI-RULES.md section 5.  It reads exactly four closed names from its own
environment as raw bytes and keeps their values only in memory.  It starts
no child process, writes no file and reports only paths, counts, statuses
and stable failure codes; never a value, an excerpt, a value hash, an
offset or a length.

Exit 0: no hit (a ``not-run`` status may still be present).
Exit 1: at least one hit.
Exit 73: a contract failure; stdout stays blank and stderr carries one line.
"""

from __future__ import annotations

import hashlib
import json
import os
import re
import stat
import sys
from dataclasses import dataclass
from typing import BinaryIO, Callable, Mapping, Optional, Sequence

SCHEMA = "reverse-evidence-secret-scan/1"
EXPECTED_VERSION = (3, 12, 3)
EXPECTED_PYTHON_SHA256 = "665275d9e92ca17f6d04903b20c235ff1071d121c0a920ce1e08b6f234c7091a"

# Closed names in the frozen order (S-0020 3.5).  They appear in the output
# only as array elements, so the output never matches an assignment grammar.
CLOSED_NAMES = (
    b"ANTHROPIC_API_KEY",
    b"OPENAI_API_KEY",
    b"OPENROUTER_API_KEY",
    b"SAKANA_API_KEY",
)
CLOSED_TEXT = frozenset(name.decode("ascii") for name in CLOSED_NAMES)

# Exact permits (S-0020 3.6).  A prefix or suffix match is never a permit.
PERMITTED_VALUE = b"REDACTED-R0017-A1"
PERMITTED_TEXT = PERMITTED_VALUE.decode("ascii")
PERMITTED_TOKEN = b"sk-synthetic-fixture-1234567890"

_NAMES = b"|".join(re.escape(name) for name in CLOSED_NAMES)

# (b1) strict JSON string token and member (A1 2.1).
_JSON_STRING = rb'"(?:[^"\\\x00-\x1f]|\\["\\/bfnrt]|\\u[0-9a-fA-F]{4})*"'
JSON_MEMBER = re.compile(rb"(" + _JSON_STRING + rb")[ \t\r\n]*:[ \t\r\n]*(" + _JSON_STRING + rb")")

# (b2) shell/env assignment at the start of a line (A1 2.2).
SHELL_ASSIGNMENT = re.compile(
    rb"(?m)^[ \t]*(?:export[ \t]+|declare[ \t]+-[A-Za-z]*x[A-Za-z]*[ \t]+)?(?:"
    + _NAMES
    + rb")=([^\r\n]*)"
)

# (b3) Python mapping repr member (A1 2.3).
PYTHON_MEMBER = re.compile(
    rb"'(?:" + _NAMES + rb")'[ \t]*:[ \t]*(?:'((?:[^'\\\r\n]|\\.)*)'|\"((?:[^\"\\\r\n]|\\.)*)\")"
)

# (c) provider pattern (S-0020 3.5).
PROVIDER_PATTERN = re.compile(rb"(?<![A-Za-z0-9_-])sk-[A-Za-z0-9_-]{20,}(?![A-Za-z0-9_-])")

KIND_MODES = {"d": stat.S_IFDIR, "f": stat.S_IFREG, "l": stat.S_IFLNK}


class ScanError(Exception):
    """A contract failure with a stable failure code (exit 73)."""

    def __init__(self, code: str, root_index: Optional[int] = None, rel: bytes = b"") -> None:
        super().__init__(code)
        self.code = code
        self.root_index = root_index
        self.rel = rel


@dataclass(frozen=True)
class Entry:
    """One Phase 1 inventory record (A1 4.1)."""

    root_index: int
    rel: bytes
    kind: str
    dev: int
    ino: int
    size: int
    mtime_ns: int
    target: bytes = b""


@dataclass
class ScanResult:
    entries: list[Entry]
    hits: list[int]
    paths: list[int]
    hit_entries: list[Entry]


# --------------------------------------------------------------------------
# Runtime envelope and value statuses


def file_sha256(path: str) -> str:
    digest = hashlib.sha256()
    with open(path, "rb") as handle:
        while True:
            block = handle.read(1 << 20)
            if not block:
                break
            digest.update(block)
    return digest.hexdigest()


def verify_runtime(executable: str, version: tuple[int, ...]) -> None:
    """S-0020 3.1.1: exact interpreter version and interpreter file hash."""
    if version != EXPECTED_VERSION or file_sha256(executable) != EXPECTED_PYTHON_SHA256:
        raise ScanError("runtime-mismatch")


def value_channel(environ: Mapping[bytes, bytes]) -> tuple[list[str], list[bytes]]:
    """A1 6.1: read the four closed names as raw bytes.

    A set, non-blank value is ``ran``; a blank or absent one is ``not-run``
    and is never counted as a clean result.
    """
    statuses: list[str] = []
    values: list[bytes] = []
    for name in CLOSED_NAMES:
        current = environ.get(name)
        if current:
            statuses.append("ran")
            values.append(current)
        else:
            statuses.append("not-run")
    return statuses, values


# --------------------------------------------------------------------------
# Channels


def count_values(data: bytes, values: Sequence[bytes]) -> int:
    """(a) current-value: exact, non-overlapping occurrences of each value."""
    return sum(data.count(value) for value in values)


def count_pattern(data: bytes) -> int:
    """(c) provider pattern; only the exact permitted token is excluded."""
    return sum(1 for token in PROVIDER_PATTERN.findall(data) if token != PERMITTED_TOKEN)


def json_member_hit(found: re.Match[bytes]) -> bool:
    """(b1) both tokens are decoded; a decode failure is no match."""
    try:
        key = json.loads(found.group(1).decode("utf-8"))
        if key not in CLOSED_TEXT:
            return False
        value = json.loads(found.group(2).decode("utf-8"))
    except ValueError:
        return False
    return value != "" and value != PERMITTED_TEXT


def count_json_members(data: bytes) -> int:
    """(b1) the member is tried anchored at every double-quote offset."""
    hits = 0
    start = data.find(b'"')
    while start >= 0:
        found = JSON_MEMBER.match(data, start)
        if found is not None and json_member_hit(found):
            hits += 1
        start = data.find(b'"', start + 1)
    return hits


def shell_value_hit(raw: bytes) -> bool:
    """(b2) trailing blanks are trimmed and one matching quote pair is removed."""
    value = raw.rstrip(b" \t")
    if len(value) >= 2 and value[:1] == value[-1:] and value[:1] in (b'"', b"'"):
        value = value[1:-1]
    return value != b"" and value != PERMITTED_VALUE


def count_shell(data: bytes) -> int:
    return sum(1 for found in SHELL_ASSIGNMENT.finditer(data) if shell_value_hit(found.group(1)))


def count_python(data: bytes) -> int:
    """(b3) the member is tried anchored at every single-quote offset."""
    hits = 0
    start = data.find(b"'")
    while start >= 0:
        found = PYTHON_MEMBER.match(data, start)
        if found is not None:
            raw = found.group(1) if found.group(1) is not None else found.group(2)
            if raw != b"" and raw != PERMITTED_VALUE:
                hits += 1
        start = data.find(b"'", start + 1)
    return hits


def count_assignments(data: bytes) -> int:
    """(b) assignment channel over regular file content: b1 + b2 + b3."""
    return count_json_members(data) + count_shell(data) + count_python(data)


def self_hits(data: bytes, values: Sequence[bytes]) -> int:
    """S-0020 3.7.3: output bytes are scanned with (a), (b) and (c)."""
    return count_values(data, values) + count_assignments(data) + count_pattern(data)


def path_carries_hit(rel: bytes, values: Sequence[bytes]) -> bool:
    return count_values(rel, values) + count_pattern(rel) > 0


def check_roots(roots: Sequence[bytes], values: Sequence[bytes]) -> None:
    """S-0020-A2 1: every raw absolute root is scanned with (a) and (c)
    before serialization.  JSON escaping (ensure_ascii, surrogate escapes)
    would otherwise hide a non-ASCII value from the byte self-scan.  A root
    is either emitted exactly or not at all; it is never redacted."""
    for root in roots:
        if path_carries_hit(root, values):
            raise ScanError("output-self-hit")


# --------------------------------------------------------------------------
# Roots and traversal


def validate_roots(argv: Sequence[str]) -> list[bytes]:
    """S-0020 3.2, check by check in the frozen order."""
    if len(argv) < 2 or argv[0] != "scan":
        raise ScanError("usage")
    roots = [os.fsencode(argument) for argument in argv[1:]]
    for root in roots:
        try:
            info = os.lstat(root)
        except OSError:
            raise ScanError("root-not-directory") from None
        if stat.S_ISLNK(info.st_mode):
            raise ScanError("root-symlink")
        if not stat.S_ISDIR(info.st_mode):
            raise ScanError("root-not-directory")
    for root in roots:
        canonical = (
            os.path.isabs(root)
            and root == os.path.normpath(root)
            and root == os.path.realpath(root)
            and not root.endswith(b"/")
        )
        if not canonical:
            raise ScanError("root-not-canonical")
    for position, root in enumerate(roots):
        if root in roots[position + 1 :]:
            raise ScanError("root-duplicate")
    for root in roots:
        for other in roots:
            if other.startswith(root + b"/"):
                raise ScanError("root-overlap")
    return roots


def identity(info: os.stat_result) -> tuple[int, int, int, int, int]:
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, stat.S_IFMT(info.st_mode))


def entry_identity(entry: Entry) -> tuple[int, int, int, int, int]:
    return (entry.dev, entry.ino, entry.size, entry.mtime_ns, KIND_MODES[entry.kind])


def make_entry(index: int, rel: bytes, kind: str, info: os.stat_result, target: bytes = b"") -> Entry:
    return Entry(index, rel, kind, info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, target)


def symlink_entry(
    index: int, full: bytes, rel: bytes, hook: Optional[Callable[[], None]] = None
) -> Entry:
    """A1 4.1: lstat, readlink, lstat; the link is never followed."""
    first = os.lstat(full)
    if hook is not None:
        hook()
    try:
        target = os.readlink(full)
    except OSError:
        raise ScanError("symlink-changed-during-scan", index, rel) from None
    second = os.lstat(full)
    if identity(first) != identity(second):
        raise ScanError("symlink-changed-during-scan", index, rel)
    return make_entry(index, rel, "l", first, target)


def list_directory(index: int, full: bytes, rel: bytes) -> list[bytes]:
    try:
        names = os.listdir(full)
    except OSError:
        raise ScanError("unreadable-directory", index, rel) from None
    # Reverse byte order so that pop() yields ascending os.fsencode order.
    return sorted(names, reverse=True)


def inventory(roots: Sequence[bytes]) -> list[Entry]:
    """A1 4.1: depth-first, byte-ordered inventory; each root is a d record."""
    entries: list[Entry] = []
    for index, root in enumerate(roots):
        entries.append(make_entry(index, b"", "d", os.lstat(root)))
        pending = [(b"", list_directory(index, root, b""))]
        while pending:
            rel, names = pending[-1]
            if not names:
                pending.pop()
                continue
            name = names.pop()
            child_rel = rel + b"/" + name if rel else name
            full = os.path.join(root, child_rel)
            info = os.lstat(full)
            if stat.S_ISDIR(info.st_mode):
                entries.append(make_entry(index, child_rel, "d", info))
                pending.append((child_rel, list_directory(index, full, child_rel)))
            elif stat.S_ISREG(info.st_mode):
                entries.append(make_entry(index, child_rel, "f", info))
            elif stat.S_ISLNK(info.st_mode):
                entries.append(symlink_entry(index, full, child_rel))
            else:
                raise ScanError("special-file", index, child_rel)
    return entries


def read_changed(
    expected: tuple[int, ...],
    first: os.stat_result,
    opened: os.stat_result,
    after: os.stat_result,
    length: int,
) -> bool:
    """S-0020 3.4 and A1 4.2: every identity in a stable read must agree."""
    observed = identity(first)
    return observed != expected or identity(opened) != observed or identity(after) != observed or length != opened.st_size


def stable_read(
    full: bytes,
    expected: tuple[int, ...],
    index: int = 0,
    rel: bytes = b"",
    hook: Optional[Callable[[], None]] = None,
) -> bytes:
    """S-0020 3.4 stable read, also bound to the Phase 1 identity."""
    first = os.lstat(full)
    if not stat.S_ISREG(first.st_mode):
        raise ScanError("file-changed-during-scan", index, rel)
    if hook is not None:
        hook()
    try:
        descriptor = os.open(full, os.O_RDONLY | os.O_NOFOLLOW | os.O_CLOEXEC)
    except OSError:
        raise ScanError("unreadable-file", index, rel) from None
    try:
        opened = os.fstat(descriptor)
        chunks = []
        while True:
            chunk = os.read(descriptor, 1 << 20)
            if not chunk:
                break
            chunks.append(chunk)
    finally:
        os.close(descriptor)
    data = b"".join(chunks)
    after = os.lstat(full)
    if read_changed(expected, first, opened, after, len(data)):
        raise ScanError("file-changed-during-scan", index, rel)
    return data


def path_list_sha256(entries: Sequence[Entry]) -> str:
    """A1 5: length-framed, injective serialization of the Phase 1 records."""
    digest = hashlib.sha256()
    for entry in entries:
        digest.update(b"%d:%s:%d:%s" % (entry.root_index, entry.kind.encode("ascii"), len(entry.rel), entry.rel))
    return digest.hexdigest()


def scan_roots(
    roots: Sequence[bytes],
    values: Sequence[bytes],
    after_inventory: Optional[Callable[[], None]] = None,
) -> ScanResult:
    """A1 4: Phase 1 inventory, Phase 2 content and channels, Phase 3 check."""
    records = inventory(roots)
    if after_inventory is not None:
        after_inventory()
    hits = [0, 0, 0]
    paths = [0, 0, 0]
    hit_entries: list[Entry] = []
    for entry in records:
        root = roots[entry.root_index]
        full = os.path.join(root, entry.rel) if entry.rel else root
        counts = [count_values(entry.rel, values), 0, count_pattern(entry.rel)]
        if entry.kind == "f":
            data = stable_read(full, entry_identity(entry), entry.root_index, entry.rel)
            counts[0] += count_values(data, values)
            counts[1] += count_assignments(data)
            counts[2] += count_pattern(data)
        elif entry.kind == "l":
            link_bytes = entry.target
            counts[0] += count_values(link_bytes, values)
            counts[2] += count_pattern(link_bytes)
        for channel in range(3):
            if counts[channel]:
                hits[channel] += counts[channel]
                paths[channel] += 1
        if any(counts):
            hit_entries.append(entry)
    again = inventory(roots)
    if again != records:
        raise ScanError("root-changed-during-scan")
    return ScanResult(records, hits, paths, hit_entries)


# --------------------------------------------------------------------------
# Output


def render(roots: Sequence[bytes], statuses: list[str], values: Sequence[bytes], result: ScanResult) -> bytes:
    """S-0020 3.7.2 receipt; A1 8 encoding details."""
    hit_paths = []
    for entry in sorted(result.hit_entries, key=lambda item: (item.root_index, item.rel)):
        shown = "redacted" if path_carries_hit(entry.rel, values) else os.fsdecode(entry.rel)
        hit_paths.append([entry.root_index, shown])
    kinds = [entry.kind for entry in result.entries]
    document = {
        "schema": SCHEMA,
        "roots": [os.fsdecode(root) for root in roots],
        "inventory": {
            "regular": kinds.count("f"),
            "directories": kinds.count("d"),
            "symlinks": kinds.count("l"),
            "path-list-sha256": path_list_sha256(result.entries),
        },
        "closed-names": [name.decode("ascii") for name in CLOSED_NAMES],
        "value-channel": statuses,
        "not-run-count": statuses.count("not-run"),
        "channels": [
            ["current-value", result.paths[0], result.hits[0]],
            ["assignment", result.paths[1], result.hits[1]],
            ["provider-pattern", result.paths[2], result.hits[2]],
        ],
        "hit-paths": hit_paths,
        "status": "hits" if sum(result.hits) else "no-hits",
    }
    text = json.dumps(document, sort_keys=True, separators=(",", ":"), ensure_ascii=True)
    return text.encode("ascii") + b"\n"


def failure_line(error: ScanError, values: Sequence[bytes]) -> bytes:
    """S-0020 3.7.1 and A1 8.2: one stderr line for exit 73."""
    line = b"failure-code=" + error.code.encode("ascii")
    if error.root_index is not None:
        label = "redacted" if path_carries_hit(error.rel, values) else os.fsdecode(error.rel)
        quoted = json.dumps(label, ensure_ascii=True).encode("ascii")
        line += b" root-index=%d path=%s" % (error.root_index, quoted)
    return line + b"\n"


def emit(out: BinaryIO, err: BinaryIO, out_bytes: bytes, err_bytes: bytes, values: Sequence[bytes]) -> None:
    """S-0020 3.7.3: nothing is written unless both streams scan clean."""
    if self_hits(out_bytes, values) or self_hits(err_bytes, values):
        raise ScanError("output-self-hit")
    out.write(out_bytes)
    out.flush()
    err.write(err_bytes)
    err.flush()


def run(argv: Sequence[str], environ: Mapping[bytes, bytes], out: BinaryIO, err: BinaryIO) -> int:
    statuses, values = value_channel(environ)
    try:
        verify_runtime(sys.executable, tuple(sys.version_info[:3]))
        roots = validate_roots(argv)
        result = scan_roots(roots, values)
        check_roots(roots, values)
        emit(out, err, render(roots, statuses, values, result), b"", values)
        return 1 if sum(result.hits) else 0
    except ScanError as error:
        line = failure_line(error, values)
        if self_hits(line, values):
            line = b"failure-code=output-self-hit\n"
        err.write(line)
        err.flush()
        return 73


def main(
    argv: Sequence[str],
    environ: Optional[Mapping[bytes, bytes]] = None,
    out: Optional[BinaryIO] = None,
    err: Optional[BinaryIO] = None,
    fault: Optional[Callable[[], None]] = None,
) -> int:
    """Outermost layer (A1 6.2): any non-contract exception becomes exit 73
    with exactly ``failure-code=internal-error``; no traceback, no message."""
    if out is None:
        out = sys.stdout.buffer
    if err is None:
        err = sys.stderr.buffer
    try:
        if fault is not None:
            fault()
        if environ is None:
            environ = os.environb
        return run(argv, environ, out, err)
    except BaseException:
        try:
            err.write(b"failure-code=internal-error\n")
            err.flush()
        except OSError:
            pass
        return 73


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
