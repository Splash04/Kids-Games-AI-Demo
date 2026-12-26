#!/usr/bin/env bash
# state.sh — every fact the task flow needs, recomputed from git, the work dir and receipts.
#
# Usage: state.sh preflight [<source>]      the STATE block, RESUME_AT and one NEXT: line
#        state.sh next <source> [--unattended]   only the NEXT: line — the small-model loop
#        state.sh summary | resume | manifest | key | evidence-dir | changed
#        state.sh key-of <source>           KG-NNN, or "intake" when the source names no ticket
#        state.sh work-dir <source>         $HARNESS_WORK/<key>
#        state.sh receipt verify | receipt review | receipt harness
#        state.sh owed [--all]              one line per check: <check> <configured|unconfigured> <fresh|stale|absent> <verdict>
#                                           (the owed checks; --all: every kind, owed or not — pr_gate.sh reads it)
#        state.sh approve-plan <key>        record that the plan gate got a positive answer
#
# A receipt is not a claim; it is a CONCLUSION drawn from evidence the checks wrote themselves
# (scripts/agent/lib/evidence.sh). `receipt verify` asks change_scope.sh which checks this diff
# owes and refuses — printing MISSING: and the NEXT: command per gap, writing nothing — unless each
# left evidence keyed to the current change set. `receipt review` needs the review script's record.
# Typing the command is never enough on its own: a model reaching for the documented one-liner
# used to mint a verify receipt over checks that never ran.
#
# There is deliberately NO state file. Every fact is recomputed, so it cannot go stale silently. A
# JSON state file would claim `verified: true` long after the tree stopped matching what was
# verified, and nothing would surface the lie. The work dir holds only artifacts a step produced
# (task.md, plan.md, questions.md, review output) — never a claim about the tree.
#
# Exit: 0 ok · 1 receipt refused (evidence missing) · 2 setup error · 3 not a git repository

set -uo pipefail
usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null) \
  || root=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) \
  || { echo "SETUP ERROR: not a git repository" >&2; exit 3; }
cd "$root" || exit 2

scripts_dir="$root/scripts/agent"
skill_rel=".claude/skills/kids-games-task/scripts"
[ -f "$scripts_dir/project.conf" ] && . "$scripts_dir/project.conf"
: "${BASE_BRANCH:=main}"
# Run state lives in the repo's self-ignoring .tmp/ (lib/agent_out.sh), so `git clean -fdX` wipes it
# and a resume recomputes everything from git — the cost is re-running checks, never a wrong answer.
# CI and the eval sandbox point HARNESS_WORK outside the checkout.
: "${HARNESS_WORK:=$root/.tmp/harness}"
: "${RECEIPT_DIR:=$HARNESS_WORK/receipts}"
# Documentation is excluded from the manifest on purpose. A step that writes only documentation
# (the ticket's state, a findings note) then leaves receipts valid with NO exemption logic anywhere,
# and a step that edits code instead is blocked at publish. The rule enforces itself.
: "${KNOWLEDGE_RE:=^(docs/|\.okf/|\.claude/(harness|evals)/|\.claude/skills/.*\.md$|[A-Z]+\.md$|(.*/)?Snapshots\.lock$)}"
TICKET_KEY_RE='KG-[0-9]{3,}'

base_ref() {
  if git rev-parse --verify -q "origin/$BASE_BRANCH" >/dev/null 2>&1; then echo "origin/$BASE_BRANCH"
  else echo "$BASE_BRANCH"; fi
}
merge_base() { git merge-base HEAD "$(base_ref)" 2>/dev/null || true; }

# One path per line, a moved file as its two sides (the old path removed, the new one added) — never
# git's `old -> new` line, which is one bogus path. -z keeps names with spaces unquoted.
status_paths() {
  git status --porcelain -z --no-renames --untracked-files=all 2>/dev/null | tr '\0' '\n' | sed 's/^...//'
}

changed_paths() {
  local base; base=$(merge_base)
  {
    [ -n "$base" ] && git diff --no-renames --name-only "$base" HEAD 2>/dev/null
    status_paths
  } | sed '/^$/d; s/^"//; s/"$//' | sort -u
}

