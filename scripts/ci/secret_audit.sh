#!/usr/bin/env bash
# DEMO: simplified. The production version also runs offline secret-shape parity suites and betterleaks 2.x JSONL ignore matching.
# secret_audit.sh — full-history secret scan using gitleaks (or betterleaks if installed).
# Exit: 0 clean · 1 findings · 2 setup error
set -uo pipefail

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR — not a git repository"; exit 2; }
cd "$root" || exit 2

if command -v gitleaks >/dev/null 2>&1; then
  if gitleaks detect --source . --redact --no-banner; then
    echo "VERDICT: SECRET AUDIT OK (gitleaks)"
    exit 0
  else
    rc=$?
    [ "$rc" -eq 1 ] && { echo "VERDICT: SECRET AUDIT FAILED (gitleaks)"; exit 1; }
    echo "VERDICT: SETUP ERROR — gitleaks exited $rc"
    exit 2
  fi
elif command -v betterleaks >/dev/null 2>&1; then
  if betterleaks git --no-banner --no-color --redact .; then
    echo "VERDICT: SECRET AUDIT OK (betterleaks)"
    exit 0
  else
    rc=$?
    if [ "$rc" -eq 1 ] || [ "$rc" -eq 3 ]; then
      echo "VERDICT: SECRET AUDIT FAILED (betterleaks)"
      exit 1
    fi
    echo "VERDICT: SETUP ERROR — betterleaks exited $rc"
    exit 2
  fi
fi

echo "VERDICT: SETUP ERROR — install gitleaks or betterleaks"
exit 2
