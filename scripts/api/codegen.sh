#!/usr/bin/env bash
# codegen.sh — generate API clients/types from OpenAPI and local Supabase schema.
#
# Usage: scripts/api/codegen.sh <swift|ts|db|all> [--check]
#
# Targets:
#   swift   generate 03 iOS/Packages/KidsGamesAPIClient/Sources/KidsGamesAPIClient/Generated/*.swift
#   ts      generate 04 API/supabase/functions/_shared/contract.gen.ts (openapi-typescript version from 04 API/package.json)
#   db      generate 04 API/supabase/functions/_shared/database.gen.ts (supabase gen types typescript --local)
#   all     run swift, ts, and db
#
# Flags:
#   --check generate into a temporary directory, diff against committed outputs, and exit 1 on drift.
#
# Logs go to <repo>/.tmp/agent/api-codegen.<pid>.log via scripts/agent/lib/agent_out.sh.
# Exit: 0 ok · 1 drift or generation failure · 2 setup error or invalid usage

set -uo pipefail

usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 2; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null) \
  || root=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) \
  || root="$(cd "$here/../.." && pwd)"

api_dir="$root/04 API"
contract="$api_dir/contract/openapi.yaml"
swift_codegen_dir="$api_dir/tools/swift-codegen"
swift_pkg_dir="$root/03 iOS/Packages/KidsGamesAPIClient"
swift_gen_dir="$swift_pkg_dir/Sources/KidsGamesAPIClient/Generated"
swift_cfg="$swift_pkg_dir/openapi-generator-config.yaml"
functions_shared_dir="$api_dir/supabase/functions/_shared"
ts_out="$functions_shared_dir/contract.gen.ts"
db_out="$functions_shared_dir/database.gen.ts"
api_pkg_json="$api_dir/package.json"
gen_header="// GENERATED - do not edit; run scripts/api/codegen.sh"

# shellcheck disable=SC1091
. "$root/scripts/agent/lib/agent_out.sh"

out_dir=$(agent_out_dir "$root") || exit 2
log=$(agent_out_run_file "$out_dir" "api-codegen" "log")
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
  return 1
}

target=""
check_mode=false
while [ $# -gt 0 ]; do
  case "$1" in
    swift|ts|db|all)
      if [ -n "$target" ]; then
        echo "VERDICT: SETUP ERROR (multiple targets specified: '$target' and '$1')" >&2
        exit 2
      fi
      target="$1"
      ;;
    --check)
      check_mode=true
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "VERDICT: SETUP ERROR (unknown argument '$1' — use swift|ts|db|all [--check])" >&2
      exit 2
      ;;
  esac
  shift
done

if [ -z "$target" ]; then
  echo "VERDICT: SETUP ERROR (missing target — use swift|ts|db|all [--check])" >&2
  exit 2
fi

if [ ! -f "$contract" ]; then
  echo "LOG: $log"
  echo "VERDICT: SETUP ERROR (missing contract: 04 API/contract/openapi.yaml)"
  exit 2
fi

passed=0
drifted=0
failed=0
setup_errors=0
not_configured=0
stale_files=()

step_ok() {
  printf '  OK             %s\n' "$1"
  passed=$((passed + 1))
}

step_na() {
  printf '  NOT CONFIGURED %s (%s)\n' "$1" "$2"
  not_configured=$((not_configured + 1))
}

step_drift() {
  printf '  DRIFT          %s (%s)\n' "$1" "$2"
  drifted=$((drifted + 1))
  stale_files+=("$2")
}

step_fail() {
  printf '  FAILED         %s (%s)\n' "$1" "$2"
  failed=$((failed + 1))
}

step_setup() {
  printf '  SETUP ERROR    %s (%s)\n' "$1" "$2"
  setup_errors=$((setup_errors + 1))
}