# The manifest is the load-bearing idea. Three ways to build it wrong, all of which shipped once:
#   1. Hashing PATCH TEXT — the bytes move when a change is committed, so the receipt reports stale
#      though the tree is identical, and the reflex it teaches is to re-issue receipts blindly.
#   2. Hashing the PATH LIST — a change set of only new files keeps a stable hash however those
#      files are edited, so the receipt stays valid over a tree nobody checked.
#   3. Sorting under the caller's locale — ICU collation and byte order give two digests for one
#      tree, intermittently, when a later step changes LANG.
# Hence: every path, content-hashed, sorted with LC_ALL=C.
change_manifest() {
  changed_paths | grep -Ev "$KNOWLEDGE_RE" | LC_ALL=C sort | while IFS= read -r p; do
    if [ -f "$p" ]; then printf '%s %s\n' "$(git hash-object -- "$p" 2>/dev/null || echo missing)" "$p"
    else printf 'deleted %s\n' "$p"; fi
  done | LC_ALL=C sort
}
manifest_hash() {
  local m; m=$(change_manifest)
  [ -z "$m" ] && { echo "empty"; return; }
  printf '%s' "$m" | git hash-object --stdin 2>/dev/null || printf '%s' "$m" | shasum | cut -d' ' -f1
}

# Status first, then transform: `git ... | tr || echo detached` tests tr, which always succeeds.
branch_slug() { local b; b=$(git symbolic-ref --short HEAD 2>/dev/null) || b=detached; printf '%s' "$b" | tr '/ ' '__'; }
receipt_path() { echo "$RECEIPT_DIR/$(branch_slug).$1"; }
evidence_dir() { echo "$HARNESS_WORK/evidence/$(branch_slug)"; }

evidence_state() { # <check> -> fresh|stale|absent, then the recorded verdict on line 2
  local f; f="$(evidence_dir)/$1"
  [ -f "$f" ] || { echo absent; echo; return; }
  if [ "$(sed -n 's/^KEY=//p' "$f")" = "$(manifest_hash)" ]; then echo fresh; else echo stale; fi
  sed -n 's/^VERDICT=//p' "$f"
}

# Which checks this diff owes. change_scope.sh decides; a check whose command is not configured owes
# nothing and is reported UNVERIFIED, so the receipt never reads as more than it is.
owed_checks() {
  local scope="$scripts_dir/change_scope.sh" line c out=""
  if [ -x "$scope" ]; then
    # A scope that cannot answer must never read as "nothing owed": the receipt would be issued over
    # checks nobody ran. Callers test for the marker.
    local scoped
    if ! scoped=$("$scope" --base "$(base_ref)" 2>/dev/null) || ! printf '%s\n' "$scoped" | grep -q '^CHECKS: '; then
      echo "__scope_error__"; return
    fi
    line=$(printf '%s\n' "$scoped" | sed -n 's/^CHECKS: //p')
    for c in $line; do
      case "$c" in build) out="$out build" ;; tests|test) out="$out test" ;; lint) out="$out lint" ;;
        leaks) out="$out leaks" ;;
        concurrency) out="$out concurrency" ;;
        api) out="$out api" ;;
        agent-tests) out="$out agent-tests" ;; harness-lint) out="$out harness-lint" ;;
        smoke) out="$out smoke" ;; evals-owed) out="$out evals-owed" ;;
        coverage) out="$out coverage" ;; quality) out="$out quality" ;; esac
    done
  else
    out="build test lint"
  fi
  echo $out
}
configured() {
  [ -f "$scripts_dir/run_check.sh" ] || return 1
  case "$1" in
    build) [ -n "${BUILD_CMD:-}" ] ;; test) [ -n "${TEST_CMD:-}" ] ;; lint) [ -n "${LINT_CMD:-}" ] ;;
    leaks) [ -n "${LEAKS_CMD:-}" ] || [ -f "$scripts_dir/leak_check.py" ] ;;
    concurrency) [ -n "${CONCURRENCY_CMD:-}" ] || [ -f "$scripts_dir/concurrency_check.sh" ] ;;
    api) [ -n "${API_CMD:-}" ] || [ -x "$scripts_dir/../api/test.sh" ] ;;
    agent-tests) [ -x "$scripts_dir/tests/run_all.sh" ] ;;
    harness-lint) [ -f "$scripts_dir/harness_lint.py" ] ;;
    coverage|quality) [ -f "$scripts_dir/quality_gates.py" ] ;;
    smoke) [ -n "${SMOKE_CMD:-}" ] ;; evals-owed) [ -n "${EVALS_OWED_CMD:-}" ] ;; *) return 1 ;;
  esac
}

