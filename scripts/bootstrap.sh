#!/usr/bin/env bash
# bootstrap.sh — one-command fresh-clone setup for Kids-Games-AI-Demo.
#
# Usage:
#   scripts/bootstrap.sh [--no-api] [--no-open]
#
# Steps:
#   1. Unless --no-api: check Docker/OrbStack, run local.sh doctor -> start -> env
#   2. Check snapshot baseline status (snapshots.sh status)
#   3. Unless --no-open: open "03 iOS/KidsGamesApp.xcodeproj"
#
# Exit: 0 ok · 1 step failed · 2 missing prerequisite (with install hint)
set -uo pipefail

no_api=false
no_open=false
while [ $# -gt 0 ]; do
  case "$1" in
    --no-api) no_api=true; shift ;;
    --no-open) no_open=true; shift ;;
    -h|--help) grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown flag: $1" >&2; exit 2 ;;
  esac
done

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root" || exit 2

if ! $no_api; then
  if ! command -v docker >/dev/null 2>&1; then
    echo "ERROR: Docker is not installed or not on PATH." >&2
    echo "Install OrbStack (recommended on macOS): brew install --cask orbstack" >&2
    echo "Or Docker Desktop: https://www.docker.com/products/docker-desktop/" >&2
    echo "To skip the local API and run offline-first only: ./scripts/bootstrap.sh --no-api" >&2
    exit 2
  fi
  echo "=== 1/3 Checking local API prerequisites ==="
  ./scripts/api/local.sh doctor || exit 2
  echo "=== 2/3 Starting local API and writing app config ==="
  ./scripts/api/local.sh start || exit 1
  ./scripts/api/local.sh env || exit 1
else
  echo "=== Skipping local API (--no-api); app will run offline-first ==="
fi

echo "=== 3/3 Checking snapshot status ==="
./scripts/agent/snapshots.sh status || true

if ! $no_open; then
  echo "Opening Xcode project..."
  open "03 iOS/KidsGamesApp.xcodeproj" || { echo "ERROR: failed to open Xcode project" >&2; exit 1; }
fi

cat <<'EOF'

Bootstrap complete! Three things to try next:
  1. Run checks:        ./scripts/agent/change_scope.sh --mode worktree && python3 scripts/agent/tests/demo_smoke_test.py
  2. Run a task flow:   python3 scripts/agent/load_task.py task KG-001
  3. Inspect contract:  ./scripts/api/codegen.sh --check
EOF
