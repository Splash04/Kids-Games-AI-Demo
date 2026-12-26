#!/usr/bin/env bash
# DEMO: simplified. The production version also pairs a built-in shape engine with betterleaks 2.x JSONL parsing and per-line diff filtering.
# secret_scan.sh — scan staged changes for secrets using gitleaks (when installed).
# Exit: 0 clean · 1 findings · 2 setup error
set -uo pipefail

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  echo "Usage: secret_scan.sh"
  exit 0
fi

git rev-parse --show-toplevel >/dev/null 2>&1 || { echo "SECRETS: SETUP ERROR — not a git repository"; exit 2; }

if command -v gitleaks >/dev/null 2>&1; then
  if gitleaks protect --staged --redact --no-banner >/dev/null 2>&1; then
    echo "SECRETS: CLEAN (gitleaks)"
    exit 0
  else
    rc=$?
    [ "$rc" -eq 1 ] && { echo "SECRETS: FINDINGS (gitleaks)"; exit 1; }
    echo "SECRETS: SETUP ERROR — gitleaks exited $rc"
    exit 2
  fi
fi

echo "SECRETS: SETUP ERROR — gitleaks not installed (brew install gitleaks)"
exit 2
