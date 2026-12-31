#!/usr/bin/env python3
"""Check the app's translations.

Resources/en.lproj/Localizable.strings is the source of truth. The check fails when:
- a literal key passed to L("...") in Sources/HoldWindow, or a Core title
  (SnapLayout / ArrangeShape `case .x: "..."`), is missing from en;
- en has a key that no code uses;
- another .lproj is missing a key, has an extra key, or changes the format
  specifiers (%@, %lld, %1$@ ...) of a key;
- a file doesn't parse (plutil).
"""
import glob, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "Resources")
SPEC = re.compile(r"%(?:\d+\$)?(?:ll|l)?[@dfsu]")


def load(path):
    out = subprocess.run(["plutil", "-convert", "json", "-o", "-", path],
                         capture_output=True, text=True)
    if out.returncode != 0:
        raise SystemExit(f"FAIL {path}: does not parse: {out.stderr.strip()}")
    return json.loads(out.stdout)


def code_keys():
    keys = set()
    lit = re.compile(r'\bL\(\s*"((?:[^"\\]|\\.)*)"')
    for f in glob.glob(os.path.join(ROOT, "Sources/HoldWindow/**/*.swift"), recursive=True):
        for m in lit.finditer(open(f, encoding="utf-8").read()):
            keys.add(m.group(1).encode().decode("unicode_escape").encode("latin-1").decode("utf-8"))
    title = re.compile(r'case \.\w+: "([^"]+)"')
    for name in ("SnapLayout.swift", "Arrangement.swift"):
        src = open(os.path.join(ROOT, "Sources/HoldWindowCore", name), encoding="utf-8").read()
        keys.update(title.findall(src))
    return keys


def specs(s):
    return sorted(SPEC.findall(s))


def main():
    errors = []
    en_path = os.path.join(RES, "en.lproj/Localizable.strings")
    if not os.path.exists(en_path):
        raise SystemExit(f"FAIL missing {en_path}")
    en = load(en_path)
    used = code_keys()
    for k in sorted(used - en.keys()):
        errors.append(f"en: missing key used in code: {k!r}")
    for k in sorted(en.keys() - used):
        errors.append(f"en: key not used in code: {k!r}")
    langs = sorted(p for p in glob.glob(os.path.join(RES, "*.lproj")) if not p.endswith("/en.lproj"))
    for d in langs:
        lang = os.path.basename(d)[:-6]
        path = os.path.join(d, "Localizable.strings")
        if not os.path.exists(path):
            errors.append(f"{lang}: no Localizable.strings")
            continue
        tr = load(path)
        for k in sorted(en.keys() - tr.keys()):
            errors.append(f"{lang}: missing {k!r}")
        for k in sorted(tr.keys() - en.keys()):
            errors.append(f"{lang}: extra {k!r}")
        for k in en.keys() & tr.keys():
            if specs(en[k]) != specs(tr[k]):
                errors.append(f"{lang}: format specifiers differ for {k!r}: {tr[k]!r}")
            if not tr[k].strip():
                errors.append(f"{lang}: empty value for {k!r}")
    for e in errors:
        print("FAIL", e)
    if errors:
        sys.exit(1)
    print(f"strings OK: {len(en)} keys, {len(langs)} languages")


main()
