#!/usr/bin/env bash
# DEMO: simplified. The production version also supports staged-only mode, inline allowance reasons, and extended rule formatting.
# convention_check.sh — evaluate rules in scripts/agent/conventions.rules against project files.
# Exit: 0 ok · 1 findings · 2 setup error
set -uo pipefail

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR — not a git repository"; exit 2; }
cd "$root" || exit 2
rules="$root/scripts/agent/conventions.rules"
[ -f "$rules" ] || { echo "VERDICT: SETUP ERROR — missing $rules"; exit 2; }

python3 - "$root" "$rules" <<'PY'
import fnmatch
import os
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
rules_path = Path(sys.argv[2])

rules = []
for raw in rules_path.read_text(encoding="utf-8").splitlines():
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    rule_id, level, glob, rest = line.split("|", 3)
    pattern, msg = rest.rsplit("|", 1)
    # Translate POSIX character class used in grep -E rules to Python regex.
    py_pattern = pattern.replace("[[:space:]]", r"\s")
    rules.append((rule_id, level, glob, re.compile(py_pattern), msg))

skip_dirs = {".git", ".tmp", "node_modules", ".build", "DerivedData", "__pycache__"}
findings = []
checked = 0

for dirpath, dirs, files in os.walk(root):
    dirs[:] = [d for d in sorted(dirs) if d not in skip_dirs]
    for fname in sorted(files):
        fpath = Path(dirpath) / fname
        rel = fpath.relative_to(root).as_posix()
        matched_rules = [r for r in rules if fnmatch.fnmatchcase(rel, r[2]) or fnmatch.fnmatchcase(fname, r[2])]
        if not matched_rules:
            continue
        checked += 1
        try:
            lines = fpath.read_text(encoding="utf-8", errors="ignore").splitlines()
        except OSError as exc:
            findings.append(f"  ERROR  {rel}:1  [unreadable] could not read file ({exc})")
            continue
        for lineno, line in enumerate(lines, start=1):
            stripped = line.strip()
            if stripped.startswith("//"):
                continue
            for rule_id, level, _glob, cre, msg in matched_rules:
                if f"conv:allow {rule_id}" in line:
                    continue
                if cre.search(line):
                    findings.append(f"  {level.upper()}  {rel}:{lineno}  [{rule_id}] {msg}")

if findings:
    print("\n".join(findings[:50]))
    print(f"VERDICT: CONVENTIONS FAILED ({len(findings)} finding(s) across {checked} file(s))")
    sys.exit(1)

print(f"VERDICT: CONVENTIONS OK ({checked} file(s))")
sys.exit(0)
PY