run_swift() {
  local swift_bin
  if ! swift_bin=$(resolve_bin swift); then
    step_setup "swift" "swift toolchain missing"
    return
  fi
  if [ ! -f "$swift_codegen_dir/Package.swift" ] || [ ! -f "$swift_cfg" ]; then
    step_setup "swift" "missing swift-codegen Package.swift or openapi-generator-config.yaml"
    return
  fi

  local tmp_dir
  tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/kg-codegen-swift.XXXXXX") || {
    step_setup "swift" "could not create temp directory"
    return
  }
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp_dir'" RETURN

  printf '=== swift-openapi-generator ===\n' >>"$log"
  if ! "$swift_bin" run --package-path "$swift_codegen_dir" swift-openapi-generator generate \
    --config "$swift_cfg" \
    --output-directory "$tmp_dir" \
    "$contract" >>"$log" 2>&1; then
    step_fail "swift" "swift-openapi-generator failed — see log"
    return
  fi

  local gen_files=()
  local gen_f
  while IFS= read -r gen_f; do
    [ -n "$gen_f" ] && gen_files+=("$(basename "$gen_f")")
  done < <(find "$tmp_dir" -maxdepth 1 -type f -name '*.swift' | sort)

  if [ "${#gen_files[@]}" -eq 0 ] || [ ! -f "$tmp_dir/Types.swift" ] || [ ! -f "$tmp_dir/Client.swift" ]; then
    step_fail "swift" "generator did not produce expected Swift files (Types.swift, Client.swift)"
    return
  fi

  if $check_mode; then
    local swift_drifted=false
    local f
    for f in "${gen_files[@]}"; do
      local rel="03 iOS/Packages/KidsGamesAPIClient/Sources/KidsGamesAPIClient/Generated/$f"
      if [ ! -f "$swift_gen_dir/$f" ]; then
        step_drift "swift" "$rel (missing)"
        swift_drifted=true
      elif ! diff -u "$swift_gen_dir/$f" "$tmp_dir/$f" >>"$log" 2>&1; then
        step_drift "swift" "$rel"
        swift_drifted=true
      fi
    done
    if [ -d "$swift_gen_dir" ]; then
      local extra base is_expected
      while IFS= read -r extra; do
        [ -z "$extra" ] && continue
        base=$(basename "$extra")
        is_expected=false
        for f in "${gen_files[@]}"; do
          if [ "$base" = "$f" ]; then
            is_expected=true
            break
          fi
        done
        if ! $is_expected; then
          step_drift "swift" "03 iOS/Packages/KidsGamesAPIClient/Sources/KidsGamesAPIClient/Generated/$base (unexpected)"
          swift_drifted=true
        fi
      done < <(find "$swift_gen_dir" -maxdepth 1 -type f -name '*.swift' | sort)
    fi
    if ! $swift_drifted; then
      step_ok "swift"
    fi
  else
    mkdir -p "$swift_gen_dir"
    find "$swift_gen_dir" -maxdepth 1 -type f -name '*.swift' -delete
    for f in "${gen_files[@]}"; do
      cp "$tmp_dir/$f" "$swift_gen_dir/$f"
    done
    step_ok "swift"
  fi
}

