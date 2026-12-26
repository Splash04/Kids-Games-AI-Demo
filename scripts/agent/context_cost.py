#!/usr/bin/env python3
# DEMO: simplified. The production version also reports per-skill breakdowns, markdown tables, and historical floor comparisons.
"""context_cost.py — estimate always-on context token cost (4 bytes per token).

Exit: 0 always · 2 setup error
"""
import sys
from pathlib import Path

ALWAYS_ON = ["AGENTS.md", "CLAUDE.md"]
SKILL_DIRS = [".claude/skills"]


def tokens(n: int) -> int:
    return round(n / 4)


def main() -> int:
    if "-h" in sys.argv or "--help" in sys.argv:
        print(__doc__)
        return 0
    root = Path.cwd()
    floor = 0
    for rel in ALWAYS_ON:
        p = root / rel
        if p.is_file():
            b = p.stat().st_size
            floor += b
            print(f"always-on  {rel:<30} ~{tokens(b):>5} tok")
    skill_desc = 0
    for sdir in SKILL_DIRS:
        base = root / sdir
        if not base.is_dir():
            continue
        for skill_md in sorted(base.glob("*/SKILL.md")):
            text = skill_md.read_text(encoding="utf-8", errors="ignore")
            if text.startswith("---"):
                end = text.find("\n---", 3)
                if end > 0:
                    skill_desc += end
    print(f"skills     descriptions total          ~{tokens(skill_desc):>5} tok")
    print(f"TOTAL      estimated always-on floor   ~{tokens(floor + skill_desc):>5} tok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
