#!/usr/bin/env bash
# local.sh — manage the local Supabase API stack under `04 API/`.
#
# Usage: scripts/api/local.sh <doctor|start [--no-reset]|env|reset|serve|stop>
#
# Commands:
#   doctor            check docker, supabase, deno and node; print install hints when missing
#   start [--no-reset] start local stack, reset database (unless --no-reset), run seed_assets.sh if present
#   env     write `03 iOS/Config/API.local.xcconfig` from `supabase status -o env`
#   reset   reset local database to migrations + seed
#   serve   serve Edge Functions locally with hot reload
#   stop    stop the local Supabase stack
#
# Logs go to <repo>/.tmp/api-local.<pid>.log via scripts/agent/lib/agent_out.sh.
# Exit: 0 ok · 1 command failed · 2 missing prerequisite or usage error

set -euo pipefail
usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null) \
  || root=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) \
  || root="$(cd "$here/../.." && pwd)"

api_dir="$root/04 API"
xcconfig="$root/03 iOS/Config/API.local.xcconfig"
seed_assets="$root/scripts/api/seed_assets.sh"

# shellcheck disable=SC1091
. "$root/scripts/agent/lib/agent_out.sh"

out_dir=$(agent_out_dir "$root") || exit 2
log=$(agent_out_run_file "$out_dir" "api-local" "log")

# Resolve a tool from PATH first, then via mise shims if mise is installed.
resolve_bin() {
  local name="$1"
  if command -v "$name" >/dev/null 2>&1; then
    command -v "$name"
    return 0
  fi
  if command -v mise >/dev/null 2>&1; then
    local p
    if p=$(mise which "$name" 2>/dev/null) && [ -n "$p" ] && [ -x "$p" ]; then
      printf '%s\n' "$p"
      return 0
    fi
  fi
  if [ "$name" = "docker" ] && [ -x "/Applications/OrbStack.app/Contents/MacOS/xbin/docker" ]; then
    printf '%s\n' "/Applications/OrbStack.app/Contents/MacOS/xbin/docker"
    return 0
  fi
  return 1
}

# Supabase CLI 3.x shells out to `docker` on PATH, which may miss OrbStack xbin in non-login shells.
if docker_path=$(resolve_bin docker); then
  docker_dir=$(dirname "$docker_path")
  case ":$PATH:" in
    *":$docker_dir:"*) ;;
    *) export PATH="$docker_dir:$PATH" ;;
  esac
fi

install_hint() {
  case "$1" in
    docker)   printf 'brew install --cask orbstack (or install Docker Desktop)' ;;
    supabase) printf 'mise install supabase' ;;
    deno)     printf 'mise install deno' ;;
    node)     printf 'mise install node' ;;
    *)        printf 'install %s' "$1" ;;
  esac
}

require_bin() {
  local name="$1"
  local bin
  if ! bin=$(resolve_bin "$name"); then
    echo "VERDICT: SETUP ERROR ($name missing — run: $(install_hint "$name"))"
    exit 2
  fi
  printf '%s' "$bin"
}

check_doctor() {
  local missing=()
  local hints=()
  local t
  for t in docker supabase deno node; do
    if ! resolve_bin "$t" >/dev/null; then
      missing+=("$t")
      hints+=("$t: $(install_hint "$t")")
    fi
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    local joined
    joined=$(printf '%s; ' "${hints[@]}")
    joined="${joined%; }"
    echo "LOG: $log"
    echo "VERDICT: SETUP ERROR (missing ${missing[*]} — $joined)"
    exit 2
  fi
  local docker_bin
  docker_bin=$(resolve_bin docker)
  if ! "$docker_bin" info >/dev/null 2>&1; then
    echo "LOG: $log"
    echo "VERDICT: SETUP ERROR (docker daemon not running — start OrbStack or Docker Desktop)"
    exit 2
  fi
  echo "LOG: $log"
  echo "VERDICT: API_DOCTOR OK (docker daemon running, supabase, deno, node)"
}

require_api_dir() {
  if [ ! -d "$api_dir/supabase" ]; then
    echo "VERDICT: SETUP ERROR ($api_dir/supabase missing — run supabase init inside 04 API/)"
    exit 2
  fi
}

