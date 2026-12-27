#!/usr/bin/env python3
"""DEMO: simplified. Zero-cost local validator and JSONL result writer for conceptual eval stubs.

Validates every `.claude/evals/cases/demo-*.yaml` stub (required keys, existing `version_inputs`,
assertion shapes), hashes its real input files, prints a compact verdict, and appends one JSONL
trial line per case to `.claude/evals/results/demo-results.jsonl` using the same schema shape as
production eval results. Uses only the Python standard library — no API keys or network required.

Usage:
    python3 scripts/agent/demo_eval.py [--no-write] [--out PATH]
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import time
from pathlib import Path

REQUIRED_KEYS = ("id", "skill", "version_inputs", "prompt", "assertions")
DEFAULT_CASES_DIR = Path(".claude/evals/cases")
DEFAULT_OUT = Path(".claude/evals/results/demo-results.jsonl")


def sha12(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()[:12]


def parse_stub_yaml(text: str) -> dict:
    """Minimal parser for the flat demo eval stub YAML format (stdlib only)."""
    doc: dict = {}
    current_key: str | None = None
    current_assertion: dict | None = None

    for raw in text.splitlines():
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue

        indent = len(raw) - len(raw.lstrip(" "))
        if indent == 0 and ":" in stripped:
            key, val = stripped.split(":", 1)
            key = key.strip()
            val = val.strip()
            current_key = key
            current_assertion = None
            if val in (">", "|", ""):
                doc[key] = [] if key in ("version_inputs", "assertions") else ""
            else:
                doc[key] = val
            continue

        if current_key == "version_inputs" and stripped.startswith("- "):
            doc.setdefault("version_inputs", []).append(stripped[2:].strip())
        elif current_key == "assertions":
            if stripped.startswith("- ") and ":" in stripped[2:]:
                k, v = stripped[2:].split(":", 1)
                current_assertion = {k.strip(): v.strip()}
                doc.setdefault("assertions", []).append(current_assertion)
            elif current_assertion is not None and ":" in stripped:
                k, v = stripped.split(":", 1)
                current_assertion[k.strip()] = v.strip()
        elif current_key in ("prompt", "notes") and isinstance(doc.get(current_key), str):
            doc[current_key] = (doc[current_key] + " " + stripped).strip()

    return doc


def evaluate_case(path: Path, root: Path, attempt: int) -> dict:
    doc = parse_stub_yaml(path.read_text(encoding="utf-8"))
    failures: list[str] = []

    for key in REQUIRED_KEYS:
        if not doc.get(key):
            failures.append(f"missing required key: {key}")

    version_inputs = doc.get("version_inputs") or []
    hash_acc = hashlib.sha256()
    skill_md = root / ".claude" / "skills" / str(doc.get("skill", "")) / "SKILL.md"
    skill_md_sha = sha12(skill_md.read_bytes()) if skill_md.is_file() else "missing"

    for rel in version_inputs:
        target = root / rel
        if not target.is_file():
            failures.append(f"version_input missing: {rel}")
        else:
            hash_acc.update(rel.encode("utf-8"))
            hash_acc.update(target.read_bytes())

    assertions = doc.get("assertions") or []
    if not isinstance(assertions, list) or not all(
        isinstance(a, dict) and a.get("type") and a.get("check") for a in assertions
    ):
        failures.append("assertions must each have non-empty type and check")

    tags = sorted({str(a.get("type")) for a in assertions if isinstance(a, dict) and a.get("type")})
    deps_sha = hash_acc.hexdigest()[:12]
    skill_sha = sha12(f"{skill_md_sha}:{deps_sha}".encode("utf-8"))

    return {
        "ts": int(time.time()),
        "skill": str(doc.get("skill", "unknown")),
        "case": str(doc.get("id", path.stem)),
        "attempt": attempt,
        "engine": "local-schema-check",
        "model": "deterministic",
        "lane": None,
        "pass": len(failures) == 0,
        "failures": failures,
        "tags": tags,
        "skill_sha": skill_sha,
        "skill_md_sha": skill_md_sha,
        "deps_sha": deps_sha,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate demo eval stubs and append JSONL results.")
    parser.add_argument("--cases-dir", type=Path, default=DEFAULT_CASES_DIR)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--no-write", action="store_true", help="Print verdict without appending JSONL.")
    args = parser.parse_args()

    root = Path.cwd()
    cases_dir = root / args.cases_dir
    files = sorted(cases_dir.glob("demo-*.yaml"))
    if not files:
        print(f"VERDICT: SETUP ERROR (no demo-*.yaml files under {args.cases_dir})")
        return 2

    out_path = root / args.out
    existing_attempts: dict[str, int] = {}
    if out_path.is_file():
        for line in out_path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            try:
                row = json.loads(line)
                cid = row.get("case")
                if cid:
                    existing_attempts[cid] = max(existing_attempts.get(cid, 0), int(row.get("attempt", 0)))
            except json.JSONDecodeError:
                continue

    results: list[dict] = []
    passed = 0
    for path in files:
        attempt = existing_attempts.get(parse_stub_yaml(path.read_text(encoding="utf-8")).get("id", path.stem), 0) + 1
        row = evaluate_case(path, root, attempt)
        results.append(row)
        status = "ok  " if row["pass"] else "FAIL"
        detail = "" if row["pass"] else " — " + "; ".join(row["failures"])
        print(f"{status}  {row['case']} ({row['skill']}, skill_sha={row['skill_sha']}){detail}")
        if row["pass"]:
            passed += 1

    if not args.no_write:
        out_path.parent.mkdir(parents=True, exist_ok=True)
        with out_path.open("a", encoding="utf-8") as handle:
            for row in results:
                handle.write(json.dumps(row, ensure_ascii=False) + "\n")
        print(f"WROTE: {len(results)} line(s) → {args.out}")

    failed = len(results) - passed
    if failed:
        print(f"VERDICT: DEMO EVALS FAILED ({passed}/{len(results)} passed, {failed} failed)")
        return 1
    print(f"VERDICT: DEMO EVALS OK ({passed}/{len(results)} passed)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
