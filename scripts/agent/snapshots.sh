#!/usr/bin/env bash
# DEMO: simplified. The production version also tracks per-suite input hashes, a committed lock file, and base-branch baselines in a separate worktree.
# snapshots.sh — manage local snapshot references in `05 Snapshots/` (git-ignored).
# Usage: snapshots.sh [--ci] [status|verify|record|baseline] [<Suite>...]
set -uo pipefail

if [ "${1:-}" = "--ci" ]; then
  shift
fi
cmd="${1:-status}"
shift || true
root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR — not a git repository"; exit 2; }
store="$root/05 Snapshots"
dest="platform=iOS Simulator,name=${SIM_DEVICE_NAME:-iPhone 17 Pro}"
if [ -n "${KG_SIM_UDID:-}" ]; then
  dest="id=${KG_SIM_UDID}"
fi

case "$cmd" in
  status)
    if [ -d "$store" ]; then
      count=$(find "$store" -name '*.png' 2>/dev/null | wc -l | tr -d ' ')
      echo "SNAPSHOTS: $count reference image(s) in 05 Snapshots/"
    else
      echo "SNAPSHOTS: no local baseline yet (run: ./scripts/agent/snapshots.sh record)"
    fi
    echo "VERDICT: SNAPSHOTS STATUS OK"
    ;;
  record|baseline)
    mkdir -p "$store"
    echo "Recording snapshot baseline into 05 Snapshots/..."
    SNAPSHOT_RECORD=1 xcodebuild -project "$root/03 iOS/KidsGamesApp.xcodeproj" -scheme KidsGamesApp \
      -destination "$dest" \
      -only-testing:KidsGamesAppTests/GameMenuSnapshotTests test || { echo "VERDICT: SNAPSHOTS RECORD FAILED"; exit 1; }
    echo "VERDICT: SNAPSHOTS RECORD OK"
    ;;
  verify)
    echo "Verifying snapshots against 05 Snapshots/..."
    xcodebuild -project "$root/03 iOS/KidsGamesApp.xcodeproj" -scheme KidsGamesApp \
      -destination "$dest" \
      -only-testing:KidsGamesAppTests/GameMenuSnapshotTests test || { echo "VERDICT: SNAPSHOTS VERIFY FAILED"; exit 1; }
    echo "VERDICT: SNAPSHOTS VERIFY OK"
    ;;
  -h|--help)
    echo "Usage: snapshots.sh [--ci] [status|verify|record|baseline]"
    ;;
  *)
    echo "VERDICT: SETUP ERROR — unknown command '$cmd'"
    exit 2
    ;;
esac
exit 0