receipt_state() { # <kind> -> valid | stale | absent
  local f; f=$(receipt_path "$1")
  [ -f "$f" ] || { echo absent; return; }
  # Line 1 only: a receipt may carry a second line of notes (the review's verdict), and a receipt
  # written before that line existed is just the hash — both stay valid.
  [ "$(head -1 "$f" 2>/dev/null)" = "$(manifest_hash)" ] && echo valid || echo stale
}
write_receipt() { # <kind> [<line 2: a note the receipt carries>]
  mkdir -p "$RECEIPT_DIR" 2>/dev/null || { echo "SETUP ERROR: cannot create $RECEIPT_DIR" >&2; exit 2; }
  { manifest_hash; [ -n "${2:-}" ] && echo "$2"; } > "$(receipt_path "$1")"
  echo "RECEIPT: $1 issued for manifest $(manifest_hash)"
}

# One line per check, for pr_gate.sh: `<check> <configured|unconfigured> <fresh|stale|absent> <verdict>`.
# --all lists every kind a project can configure, owed or not (the gate's --full).
owed_report() {
  local c cfg st verdict list
  if [ "${1:-}" = "--all" ]; then list="build test lint leaks concurrency api agent-tests harness-lint smoke evals-owed"; else list=$(owed_checks); fi
  [ "$list" = "__scope_error__" ] && { echo "SETUP ERROR: change_scope.sh failed — cannot tell which checks this change owes" >&2; exit 2; }
  for c in $list; do
    if configured "$c"; then cfg=configured; else cfg=unconfigured; fi
    { read -r st; read -r verdict; } < <(evidence_state "$c")
    echo "$c $cfg $st $verdict"
  done
}

receipt_verify() {
  local c st verdict missing=0 used="" unverified="" owed
  owed=$(owed_checks)
  if [ "$owed" = "__scope_error__" ]; then
    echo "VERDICT: RECEIPT REFUSED (change_scope.sh failed — cannot tell which checks this change owes)"
    exit 1
  fi
  for c in $owed; do
    if ! configured "$c"; then unverified="$unverified $c"; continue; fi
    # Advisory here, blocking only at the pre-PR gate (pr_gate.sh runs it live). A skill change must stay
    # committable before its evals have run, and a receipt is not where that is decided.
    if [ "$c" = evals-owed ]; then echo "ADVISORY: evals-owed (the pre-PR gate runs it live)"; continue; fi
    { read -r st; read -r verdict; } < <(evidence_state "$c")
    if [ "$st" = fresh ]; then used="$used $c"
    else
      missing=$((missing+1))
      echo "MISSING: $c ($st)"
      echo "NEXT: ./scripts/agent/run_check.sh $c"
    fi
  done
  if [ "$missing" -gt 0 ]; then
    echo
    echo "VERDICT: RECEIPT REFUSED ($missing check(s) without fresh evidence) — run them; a pass records itself"
    exit 1
  fi
  for c in $unverified; do echo "UNVERIFIED: $c (no command configured in project.conf — owed by the diff, never run)"; done
  write_receipt verify
  echo "EVIDENCE:${used:- none owed}"
}

receipt_review() {
  local st verdict
  { read -r st; read -r verdict; } < <(evidence_state review)
  if [ "$st" != fresh ]; then
    echo "MISSING: review ($st)"
    echo "NEXT: the REVIEW_CMD: line from \`$skill_rel/state.sh preflight\`"
    echo
    echo "VERDICT: RECEIPT REFUSED (no review record for this change set)"
    exit 1
  fi
  case "$verdict" in *"SETUP ERROR"*) echo "VERDICT: RECEIPT REFUSED (the review did not run: $verdict)"; exit 1 ;; esac
  # An unavailable review passes the PR gate but must stay visible in the receipt the gate summarises.
  case "$verdict" in *UNAVAILABLE*) write_receipt review "review: unavailable — $verdict" ;;
    *) write_receipt review "review: $verdict" ;; esac
  echo "REVIEW: $verdict"
  case "$verdict" in *UNAVAILABLE*) echo "GAP: no independent review ran — the report must say so, in those words" ;; esac
  case "$verdict" in *"PARTIAL COVERAGE"*) echo "GAP: part of the change was not reviewed — the report names what" ;; esac
}

branch()   { git symbolic-ref --short HEAD 2>/dev/null || echo detached; }
is_dirty() { [ -n "$(git status --porcelain 2>/dev/null)" ] && echo yes || echo no; }
commits()  { local b; b=$(merge_base); [ -n "$b" ] && git rev-list --count "$b"..HEAD 2>/dev/null || echo 0; }