run_ts() {
  local npx_bin
  if ! npx_bin=$(resolve_bin npx); then
    step_setup "ts" "npx missing — run: mise install node"
    return
  fi

  local node_bin openapi_ts_version
  if ! node_bin=$(resolve_bin node); then
    step_setup "ts" "node missing — run: mise install node"
    return
  fi
  if [ ! -f "$api_pkg_json" ]; then
    step_setup "ts" "missing 04 API/package.json"
    return
  fi
  openapi_ts_version=$("$node_bin" -e '
    const fs = require("node:fs");
    const pkg = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
    const v = pkg.devDependencies && pkg.devDependencies["openapi-typescript"];
    if (!v || !/^[0-9]+\.[0-9]+\.[0-9]+(?:[-+][0-9A-Za-z.-]+)?$/.test(v)) process.exit(1);
    process.stdout.write(v);
  ' "$api_pkg_json" 2>>"$log") || {
    step_setup "ts" "invalid or missing exact openapi-typescript pin in 04 API/package.json"
    return
  }

  local tmp_dir
  tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/kg-codegen-ts.XXXXXX") || {
    step_setup "ts" "could not create temp directory"
    return
  }
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp_dir'" RETURN

  local raw_out="$tmp_dir/raw.ts"
  local candidate="$tmp_dir/contract.gen.ts"

  printf '=== openapi-typescript@%s ===\n' "$openapi_ts_version" >>"$log"
  if ! "$npx_bin" --yes "openapi-typescript@${openapi_ts_version}" "$contract" -o "$raw_out" >>"$log" 2>&1; then
    step_fail "ts" "openapi-typescript failed — see log"
    return
  fi

  {
    printf '%s\n\n' "$gen_header"
    cat "$raw_out"
  } >"$candidate"

  if $check_mode; then
    local rel="04 API/supabase/functions/_shared/contract.gen.ts"
    if [ ! -f "$ts_out" ]; then
      step_drift "ts" "$rel (missing)"
    elif ! diff -u "$ts_out" "$candidate" >>"$log" 2>&1; then
      step_drift "ts" "$rel"
    else
      step_ok "ts"
    fi
  else
    mkdir -p "$functions_shared_dir"
    cp "$candidate" "$ts_out"
    step_ok "ts"
  fi
}

run_db() {
  local supabase_bin
  if ! supabase_bin=$(resolve_bin supabase); then
    if $check_mode; then
      step_na "db" "supabase CLI missing — run: mise install supabase"
    else
      step_setup "db" "supabase CLI missing — run: mise install supabase"
    fi
    return
  fi

  local tmp_dir
  tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/kg-codegen-db.XXXXXX") || {
    step_setup "db" "could not create temp directory"
    return
  }
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp_dir'" RETURN

  if ! (cd "$api_dir" && "$supabase_bin" status) >>"$log" 2>&1; then
    if $check_mode; then
      step_na "db" "local Supabase stack is not running"
    else
      step_setup "db" "local Supabase stack is not running — run: scripts/api/local.sh start"
    fi
    return
  fi

  local raw_out="$tmp_dir/raw.ts"
  local candidate="$tmp_dir/database.gen.ts"

  printf '=== supabase gen types typescript --local ===\n' >>"$log"
  if ! (cd "$api_dir" && "$supabase_bin" gen types typescript --local) >"$raw_out" 2>>"$log"; then
    step_fail "db" "supabase gen types failed — see log"
    return
  fi

  {
    printf '%s\n\n' "$gen_header"
    cat "$raw_out"
  } >"$candidate"

  if $check_mode; then
    local rel="04 API/supabase/functions/_shared/database.gen.ts"
    if [ ! -f "$db_out" ]; then
      step_drift "db" "$rel (missing)"
    elif ! diff -u "$db_out" "$candidate" >>"$log" 2>&1; then
      step_drift "db" "$rel"
    else
      step_ok "db"
    fi
  else
    mkdir -p "$functions_shared_dir"
    cp "$candidate" "$db_out"
    step_ok "db"
  fi
}

case "$target" in
  swift) run_swift ;;
  ts)    run_ts ;;
  db)    run_db ;;
  all)
    run_swift
    run_ts
    run_db
    ;;
esac

echo "LOG: $log"
if [ "$failed" -gt 0 ]; then
  echo "VERDICT: CODEGEN FAILED ($failed failed, $drifted drifted, $passed passed, $not_configured not configured)"
  exit 1
fi
if [ "$drifted" -gt 0 ]; then
  echo "STALE: ${stale_files[*]}"
  echo "VERDICT: CODEGEN DRIFT ($drifted stale file(s); run scripts/api/codegen.sh $target)"
  exit 1
fi
if [ "$setup_errors" -gt 0 ]; then
  echo "VERDICT: SETUP ERROR ($setup_errors setup error(s), $passed passed, $not_configured not configured)"
  exit 2
fi
if [ "$passed" -eq 0 ]; then
  echo "VERDICT: CODEGEN NOT CONFIGURED ($not_configured target(s) not configured)"
  exit 0
fi
echo "VERDICT: CODEGEN OK ($passed passed, $not_configured not configured)"
exit 0
