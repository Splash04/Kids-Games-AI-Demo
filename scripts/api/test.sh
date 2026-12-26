#!/usr/bin/env bash
# test.sh — run the API verification chain under the verdict contract.
#
# Usage: scripts/api/test.sh
#
# Steps (in order):
#   1. contract-lint   redocly lint on 04 API/contract/openapi.yaml
#   2. codegen-drift   scripts/api/codegen.sh all --check
#   3. deno-fmt        deno fmt --check inside 04 API/supabase/functions
#   4. deno-lint       deno lint inside 04 API/supabase/functions
#   5. deno-test       deno test unit tests (excluding *integration*.test.ts)
#   6. pgtap           supabase test db inside 04 API/
#   7. integration     deno test *integration*.test.ts
#
# Missing pieces report NOT CONFIGURED (not a pass, not a failure).
# Full output goes to <repo>/.tmp/api-test.<pid>.log.
# Exit: 0 ok or all unconfigured · 1 findings/failures · 2 setup error

set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null) \
  || root=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) \
  || root="$(cd "$here/../.." && pwd)"

api_dir="$root/04 API"
contract="$api_dir/contract/openapi.yaml"
redocly_cfg="$api_dir/contract/redocly.yaml"
codegen="$root/scripts/api/codegen.sh"
functions_dir="$api_dir/supabase/functions"
tests_dir="$functions_dir/tests"
db_tests_dir="$api_dir/supabase/tests/database"

# shellcheck disable=SC1091
. "$root/scripts/agent/lib/agent_out.sh"

out_dir=$(agent_out_dir "$root") || exit 2
log=$(agent_out_run_file "$out_dir" "api-test" "log")
: >"$log"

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

passed=0
failed=0
setup_errors=0
not_configured=0

step_ok() {
  printf '  OK             %s\n' "$1"
  passed=$((passed + 1))
}

step_na() {
  printf '  NOT CONFIGURED %s (%s)\n' "$1" "$2"
  not_configured=$((not_configured + 1))
}

step_fail() {
  printf '  FAILED         %s (%s)\n' "$1" "$2"
  failed=$((failed + 1))
}

step_setup() {
  printf '  SETUP ERROR    %s (%s)\n' "$1" "$2"
  setup_errors=$((setup_errors + 1))
}

run_step() {
  local name="$1"
  shift
  printf '=== %s ===\n' "$name" >>"$log"
  if "$@" >>"$log" 2>&1; then
    step_ok "$name"
  else
    local rc=$?
    step_fail "$name" "exit $rc — see log"
  fi
}

# 1. Contract lint
if [ ! -f "$contract" ]; then
  step_na "contract-lint" "04 API/contract/openapi.yaml not found"
elif redocly_bin=$(resolve_bin redocly); then
  if [ -f "$redocly_cfg" ]; then
    run_step "contract-lint" "$redocly_bin" lint --config "$redocly_cfg" "$contract"
  else
    run_step "contract-lint" "$redocly_bin" lint "$contract"
  fi
elif npx_bin=$(resolve_bin npx) && "$npx_bin" --no-install @redocly/cli --version >/dev/null 2>&1; then
  if [ -f "$redocly_cfg" ]; then
    run_step "contract-lint" "$npx_bin" --no-install @redocly/cli lint --config "$redocly_cfg" "$contract"
  else
    run_step "contract-lint" "$npx_bin" --no-install @redocly/cli lint "$contract"
  fi
else
  step_setup "contract-lint" "redocly CLI missing — run: mise install"
fi

# 2. Codegen drift
if [ ! -x "$codegen" ]; then
  step_na "codegen-drift" "scripts/api/codegen.sh not found"
else
  run_step "codegen-drift" "$codegen" all --check
fi

# Check whether any TypeScript sources exist in supabase/functions
has_ts=false
if [ -d "$functions_dir" ] && find "$functions_dir" -type f -name '*.ts' -print -quit 2>/dev/null | grep -q .; then
  has_ts=true
fi

deno_bin=""
if $has_ts; then
  deno_bin=$(resolve_bin deno || true)
fi

