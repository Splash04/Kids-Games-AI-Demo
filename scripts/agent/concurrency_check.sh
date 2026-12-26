#!/usr/bin/env bash
# DEMO: simplified. The production version also runs runtime thread-sanitizer checks and inspects actor-reentrancy boundaries.
# concurrency_check.sh — static Swift 6 concurrency hygiene check (steps 1-2).
# Exit: 0 ok · 1 findings · 2 setup error
set -uo pipefail

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR — not a git repository"; exit 2; }
cd "$root" || exit 2

[ -d "03 iOS/KidsGamesApp" ] || { echo "VERDICT: SETUP ERROR — missing 03 iOS/KidsGamesApp"; exit 2; }
hits=$(grep -rnE "(@unchecked[[:space:]]+Sendable|nonisolated\(unsafe\))" "03 iOS/KidsGamesApp" 2>/dev/null | grep -v "conv:allow" || true)
if [ -n "$hits" ]; then
  echo "$hits"
  echo "VERDICT: CONCURRENCY FINDINGS"
  exit 1
fi
echo "VERDICT: CONCURRENCY OK"
exit 0
