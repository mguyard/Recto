#!/usr/bin/env python3
"""Vérifie les traductions : chaque clé utilisée dans le code doit exister en
anglais et en français, avec les mêmes paramètres (%@, %lld, %.1f…).

    python3 Scripts/check-l10n.py           → rapport
    python3 Scripts/check-l10n.py --fix-en  → régénère en.lproj/Localizable.strings
"""
import re, sys, pathlib
sys.path.insert(0, str(pathlib.Path(__file__).parent))
from l10n_keys import keys  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parent.parent
LOC = ROOT / "Packaging" / "Localization"
ENTRY = re.compile(r'^"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$')
SPEC = re.compile(r"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:ll|l|h)?[@dfsuxXc]")


def unescape(s):
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def escape(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def read(path):
    table = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        m = ENTRY.match(line.strip())
        if m:
            table[unescape(m.group(1))] = unescape(m.group(2))
    return table


def write(path, table, header):
    lines = [f"/* {header} */", ""]
    lines += [f'"{escape(k)}" = "{escape(v)}";' for k, v in table.items()]
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    used = keys()
    if "--fix-en" in sys.argv:
        write(LOC / "en.lproj" / "Localizable.strings", {k: k for k in used},
              "English (source language). Keys are the English texts.")
    problems = 0
    for lang in ("en", "fr"):
        table = read(LOC / f"{lang}.lproj" / "Localizable.strings")
        for key, where in used.items():
            if key not in table:
                print(f"[{lang}] clé manquante ({where}) : {key!r}")
                problems += 1
            elif sorted(SPEC.findall(key)) != sorted(SPEC.findall(table[key])):
                print(f"[{lang}] paramètres différents : {key!r} → {table[key]!r}")
                problems += 1
        for key in table:
            if key not in used:
                print(f"[{lang}] clé inutilisée : {key!r}")
    print(f"{len(used)} clés, {problems} problème(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