# 3. Deno fmt
if ! $has_ts; then
  step_na "deno-fmt" "no TypeScript files under 04 API/supabase/functions"
elif [ -z "$deno_bin" ]; then
  step_setup "deno-fmt" "deno missing — run: mise install deno"
else
  run_step "deno-fmt" bash -c 'cd "$1" && "$2" fmt --check' _ "$functions_dir" "$deno_bin"
fi

# 4. Deno lint
if ! $has_ts; then
  step_na "deno-lint" "no TypeScript files under 04 API/supabase/functions"
elif [ -z "$deno_bin" ]; then
  step_setup "deno-lint" "deno missing — run: mise install deno"
else
  run_step "deno-lint" bash -c 'cd "$1" && "$2" lint --permit-no-files' _ "$functions_dir" "$deno_bin"
fi

# 5. Deno unit tests
unit_tests=()
if [ -d "$tests_dir" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] && unit_tests+=("$f")
  done < <(find "$tests_dir" -type f -name '*.test.ts' ! -name '*integration*.test.ts' | sort)
fi

if [ "${#unit_tests[@]}" -eq 0 ]; then
  step_na "deno-test" "no unit test files under 04 API/supabase/functions/tests"
elif [ -z "$deno_bin" ]; then
  step_setup "deno-test" "deno missing — run: mise install deno"
else
  run_step "deno-test" bash -c 'cd "$1" && shift && "$1" test --allow-env --allow-read "${@:2}"' _ "$functions_dir" "$deno_bin" "${unit_tests[@]}"
fi

# 6. pgTAP database tests
has_pgtap=false
if [ -d "$db_tests_dir" ] && find "$db_tests_dir" -type f -name '*.test.sql' -print -quit 2>/dev/null | grep -q .; then
  has_pgtap=true
fi

if ! $has_pgtap; then
  step_na "pgtap" "no *.test.sql files under 04 API/supabase/tests/database"
elif ! supabase_bin=$(resolve_bin supabase); then
  step_setup "pgtap" "supabase missing — run: mise install supabase"
elif ! docker_bin=$(resolve_bin docker) || ! "$docker_bin" info >/dev/null 2>&1; then
  step_setup "pgtap" "docker not running — start OrbStack or Docker Desktop"
else
  run_step "pgtap" bash -c 'cd "$1" && "$2" test db' _ "$api_dir" "$supabase_bin"
fi

# 7. Integration tests
int_tests=()
if [ -d "$tests_dir" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] && int_tests+=("$f")
  done < <(find "$tests_dir" -type f -name '*integration*.test.ts' | sort)
fi

load_integration_env() {
  # Auto-populate local Supabase URL and keys from `supabase status` when unset.
  # Never prints key values to stdout or the log file.
  local supabase_bin python_bin status_file parsed
  supabase_bin=$(resolve_bin supabase) || return 1
  python_bin=$(resolve_bin python3) || return 1
  status_file=$(mktemp "${TMPDIR:-/tmp}/kg-api-status.XXXXXX") || return 1
  if ! (cd "$api_dir" && "$supabase_bin" status --output-format json) >"$status_file" 2>>"$log"; then
    rm -f "$status_file"
    return 1
  fi
  if ! parsed=$("$python_bin" - "$status_file" <<'PY'
import json, sys
raw = open(sys.argv[1], encoding="utf-8").read().strip()
api_url = pub_key = srv_key = ""
try:
    data = json.loads(raw)
    env_map = data.get("env") if isinstance(data.get("env"), dict) else data
    api_url = str(env_map.get("API_URL") or "")
    pub_key = str(env_map.get("PUBLISHABLE_KEY") or env_map.get("ANON_KEY") or "")
    srv_key = str(env_map.get("SERVICE_ROLE_KEY") or env_map.get("SECRET_KEY") or "")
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
        elif k in ("SERVICE_ROLE_KEY", "SECRET_KEY") and not srv_key:
            srv_key = v
print(api_url)
print(pub_key)
print(srv_key)
PY
  ); then
    rm -f "$status_file"
    return 1
  fi
  rm -f "$status_file"
  local url_val pub_val srv_val
  url_val=$(printf '%s\n' "$parsed" | sed -n '1p')
  pub_val=$(printf '%s\n' "$parsed" | sed -n '2p')
  srv_val=$(printf '%s\n' "$parsed" | sed -n '3p')
  [ -z "$INT_SUPABASE_URL" ] && INT_SUPABASE_URL="$url_val"
  [ -z "$INT_SUPABASE_PUBLISHABLE_KEY" ] && INT_SUPABASE_PUBLISHABLE_KEY="$pub_val"
  [ -z "$INT_SUPABASE_SERVICE_ROLE_KEY" ] && INT_SUPABASE_SERVICE_ROLE_KEY="$srv_val"
  [ -n "$url_val" ] && [ -n "$pub_val" ] || return 1
  return 0
}

