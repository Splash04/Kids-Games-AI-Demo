#!/usr/bin/env bash
# DEMO: simplified. The production version also computes transitive impact buckets, harness-lint, and evals-owed checks.
# change_scope.sh — classify changed files and list the checks owed.
# Usage: change_scope.sh [--mode branch|worktree|staged] [--base <ref>] [--json]
set -uo pipefail

mode="branch"; base="main"; as_json=false
while [ $# -gt 0 ]; do
  case "$1" in
    --mode) mode="${2:-}"; shift 2 ;;
    --base) base="${2:-}"; shift 2 ;;
    --json) as_json=true; shift ;;
    -h|--help) echo "Usage: change_scope.sh [--mode branch|worktree|staged] [--base <ref>] [--json]"; exit 0 ;;
    *) echo "SETUP ERROR: unknown flag $1" >&2; exit 2 ;;
  esac
done

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "SETUP ERROR: not a git repo" >&2; exit 2; }
cd "$root" || exit 2

case "$mode" in
  staged)   files=$(git diff --cached --name-only 2>/dev/null) ;;
  worktree) files=$(git status --porcelain --untracked-files=all 2>/dev/null | sed 's/^...//') ;;
  branch)
    ref="$base"
    git rev-parse --verify -q "origin/$base" >/dev/null 2>&1 && ref="origin/$base"
    files=$( { git diff --name-only "$ref"...HEAD 2>/dev/null; git status --porcelain --untracked-files=all 2>/dev/null | sed 's/^...//'; } | sort -u )
    ;;
  *) echo "SETUP ERROR: unknown mode $mode" >&2; exit 2 ;;
esac

has_ios=false; has_api=false; has_docs=false
while IFS= read -r f; do
  [ -z "$f" ] && continue
  case "$f" in
    03\ iOS/*|*.swift) has_ios=true ;;
    04\ API/*|scripts/api/*) has_api=true ;;
    *.md|.okf/*) has_docs=true ;;
  esac
done <<< "$files"

checks=""
if $has_ios; then checks="build test conventions lint"; fi
if $has_api; then checks="${checks:+$checks }api conventions"; fi
if [ -z "$checks" ] && $has_docs; then checks="docs"; fi
[ -z "$checks" ] && checks="none"

if $as_json; then
  printf '{"mode":"%s","checks":"%s"}\n' "$mode" "$checks"
else
  echo "MODE: $mode"
  echo "CHECKS: $checks"
  echo "VERDICT: SCOPE OK ($checks)"
fi
exit 0
