#!/usr/bin/env bash
# DEMO: simplified. The production version also validates content-hashed per-check receipts, live push checks, and evals-owed status.
# pr_gate.sh — decide whether the current branch is ready to open a PR.
# Usage: pr_gate.sh [--print-summary] [--full]
set -uo pipefail

summary=false
while [ $# -gt 0 ]; do
  case "$1" in
    --print-summary) summary=true; shift ;;
    --full) shift ;;
    -h|--help) echo "Usage: pr_gate.sh [--print-summary] [--full]"; exit 0 ;;
    *) echo "VERDICT: SETUP ERROR (unknown argument $1)"; exit 2 ;;
  esac
done

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR (not a git repository)"; exit 2; }
cd "$root" || exit 2

branch=$(git symbolic-ref --short HEAD 2>/dev/null || echo "")
blocked=""
if [ -z "$branch" ] || [ "$branch" = "main" ] || [ "$branch" = "master" ]; then
  echo "BLOCK 1: on protected branch '$branch' — create a task branch first"
  blocked="protected branch"
fi
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  echo "BLOCK: dirty working tree — commit or discard changes first"
  blocked="${blocked:+$blocked; }dirty tree"
fi

# Receipt freshness check (simplified: verifies .tmp/verify.receipt matches current HEAD and contains an OK verdict)
receipt="$root/.tmp/verify.receipt"
head_sha=$(git rev-parse --short HEAD 2>/dev/null || echo "")
if [ ! -s "$receipt" ]; then
  echo "BLOCK: missing or empty verify receipt ($receipt)"
  echo "NEXT: ./scripts/agent/run_check.sh build && ./scripts/agent/run_check.sh test"
  blocked="${blocked:+$blocked; }missing verify receipt"
elif [ -n "$head_sha" ] && ! grep -qxF "HEAD: $head_sha" "$receipt"; then
  echo "BLOCK: stale verify receipt (does not match HEAD $head_sha)"
  echo "NEXT: ./scripts/agent/run_check.sh build && ./scripts/agent/run_check.sh test"
  blocked="${blocked:+$blocked; }stale verify receipt"
elif ! grep -qE ': OK$' "$receipt"; then
  echo "BLOCK: verify receipt has no passing verdict line"
  echo "NEXT: ./scripts/agent/run_check.sh build && ./scripts/agent/run_check.sh test"
  blocked="${blocked:+$blocked; }invalid verify receipt"
else
  owed=$(./scripts/agent/change_scope.sh --mode branch 2>/dev/null | sed -n 's/^CHECKS: //p')
  for chk in $owed; do
    case "$chk" in none|docs) continue ;; esac
    if ! grep -qxF "$chk: OK" "$receipt"; then
      echo "BLOCK: missing passing check '$chk' in verify receipt"
      echo "NEXT: ./scripts/agent/run_check.sh $chk"
      blocked="${blocked:+$blocked; }missing $chk"
    fi
  done
fi

if [ -n "$blocked" ]; then
  echo ""
  echo "VERDICT: PR BLOCKED ($blocked)"
  exit 1
fi

echo "VERDICT: PR READY"
if $summary; then
  echo ""
  echo "## Checks run before this PR"
  cat "$receipt"
fi
exit 0