# The task key: KG-NNN from the source itself or from the branch name; "intake" before load-task
# has turned a file, link or text into a ticket.
key_of() {
  local src="${1:-}" k
  k=$(printf '%s' "$src" | grep -oE "$TICKET_KEY_RE" | head -1)
  [ -z "$k" ] && k=$(branch | grep -oE "$TICKET_KEY_RE" | head -1)
  echo "${k:-intake}"
}
work_dir() { echo "$HARNESS_WORK/$(key_of "${1:-}")"; }
task_field() { # <work dir> <field> — one frontmatter line of task.md
  [ -f "$1/task.md" ] && sed -n "/^---$/,/^---$/s/^$2: *//p" "$1/task.md" | head -1
}
plan_hash() { [ -f "$1/plan.md" ] && git hash-object "$1/plan.md" 2>/dev/null; }
plan_state() { # <work dir> -> absent | unapproved | approved
  [ -f "$1/plan.md" ] || { echo absent; return; }
  [ -f "$1/plan.approved" ] && [ "$(cat "$1/plan.approved")" = "$(plan_hash "$1")" ] && echo approved || echo unapproved
}
repo_map_state() {
  [ -f "$scripts_dir/repo_map.py" ] && [ -f "$root/.okf/reference/repo-map.md" ] || { echo "n/a"; return; }
  python3 "$scripts_dir/repo_map.py" --check >/dev/null 2>&1 && echo ok || echo stale
}
published() { # the publish step wrote its URL here, and nothing is unpushed since
  local w="$1"
  [ -f "$w/published" ] || return 1
  git rev-parse -q --verify '@{u}' >/dev/null 2>&1 || return 1
  [ "$(git rev-list --count '@{u}'..HEAD 2>/dev/null || echo 1)" -eq 0 ]
}

# Most-advanced-first, and ambiguity always resolves toward the EARLIER step. The one that matters:
# never auto-implement from a plan whose approval you cannot prove.
resume_at() {
  local src="${1:-}" unattended="${2:-no}" w v r h
  w=$(work_dir "$src")
  v=$(receipt_state verify); r=$(receipt_state review); h=$(receipt_state harness)
  if [ ! -f "$w/task.md" ]; then echo intake
  elif [ "$(branch)" = "$BASE_BRANCH" ] || [ "$(branch)" = detached ]; then echo branch
  elif published "$w"; then echo done
  elif [ "$(commits)" -eq 0 ] && [ "$(is_dirty)" = no ]; then
    if [ "$unattended" = yes ]; then echo implement
    else case "$(plan_state "$w")" in absent) echo plan ;; unapproved) echo plan-gate ;; *) echo implement ;; esac; fi
  elif [ "$v" != valid ]; then echo implement
  elif [ "$(repo_map_state)" = stale ]; then echo maps
  elif [ "$(is_dirty)" = yes ]; then echo commit
  elif [ "$r" != valid ]; then echo review
  elif [ "$h" != valid ]; then echo harness
  else echo publish; fi
}

review_cmd() {
  local w="$1" mb; mb=$(merge_base)
  echo "mkdir -p $w/review && ./scripts/agent/independent_review.sh --from ${mb:-$(base_ref)} --to HEAD --out $w/review/review.md 2>&1 | tee $w/review/engine_out.txt"
}

next_line() { # <source> <unattended yes|no>
  local src="$1" un="$2" w at k ua s="$skill_rel"
  w=$(work_dir "$src"); k=$(key_of "$src"); at=$(resume_at "$src" "$un")
  ua=""; [ "$un" = yes ] && ua=" --unattended"
  case "$at" in
    intake)    echo "NEXT: invoke load-task with: \"${src:-<the task source>}\" --work-dir $HARNESS_WORK$ua — return its TASK block" ;;
    branch)    echo "NEXT: $s/guard.sh start$ua, then invoke start-branch with: --key $(task_field "$w" key) --type $(task_field "$w" type) --slug $(task_field "$w" slug)" ;;
    plan)      echo "NEXT: invoke plan-task with: --task-file $w/task.md --out $w/plan.md — then the plan gate" ;;
    plan-gate) echo "NEXT: show $w/plan.md's last block and ask the plan gate (references/gates.md); on Continue run: $s/state.sh approve-plan $k" ;;
    implement) echo "NEXT: $s/guard.sh implement$ua, then invoke plan-task with: --fix --task-file $w/task.md$([ -f "$w/plan.md" ] && echo " --plan $w/plan.md"), then verify-change, then $s/state.sh receipt verify" ;;
    maps)      echo "NEXT: invoke update-repo-map for the added/removed source files, then $s/state.sh receipt verify" ;;
    commit)    echo "NEXT: $s/guard.sh commit$ua, then invoke commit-change with: key $k, unattended=${un}, files: $(status_paths | sed '/^$/d' | tr '\n' ' ')" ;;
    review)    echo "NEXT: step 7 — 7a run: $(review_cmd "$w") ; 7b: ./scripts/agent/review_report.sh --out-file $w/review/engine_out.txt ; 7c triage; then $s/state.sh receipt review" ;;
    harness)   echo "NEXT: $s/guard.sh harness$ua, then capture findings inline (references/findings.md), then $s/state.sh receipt harness" ;;
    publish)   echo "NEXT: $s/guard.sh publish$ua, then invoke publish-change with: --key $k --work-dir $w$ua" ;;
    done)      echo "NEXT: report — already published: $(cat "$w/published" 2>/dev/null)" ;;
  esac
}

