#!/usr/bin/env bash
# DEMO: simplified. The production version also allocates per-checkout simulators, writes content-hashed receipts, and supports coverage, quality, and smoke matrix runs.
# run_check.sh — run one verification check (build|test|lint|api|conventions) and record .tmp/verify.receipt.
# Exit: 0 ok · 1 findings · 2 setup error
set -uo pipefail

kind="${1:-}"
[ -n "$kind" ] || { echo "VERDICT: SETUP ERROR — usage: run_check.sh <build|test|lint|api|conventions>"; exit 2; }
case "$kind" in -h|--help) echo "Usage: run_check.sh <build|test|lint|api|conventions>"; exit 0 ;; esac

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR — not a git repository"; exit 2; }
cd "$root" || exit 2
[ -f "$root/scripts/agent/project.conf" ] && . "$root/scripts/agent/project.conf"

cmd=""
case "$kind" in
  build)       cmd="${BUILD_CMD:-}" ;;
  test)        cmd="${TEST_CMD:-}" ;;
  lint)        cmd="${LINT_CMD:-}" ;;
  api)         cmd="${API_CMD:-}" ;;
  conventions) cmd="./scripts/agent/convention_check.sh" ;;
  concurrency) cmd="./scripts/agent/concurrency_check.sh" ;;
  *)           echo "VERDICT: SETUP ERROR — unknown check '$kind'"; exit 2 ;;
esac

[ -n "$cmd" ] || { echo "VERDICT: NOT CONFIGURED ($kind)"; exit 2; }

mkdir -p "$root/.tmp"
receipt="$root/.tmp/verify.receipt"
head_sha=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")

if bash -c "$cmd"; then
  tmp_r="$receipt.tmp"
  if [ -f "$receipt" ] && grep -qxF "HEAD: $head_sha" "$receipt"; then
    grep -v "^${kind}: " "$receipt" > "$tmp_r" || true
  else
    printf 'HEAD: %s\n' "$head_sha" > "$tmp_r"
  fi
  printf '%s: OK\n' "$kind" >> "$tmp_r"
  mv "$tmp_r" "$receipt"
  echo "VERDICT: $(tr '[:lower:]' '[:upper:]' <<< "$kind") OK"
  exit 0
else
  rc=$?
  if [ -f "$receipt" ]; then
    grep -v "^${kind}: " "$receipt" > "$receipt.tmp" && mv "$receipt.tmp" "$receipt" || rm -f "$receipt.tmp"
  fi
  echo "VERDICT: $(tr '[:lower:]' '[:upper:]' <<< "$kind") FAILED"
  exit "$rc"
fi
