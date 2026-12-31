#!/usr/bin/env python3
"""Check packaging/app-store/locales/<asc-locale>.json against App Store limits.

Each file: {"locale", "name", "subtitle", "keywords", "promotionalText", "description"}.
Limits: name and subtitle <= 30 characters, keywords <= 100 bytes (UTF-8),
comma-separated without spaces around commas and without words already in the
name, promotional text <= 170 characters, description <= 4000 characters.
"""
import glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIELDS = ["locale", "name", "subtitle", "keywords", "promotionalText", "description"]
errors = []
files = sorted(glob.glob(os.path.join(ROOT, "packaging/app-store/locales/*.json")))
for path in files:
    code = os.path.basename(path)[:-5]
    try:
        d = json.load(open(path, encoding="utf-8"))
    except Exception as e:
        errors.append(f"{code}: bad JSON: {e}"); continue
    for f in FIELDS:
        if not isinstance(d.get(f), str) or not d[f].strip():
            errors.append(f"{code}: missing {f}")
    if errors and errors[-1].startswith(code): continue
    if d["locale"] != code: errors.append(f"{code}: locale field is {d['locale']!r}")
    if d["name"] != "HoldWindow": errors.append(f"{code}: name must be HoldWindow")
    if len(d["subtitle"]) > 30: errors.append(f"{code}: subtitle {len(d['subtitle'])} > 30")
    kw = d["keywords"]
    if len(kw.encode()) > 100: errors.append(f"{code}: keywords {len(kw.encode())} bytes > 100")
    if ", " in kw or " ," in kw: errors.append(f"{code}: keywords have spaces around commas")
    if any(not k.strip() for k in kw.split(",")): errors.append(f"{code}: empty keyword")
    if "holdwindow" in kw.lower(): errors.append(f"{code}: keywords repeat the name")
    if len(d["promotionalText"]) > 170: errors.append(f"{code}: promotionalText {len(d['promotionalText'])} > 170")
    if len(d["description"]) > 4000: errors.append(f"{code}: description {len(d['description'])} > 4000")
    if "<" in d["description"]: errors.append(f"{code}: description contains '<'")
for e in errors: print("FAIL", e)
if errors: sys.exit(1)
print(f"store locales OK: {len(files)} files")