cmd=${1:-preflight}; shift || true
unattended=no
args=()
for a in "$@"; do [ "$a" = "--unattended" ] && unattended=yes || args+=("$a"); done
set -- "${args[@]+"${args[@]}"}"

case "$cmd" in
  -h|--help) usage ;;
  manifest) change_manifest; echo; echo "MANIFEST_HASH: $(manifest_hash)" ;;
  key) manifest_hash ;;
  changed) changed_paths ;;
  key-of) key_of "${1:-}" ;;
  work-dir) work_dir "${1:-}" ;;
  evidence-dir)
    # Off a task branch there is nothing to record against.
    [ "$(branch)" = "$BASE_BRANCH" ] && exit 1
    evidence_dir ;;
  approve-plan)
    w=$(work_dir "${1:-}")
    [ -f "$w/plan.md" ] || { echo "VERDICT: REFUSED (no plan at $w/plan.md)"; exit 1; }
    plan_hash "$w" > "$w/plan.approved"
    echo "VERDICT: PLAN APPROVED ($w/plan.md — any later edit to it needs a new gate)" ;;
  receipt)
    case "${1:-}" in
      verify)  receipt_verify ;;
      review)  receipt_review ;;
      # Findings capture is a judgement step and "zero findings" is a normal outcome, so it needs no
      # evidence — but it always follows a review, never replaces one.
      harness) [ "$(receipt_state review)" = valid ] \
                 || { echo "VERDICT: RECEIPT REFUSED (review receipt is $(receipt_state review) — capture findings after the review)"; exit 1; }
               write_receipt harness ;;
      *) echo "SETUP ERROR: receipt kind must be verify|review|harness" >&2; exit 2 ;;
    esac ;;
  owed) owed_report "${1:-}" ;;
  resume) echo "RESUME_AT: $(resume_at "${1:-}" "$unattended")" ;;
  next) next_line "${1:-}" "$unattended" ;;
  summary)
    echo "CHANGED: $(changed_paths | grep -c . || true) path(s)   BRANCH: $(branch)"
    echo "DIRTY: $(is_dirty)   VERIFY: $(receipt_state verify)   REVIEW: $(receipt_state review)   RESUME_AT: $(resume_at "${1:-}" "$unattended")" ;;
  preflight)
    src=${1:-}; w=$(work_dir "$src")
    echo "STATE:"
    printf '%-14s %s\n' "TASK:"       "$(key_of "$src")" \
                        "WORK_DIR:"   "$w" \
                        "TASK_FILE:"  "$([ -f "$w/task.md" ] && echo "$w/task.md" || echo absent)" \
                        "PLAN:"       "$(plan_state "$w")" \
                        "BRANCH:"     "$(branch)" \
                        "BASE:"       "$(base_ref)" \
                        "DIRTY:"      "$(is_dirty)" \
                        "COMMITS:"    "$(commits)"
    # `grep -c` prints 0 AND exits 1 on no match, so `|| echo 0` printed "0" twice.
    printf '%-14s %s\n' "CHANGED:"    "$(changed_paths | grep -c . || true)" \
                        "MANIFEST:"   "$(manifest_hash)" \
                        "VERIFY_OK:"  "$(receipt_state verify)" \
                        "REVIEW_OK:"  "$(receipt_state review)" \
                        "HARNESS_OK:" "$(receipt_state harness)" \
                        "REPO_MAP:"   "$(repo_map_state)" \
                        "QUESTIONS:"  "$([ -f "$w/questions.md" ] && echo "present ($w/questions.md)" || echo absent)"
    echo "REVIEW_CMD:   $(review_cmd "$w")"
    echo "REVIEW_OUT:   $w/review/engine_out.txt"
    echo
    echo "RESUME_AT: $(resume_at "$src" "$unattended")"
    next_line "$src" "$unattended"
    echo
    echo "VERDICT: STATE READ" ;;
  *) echo "SETUP ERROR: unknown command: $cmd" >&2; exit 2 ;;
esac
exit 0
