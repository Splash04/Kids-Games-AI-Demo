#!/usr/bin/env bash
# guard.sh — the one place that checks the flow's preconditions together.
#
# Usage: guard.sh <start|implement|commit|harness|publish> [--unattended] [--task <id>]
#
# Each child skill self-guards: the commit skill refuses on a protected branch, the
# publish skill refuses on a dirty tree, the plan skill refuses to touch git at all.
# NONE of them can see the others' preconditions, and none knows whether the tree in
# front of it is the tree that was verified. This checks them together, mechanically,
# so an unattended run cannot walk past a condition a human would have caught.
#
# Prints one BLOCK or WARN line per finding, then PASS or BLOCK.
# Exit: 0 PASS · 1 BLOCK · 2 usage · 3 not a git repository
#
# A BLOCK is final. Fix the cause, never the state — a gate that gets worked around is
# worse than no gate, because the reflex it trains outlives the run.

set -uo pipefail
usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
state="$here/state.sh"
[ -x "$state" ] || { echo "SETUP ERROR: state.sh not found beside guard.sh" >&2; exit 2; }
root=$(git -C "$here" rev-parse --show-toplevel 2>/dev/null) \
  || root=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) \
  || { echo "SETUP ERROR: not a git repository" >&2; exit 3; }
cd "$root" || exit 2
# project.conf lives with the shared scripts. This line used to look only beside itself, never found
# it, and ran every gate on defaults — no publish credentials to check — without saying so.
for c in "$root/scripts/agent/project.conf" "$here/project.conf"; do [ -f "$c" ] && { . "$c"; break; }; done
: "${BASE_BRANCH:=main}"
: "${PROTECTED_BRANCHES:=main master develop trunk}"
: "${PUBLISH_CRED_VARS:=}"

phase=${1:-}; shift || true
unattended=false; task=""
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage ;;
    --unattended) unattended=true; shift ;;
    --task) task="${2:-}"; shift 2 ;;
    *) echo "guard.sh: unknown flag $1" >&2; exit 2 ;;
  esac
done
case "$phase" in start|implement|commit|harness|publish) ;; -h|--help) usage ;;
  *) echo "SETUP ERROR: phase must be start|implement|commit|harness|publish" >&2; exit 2 ;; esac

st=$("$state" preflight "$task" 2>/dev/null)
field() { printf '%s\n' "$st" | awk -v k="$1:" '$1==k{print $2}'; }
branch=$(field BRANCH); dirty=$(field DIRTY); commits=$(field COMMITS)
verify=$(field VERIFY_OK); review=$(field REVIEW_OK); harness=$(field HARNESS_OK)
questions=$(field QUESTIONS); changed=$(field CHANGED); manifest=$(field MANIFEST)

blocks=0; warns=0
block() { echo "BLOCK $((++blocks)): $1"; }
warn()  { echo "WARN $((++warns)): $1"; }

# Every phase after start. `start` runs at preflight, BEFORE the branch step, on the trunk by
# definition — blocking it there stopped every run at step 0.
if [ "$phase" != start ]; then
  for p in $PROTECTED_BRANCHES; do
    [ "$branch" = "$p" ] && block "on protected branch '$branch' — create a task branch first"
  done
fi

case "$phase" in
  start|implement)
    # Only CODE dirt counts (manifest non-empty): the flow's own knowledge edits — the ticket moved
    # to in-progress at step 2 — are excluded from the manifest for exactly this reason.
    if [ "$dirty" = yes ] && [ "$manifest" != empty ] && [ "$verify" != valid ]; then
      if $unattended; then
        block "dirty tree with no valid receipt, and nobody is watching — never stash and pop unattended. Commit, discard, or run attended."
      else
        warn "dirty tree with no valid receipt — those edits will ride into this task's change set"
      fi
    fi
    ;;

  commit)
    # An empty diff is a FAILURE, not a success: it means the change targeted the wrong
    # surface. A no-op that reports green is the most expensive kind of green.
    [ "${changed:-0}" -eq 0 ] && block "nothing changed — a no-op is not a completed task"
    [ "$verify" = absent ] && block "no verify receipt — run the check chain before committing"
    [ "$verify" = stale ] && block "verify receipt is stale — the tree changed after the checks passed (a formatter that rewrites files does this routinely). Re-run the chain."
    if [ -n "${UNREGISTERED_CHECK_CMD:-}" ]; then
      if ! out=$(eval "$UNREGISTERED_CHECK_CMD" 2>&1); then
        block "unregistered source files — they do not compile into the target and nothing says so: $(printf '%s' "$out" | tail -1)"
      fi
    fi
    ;;

  harness)
    [ "$dirty" = yes ] && block "tree must be clean before capturing findings"
    [ "${commits:-0}" -eq 0 ] && block "no commits on this branch — nothing to capture findings about"
    [ "$verify" != valid ] && block "verify receipt is $verify"
    [ "$review" != valid ] && warn "review receipt is $review — findings from review are material worth capturing"
    ;;

  publish)
    # THE load-bearing check. One hash comparison closes every route to a green-looking
    # publish over an unverified tree: a formatter rewriting files after the build, a
    # revision round editing code after the checks passed, and a resumed run mistaking a
    # dirty tree for a verified one.
    [ "$verify" != valid ] && block "verify receipt is $verify — this tree was never verified as it now stands"
    [ "$dirty" = yes ] && block "dirty tree — commit or discard before publishing"
    [ "${commits:-0}" -eq 0 ] && block "no commits to publish"
    [ "$questions" = present ] && block "the run stopped with open questions — answer them before publishing (QUESTIONS: in state.sh preflight names the file)"
    # A missing findings receipt is a WARNING on purpose: blocking here would make the
    # gate's own 'skip this step' option impossible.
    [ "$harness" != valid ] && warn "findings not captured — what this run learned will be lost"
    # The pre-PR gate is the one rule publish.sh and the PreToolUse hook share, so the three can never
    # disagree. It is also what makes the review REQUIRED: until it existed a missing review was
    # only the warning at the harness phase, and a task could publish without ever being reviewed.
    gate="$root/scripts/agent/pr_gate.sh"
    if [ ! -x "$gate" ]; then
      block "pr gate missing (scripts/agent/pr_gate.sh) — publishing is refused without it"
    else
      gate_out=$("$gate" 2>&1); gate_rc=$?
      gate_verdict=$(printf '%s\n' "$gate_out" | grep '^VERDICT: ' | tail -1)
      case "$gate_rc" in
        0) ;;
        1) block "pr gate: ${gate_verdict#VERDICT: }" ;;
        *) block "pr gate could not run: ${gate_verdict:+${gate_verdict#VERDICT: }}${gate_verdict:-$(printf '%s' "$gate_out" | tail -1)}" ;;
      esac
    fi
    for v in $PUBLISH_CRED_VARS; do
      # Presence only. Never read, print or log the value.
      [ -z "${!v:-}" ] && block "$v is not set — publishing needs it"
    done
    ;;
esac

echo
if [ "$blocks" -gt 0 ]; then
  echo "VERDICT: BLOCK ($blocks block(s), $warns warning(s)) — fix the cause, not the state"
  exit 1
fi
echo "VERDICT: PASS ($warns warning(s))"
exit 0
