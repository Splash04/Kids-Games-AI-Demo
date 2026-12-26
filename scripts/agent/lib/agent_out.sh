#!/usr/bin/env bash
# agent_out.sh — where agent tools put what they write. Sourced, not executed.
#
#   . "$here/lib/agent_out.sh"
#   out=$(agent_out_dir "$root") || exit 2          # <repo>/.tmp — reports and logs
#   log=$(agent_out_run_file "$out" test log)        # <repo>/.tmp/test.<pid>.log
#   raw=$(agent_raw_dir) || exit 2                   # private 0700 dir for UNSANITIZED data
#
# ONE FOLDER, INSIDE THE REPO, IGNORING ITSELF. Tools that each pick their own place end up
# with ten gitignored names at the root — and the one that forgets leaves a dirty tree that
# the commit gate then blocks on. `.tmp/` carries its own `.gitignore` containing `*`, so it
# needs no edit to the project's .gitignore and never shows in `git status`. Some agent
# hosts also refuse an argument naming a path outside the workspace, which makes `/tmp`
# outputs unusable there; a repo-relative path works everywhere, CI artifacts included.
#
# WHAT NEVER GOES IN IT: raw payloads before sanitizing — error-tracker events, CI logs.
# Inside the repo, code search, indexing or a stray `git add -f` can reach them. Those go
# in agent_raw_dir, a private directory the caller deletes on exit.
#
# PER-RUN NAMES for anything a second concurrent run could clobber. One fixed path per tool
# lets two runs (a verifier subagent beside the main session) destroy each other's results
# mid-run. Per-pid names, newest three kept, still bound the pile-up.

agent_out_dir() { # agent_out_dir <repo root> -> prints <root>/.tmp
  local d="${1:?agent_out_dir needs the repo root}/.tmp"
  if [ -L "$d" ]; then
    # A symlinked output dir would write reports — and a clear would delete — wherever it
    # points. Refuse before any tool writes through it.
    echo "VERDICT: SETUP ERROR — $d is a symlink; refusing to write agent output through it" >&2
    return 2
  fi
  mkdir -p "$d" 2>/dev/null || { echo "VERDICT: SETUP ERROR — cannot create $d" >&2; return 2; }
  [ -f "$d/.gitignore" ] || printf '# Agent tool output. Reports and logs only, never raw payloads.\n*\n' > "$d/.gitignore"
  printf '%s' "$d"
}

agent_out_run_file() { # agent_out_run_file <dir> <stem> <ext> -> <dir>/<stem>.<pid>.<ext>
  local dir="$1" stem="$2" ext="$3" old
  # Keep the newest three of this stem; ls -t is portable where find -printf is not.
  # shellcheck disable=SC2012
  ls -t "$dir/$stem".*."$ext" 2>/dev/null | tail -n +3 | while IFS= read -r old; do rm -f "$old"; done
  printf '%s/%s.%s.%s' "$dir" "$stem" "$$" "$ext"
}

agent_out_latest() { # agent_out_latest <dir> <stem> <ext> -> newest existing run file, or nothing
  # shellcheck disable=SC2012
  ls -t "$1/$2".*."$3" 2>/dev/null | head -1
}

agent_raw_dir() { # -> a fresh 0700 directory under $TMPDIR. The caller removes it.
  local d
  d=$(mktemp -d "${TMPDIR:-/tmp}/harness-raw.XXXXXX" 2>/dev/null) \
    || { echo "VERDICT: SETUP ERROR — cannot create a private staging directory" >&2; return 2; }
  chmod 700 "$d"
  printf '%s' "$d"
}
