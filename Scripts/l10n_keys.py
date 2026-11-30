#!/usr/bin/env python3
"""Liste les clés de traduction utilisées dans le code (L10n.t / L10n.f, et les
LocalizedStringResource("…") des actions Raccourcis)."""
import re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
PATTERN = re.compile(r'(?:L10n\.(?:t|f)|LocalizedStringResource)\(\s*"((?:[^"\\]|\\.)*)"')

def unescape(swift_literal: str) -> str:
    out, i = [], 0
    s = swift_literal
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            if n == "u" and s[i + 2:i + 3] == "{":
                end = s.index("}", i)
                out.append(chr(int(s[i + 3:end], 16)))
                i = end + 1
                continue
            out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\", "'": "'", "0": "\0"}.get(n, n))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)

def keys():
    found = {}
    for path in sorted((ROOT / "Sources").rglob("*.swift")):
        for match in PATTERN.finditer(path.read_text(encoding="utf-8")):
            found.setdefault(unescape(match.group(1)), str(path.relative_to(ROOT)))
    return found

if __name__ == "__main__":
    for k, where in keys().items():
        print(f"{where}\t{k!r}")
    print(len(keys()), "keys", file=sys.stderr)
