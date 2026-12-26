#!/usr/bin/env python3
"""plan_check.py — validate a plan's machine-readable handoff block.

  plan_check.py <plan.md>
  plan_check.py --where KG-NNN     print the default plan path — $HARNESS_WORK (else .tmp/harness)/KG-NNN/plan.md

The plan ENDS with this block, which the parent reads instead of re-deriving it from the prose:

  PLAN: KG-NNN
  TYPE: bug|feature|enh|service|docs
  FILES: <repo path>[, <repo path> (new)]…
  VERIFY: <commands from AGENTS.md's table that apply>
  LESSONS: <fingerprint — how the plan accounts for it>[; …] | none

FILES names what would change, not what was read. An existing path must exist; a new one is marked
`(new)` and must not exist yet. `unknown` is legal only when the plan stopped at its confidence gate
— and then the plan is not implementable, which this reports. LESSONS must be present (the ledger
step, 4b); `none` is the honest value when the ledger had nothing for these files.

Output: one line per problem, then VERDICT: PLAN VALID | PLAN NOT READY (<why>) | SETUP ERROR
Exit: 0 valid · 1 not ready · 2 setup error
"""
import os
import re
import sys
from pathlib import Path

TYPES = {"bug", "feature", "enh", "service", "docs"}


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    if argv[0] == "--where":
        # A path is a rule, not prose: models wrote the literal default and missed HARNESS_WORK.
        key = argv[1] if len(argv) > 1 else ""
        if not re.fullmatch(r"KG-\d{3,}", key):
            print("VERDICT: SETUP ERROR (--where needs a KG-NNN key)")
            return 2
        print(Path(os.environ.get("HARNESS_WORK") or ".tmp/harness") / key / "plan.md")
        return 0
    p = Path(argv[0])
    if not p.is_file():
        print(f"VERDICT: SETUP ERROR (no plan at {p})")
        return 2
    lines = [l.strip() for l in p.read_text().splitlines() if l.strip() and not l.strip().startswith("```")]
    block = {}
    for l in lines[-10:]:
        m = re.match(r"^(PLAN|TYPE|FILES|VERIFY|LESSONS):\s*(.*)$", l)
        if m:
            block[m.group(1)] = m.group(2).strip()
    problems = []
    for k in ("PLAN", "TYPE", "FILES", "VERIFY", "LESSONS"):
        if not block.get(k):
            problems.append(f"missing {k}: line in the closing block"
                            + (" (the ledger lessons step, 4b)" if k == "LESSONS" else ""))
    if block.get("PLAN") and not re.fullmatch(r"KG-\d{3,}", block["PLAN"]):
        problems.append(f"PLAN must be the ticket key, got {block['PLAN']!r}")
    if block.get("TYPE") and block["TYPE"] not in TYPES:
        problems.append(f"TYPE must be one of {', '.join(sorted(TYPES))}")
    files = [f.strip() for f in block.get("FILES", "").split(",") if f.strip()]
    if files == ["unknown"]:
        print("VERDICT: PLAN NOT READY (FILES: unknown — the confidence gate did not pass)")
        return 1
    for f in files:
        new = f.endswith("(new)")
        path = Path(f.replace("(new)", "").strip().strip("`"))
        if new and path.exists():
            problems.append(f"{path} is marked (new) but exists")
        if not new and not path.exists():
            problems.append(f"{path} does not exist — mark it (new) or fix the path")
    if problems:
        for pr in problems:
            print(f"{p}:1: error: {pr}")
        print(f"\nVERDICT: PLAN NOT READY ({len(problems)} problem(s))")
        return 1
    print(f"VERDICT: PLAN VALID ({block['PLAN']}, {block['TYPE']}, {len(files)} file(s))")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