cmd_start() {
  require_api_dir
  local no_reset=false
  if [ "${1:-}" = "--no-reset" ]; then
    no_reset=true
    shift
  elif [ $# -gt 0 ]; then
    echo "VERDICT: SETUP ERROR (unknown start flag '$1' — use start [--no-reset])" >&2
    exit 2
  fi
  local docker_bin supabase_bin
  docker_bin=$(require_bin docker)
  supabase_bin=$(require_bin supabase)

  if ! "$docker_bin" info >/dev/null 2>&1; then
    echo "VERDICT: SETUP ERROR (docker daemon not running — start OrbStack or Docker Desktop)"
    exit 2
  fi

  if ! (cd "$api_dir" && "$supabase_bin" start) >"$log" 2>&1; then
    echo "LOG: $log"
    echo "VERDICT: API_START FAILED (supabase start failed — see log)"
    exit 1
  fi

  if ! $no_reset; then
    if ! (cd "$api_dir" && "$supabase_bin" db reset) >>"$log" 2>&1; then
      echo "LOG: $log"
      echo "VERDICT: API_START FAILED (supabase db reset failed — see log)"
      exit 1
    fi
  fi

  if ! $no_reset && [ -x "$seed_assets" ]; then
    if ! "$seed_assets" --upload-only >>"$log" 2>&1; then
      echo "LOG: $log"
      echo "VERDICT: API_START FAILED (seed_assets.sh failed — see log)"
      exit 1
    fi
  fi

  local suffix="reset+seeded"
  $no_reset && suffix="no-reset"
  echo "LOG: $log"
  echo "VERDICT: API_START OK ($suffix — run scripts/api/local.sh env to write API.local.xcconfig)"
}

cmd_env() {
  require_api_dir
  local supabase_bin
  supabase_bin=$(require_bin supabase)
  # Run in a subshell so EXIT trap and umask stay scoped and always clean up status.env.
  (
    raw_dir=$(agent_raw_dir) || exit 2
    trap 'rm -rf "$raw_dir"' EXIT
    status_file="$raw_dir/status.env"

    if ! (cd "$api_dir" && "$supabase_bin" status --output-format json) >"$status_file" 2>"$log"; then
      echo "LOG: $log"
      echo "VERDICT: API_ENV FAILED (supabase status failed — is the local stack running?)"
      exit 1
    fi

    python_bin=$(resolve_bin python3) || {
      echo "VERDICT: SETUP ERROR (python3 missing)"
      exit 2
    }
    parsed_status=$("$python_bin" - "$status_file" <<'PY'
import json, sys
raw = open(sys.argv[1], encoding="utf-8").read().strip()
api_url = ""
pub_key = ""
try:
    data = json.loads(raw)
    env_map = data.get("env") if isinstance(data.get("env"), dict) else data
    api_url = str(env_map.get("API_URL") or "")
    pub_key = str(env_map.get("PUBLISHABLE_KEY") or env_map.get("ANON_KEY") or "")
except json.JSONDecodeError:
    for line in raw.splitlines():
        if "=" not in line:
            continue
        k, v = line.split("=", 1)
        v = v.strip().strip('"').strip("'")
        if k == "API_URL" and not api_url:
            api_url = v
        elif k in ("PUBLISHABLE_KEY", "ANON_KEY") and not pub_key:
            pub_key = v
print(api_url)
print(pub_key)
PY
    )
    api_url=$(printf '%s\n' "$parsed_status" | sed -n '1p')
    pub_key=$(printf '%s\n' "$parsed_status" | sed -n '2p')

    if [ -z "$api_url" ] || [ -z "$pub_key" ]; then
      echo "LOG: $log"
      echo "VERDICT: API_ENV FAILED (API_URL or PUBLISHABLE_KEY/ANON_KEY missing from supabase status)"
      exit 1
    fi

    # Xcode .xcconfig treats `//` as a comment; escape it so URLs are preserved verbatim.
    escaped_url="${api_url//\/\//\/\$()\/}"
    mkdir -p "$(dirname "$xcconfig")"
    umask 077
    cat >"$xcconfig" <<EOF
// Generated by scripts/api/local.sh env — do not commit.
KG_API_BASE_URL = ${escaped_url}
KG_API_PUBLISHABLE_KEY = ${pub_key}
EOF

    echo "LOG: $log"
    echo "VERDICT: API_ENV OK (wrote 03 iOS/Config/API.local.xcconfig)"
  )
}

cmd_reset() {
  require_api_dir
  local supabase_bin
  supabase_bin=$(require_bin supabase)
  if ! (cd "$api_dir" && "$supabase_bin" db reset) >"$log" 2>&1; then
    echo "LOG: $log"
    echo "VERDICT: API_RESET FAILED (see log)"
    exit 1
  fi
  echo "LOG: $log"
  echo "VERDICT: API_RESET OK"
}

cmd_serve() {
  require_api_dir
  local supabase_bin
  supabase_bin=$(require_bin supabase)
  echo "LOG: $log"
  echo "SERVING: supabase functions serve in 04 API/ (Ctrl-C to stop)"
  (cd "$api_dir" && exec "$supabase_bin" functions serve)
}

cmd_stop() {
  require_api_dir
  local supabase_bin
  supabase_bin=$(require_bin supabase)
  if ! (cd "$api_dir" && "$supabase_bin" stop) >"$log" 2>&1; then
    echo "LOG: $log"
    echo "VERDICT: API_STOP FAILED (see log)"
    exit 1
  fi
  echo "LOG: $log"
  echo "VERDICT: API_STOP OK"
}

cmd="${1:-}"; shift || true
case "$cmd" in
  -h|--help|"") usage ;;
  doctor) check_doctor ;;
  start)  cmd_start "$@" ;;
  env)    cmd_env ;;
  reset)  cmd_reset ;;
  serve)  cmd_serve ;;
  stop)   cmd_stop ;;
  *)
    echo "VERDICT: SETUP ERROR (unknown command '$cmd' — use doctor|start|env|reset|serve|stop)" >&2
    exit 2
    ;;
esac