if [ "${#int_tests[@]}" -eq 0 ]; then
  step_na "integration" "no *integration*.test.ts files under 04 API/supabase/functions/tests"
elif [ -z "$deno_bin" ]; then
  step_setup "integration" "deno missing — run: mise install deno"
elif ! docker_bin=$(resolve_bin docker) || ! "$docker_bin" info >/dev/null 2>&1; then
  step_setup "integration" "docker not running — start OrbStack or Docker Desktop"
else
  INT_SUPABASE_URL="${SUPABASE_URL:-}"
  INT_SUPABASE_PUBLISHABLE_KEY="${SUPABASE_PUBLISHABLE_KEY:-${SUPABASE_ANON_KEY:-}}"
  INT_SUPABASE_SERVICE_ROLE_KEY="${SUPABASE_SERVICE_ROLE_KEY:-}"
  env_load_ok=true
  if [ -z "$INT_SUPABASE_URL" ] || [ -z "$INT_SUPABASE_PUBLISHABLE_KEY" ]; then
    load_integration_env || env_load_ok=false
  elif [ -z "$INT_SUPABASE_SERVICE_ROLE_KEY" ] && [[ "$INT_SUPABASE_URL" =~ ^https?://(127\.0\.0\.1|localhost|\[::1\])(:[0-9]+)?(/|$) ]]; then
    load_integration_env || env_load_ok=false
  fi
  if [ -z "$INT_SUPABASE_URL" ] || [ -z "$INT_SUPABASE_PUBLISHABLE_KEY" ]; then
    step_setup "integration" "local Supabase stack not running or SUPABASE_URL/SUPABASE_PUBLISHABLE_KEY unset"
  elif ! $env_load_ok && [ -z "$INT_SUPABASE_SERVICE_ROLE_KEY" ] && [[ "$INT_SUPABASE_URL" =~ ^https?://(127\.0\.0\.1|localhost|\[::1\])(:[0-9]+)?(/|$) ]]; then
    step_setup "integration" "could not load local SUPABASE_SERVICE_ROLE_KEY from supabase status (needed for idempotent test cleanup)"
  else
    run_step "integration" env \
      SUPABASE_URL="$INT_SUPABASE_URL" \
      SUPABASE_PUBLISHABLE_KEY="$INT_SUPABASE_PUBLISHABLE_KEY" \
      SUPABASE_SERVICE_ROLE_KEY="$INT_SUPABASE_SERVICE_ROLE_KEY" \
      bash -c 'cd "$1" && shift && "$1" test --allow-net --allow-env --allow-read "${@:2}"' _ "$functions_dir" "$deno_bin" "${int_tests[@]}"
  fi
fi

echo "LOG: $log"
if [ "$failed" -gt 0 ]; then
  echo "VERDICT: API FAILED ($failed failed, $passed passed, $not_configured not configured)"
  exit 1
fi
if [ "$setup_errors" -gt 0 ]; then
  echo "VERDICT: SETUP ERROR ($setup_errors setup error(s), $passed passed, $not_configured not configured)"
  exit 2
fi
if [ "$passed" -eq 0 ]; then
  echo "VERDICT: API NOT CONFIGURED ($not_configured step(s) not configured)"
  exit 0
fi
echo "VERDICT: API OK ($passed passed, $not_configured not configured)"
exit 0
