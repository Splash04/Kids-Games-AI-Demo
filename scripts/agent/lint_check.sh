#!/usr/bin/env bash
# DEMO: simplified. The production version also supports staged-only linting and custom rule packs.
# lint_check.sh — run SwiftLint when installed.
# Exit: 0 ok · 1 findings · 2 setup error
set -uo pipefail

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR — not a git repository"; exit 2; }
cd "$root" || exit 2

if ! command -v swiftlint >/dev/null 2>&1; then
  echo "VERDICT: SETUP ERROR — swiftlint not installed (brew install swiftlint)"
  exit 2
fi

if swiftlint lint --quiet "03 iOS/KidsGamesApp"; then
  echo "VERDICT: LINT OK"
  exit 0
fi
echo "VERDICT: LINT FAILED"
exit 1
