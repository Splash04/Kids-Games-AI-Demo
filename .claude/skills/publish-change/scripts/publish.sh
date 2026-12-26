#!/usr/bin/env bash
# publish.sh — push the task branch and open (or find) its pull request. Never forces anything.
#
# Usage: publish.sh --key KG-NNN --work-dir DIR [--report-file F] [--base main] [--dry-run]
#
# THE LADDER, first that works wins — each rung is labelled in METHOD: so a fallback is visible:
#   gh          `gh pr create` (or the branch's OPEN PR from `gh pr view`) — needs `gh auth status` ok
#   rest        POST /repos/<o>/<r>/pulls with GH_TOKEN (presence-checked only, never printed)
#   compare-url the branch is pushed and a human opens the PR from the printed link
#
# Refuses (exit 1, nothing pushed): a protected branch, a dirty tree, no commits ahead of the
# base, no `origin` remote, and any answer but READY from scripts/agent/pr_gate.sh (the checks this
# change owes, left fresh, and a recorded review — its NEXT: lines are forwarded) or a missing gate.
# The gate is the one rule guard.sh and the PreToolUse hook share. The PR title is the branch's
# first commit subject — words this flow wrote — and the body is the report file, the gate's
# "Checks run before this PR" block and the commit list. Task text never goes outward: fetched
# sources can carry live credentials.
#
# On success writes <work-dir>/published (the URL) — state.sh reads it as RESUME_AT: done, so a
# resumed run never publishes twice.
#
# Output: KEY/BRANCH/PUSHED/METHOD/PUBLISHED lines, then VERDICT: PUBLISHED | PUSHED, NO PR (<why>)
#         | REFUSED (<why>) | DRY RUN | SETUP ERROR
# Exit: 0 published or pushed · 1 refused / push failed · 2 setup error
set -uo pipefail
usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0; }

root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR (not a git repository)"; exit 2; }
cd "$root" || exit 2
[ -f scripts/agent/project.conf ] && . scripts/agent/project.conf
key=""; work=""; report=""; base="${BASE_BRANCH:-main}"; dry=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage ;;
    --key) key="${2:-}"; shift 2 ;;
    --work-dir) work="${2:-}"; shift 2 ;;
    --report-file) report="${2:-}"; shift 2 ;;
    --base) base="${2:-}"; shift 2 ;;
    --dry-run) dry=1; shift ;;
    *) echo "VERDICT: SETUP ERROR (unknown argument $1)"; exit 2 ;;
  esac
done
[ -n "$key" ] && [ -n "$work" ] || { echo "VERDICT: SETUP ERROR (--key and --work-dir are required)"; exit 2; }

refuse() { echo "KEY:        $key"; echo "VERDICT: REFUSED ($1)"; exit 1; }
branch=$(git symbolic-ref --short HEAD 2>/dev/null) || refuse "detached HEAD"
for p in ${PROTECTED_BRANCHES:-main master develop trunk} "$base"; do
  [ "$branch" = "$p" ] && refuse "on protected branch '$branch'"
done
[ -z "$(git status --porcelain)" ] || refuse "dirty tree — commit or discard first"
url=$(git remote get-url origin 2>/dev/null) || refuse "no 'origin' remote — nothing to publish to"
git fetch -q origin "$base" 2>/dev/null || true
base_ref="origin/$base"; git rev-parse -q --verify "$base_ref" >/dev/null || base_ref="$base"
ahead=$(git rev-list --count "$base_ref"..HEAD 2>/dev/null || echo 0)
[ "${ahead:-0}" -gt 0 ] || refuse "no commits ahead of $base_ref"

slug=$(printf '%s' "$url" | sed -E 's#^(git@|ssh://git@|https://)([^/:]+)[:/]##; s#\.git$##')
host=$(printf '%s' "$url" | sed -E 's#^(git@|ssh://git@|https://)([^/:]+).*#\2#')

# The same gate guard.sh publish and the PreToolUse hook run, so the three never disagree. Run here
# too because a script file is invisible to the hook, and it runs under --dry-run so a dry run never
# promises a publish the real run would refuse.
gate="$root/scripts/agent/pr_gate.sh"
[ -x "$gate" ] || refuse "pr gate missing (scripts/agent/pr_gate.sh)"
gate_out=$("$gate" --print-summary 2>&1); gate_rc=$?
if [ "$gate_rc" -ne 0 ]; then
  printf '%s\n' "$gate_out" | grep '^NEXT: '
  gate_verdict=$(printf '%s\n' "$gate_out" | grep '^VERDICT: ' | tail -1)
  [ -n "$gate_verdict" ] || gate_verdict="VERDICT: could not run: $(printf '%s' "$gate_out" | tail -1)"
  refuse "pr gate: $(printf '%s' "$gate_verdict" | sed 's/^VERDICT: //; s/^PR BLOCKED (\(.*\))$/\1/')"
fi
# Everything after the verdict line is the summary block.
gate_summary=$(printf '%s\n' "$gate_out" | awk 'f{print} /^VERDICT: /{f=1}')

title=$(git log --reverse --format=%s "$base_ref"..HEAD | head -1)
body_file="$work/pr-body.md"
mkdir -p "$work"
{
  [ -n "$report" ] && [ -f "$report" ] && { echo '```'; cat "$report"; echo '```'; echo; }
  [ -n "$gate_summary" ] && { printf '%s\n' "$gate_summary"; echo; }
  echo "## Commits"; echo
  git log --reverse --format='- %s' "$base_ref"..HEAD
  echo; echo "Opened by the kids-games-task flow."
} > "$body_file"

echo "KEY:        $key"
echo "BRANCH:     $branch ($ahead commit(s) ahead of $base_ref)"
if [ "$dry" -eq 1 ]; then
  echo "WOULD PUSH: origin $branch"; echo "TITLE:      $title"
  echo "VERDICT: DRY RUN (nothing pushed)"; exit 0
fi

# Never --force: a rejected push means someone else pushed this branch, which a human resolves.
if ! git push -u origin "$branch" >"$work/push.log" 2>&1; then
  echo "PUSHED:     no"
  echo "VERDICT: REFUSED (push failed — $(tail -1 "$work/push.log"))"
  exit 1
fi
echo "PUSHED:     yes"

pr="" method="" why=""
if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1; then
  # Only an OPEN PR is this run's PR: `gh pr view <branch>` also returns one already merged or
  # closed, and a branch reused after its PR merged (a ticket closed later) needs a new one.
  pr=$(gh pr view "$branch" --json url,state -q 'select(.state == "OPEN") | .url' 2>/dev/null || true)
  [ -z "$pr" ] && pr=$(gh pr create --base "$base" --head "$branch" --title "$title" --body-file "$body_file" 2>"$work/gh.err" | tail -1)
  [ -n "$pr" ] && method="gh" || why="gh: $(tail -1 "$work/gh.err" 2>/dev/null)"
else
  why="gh missing or not logged in"
fi
if [ -z "$pr" ] && [ -n "${GH_TOKEN:-}" ] && [ "$host" = github.com ]; then
  payload=$(python3 -c 'import json,sys; print(json.dumps({"title":sys.argv[1],"head":sys.argv[2],"base":sys.argv[3],"body":open(sys.argv[4]).read()}))' \
            "$title" "$branch" "$base" "$body_file")
  # The token travels in a header read from stdin-free curl config, never on argv or in a log.
  pr=$(printf 'header = "Authorization: Bearer %s"\n' "$GH_TOKEN" | curl -sf -K - -X POST \
         -H "Accept: application/vnd.github+json" "https://api.github.com/repos/$slug/pulls" -d "$payload" \
       | python3 -c 'import json,sys; print(json.load(sys.stdin).get("html_url",""))' 2>/dev/null || true)
  [ -n "$pr" ] && method="rest" || why="$why; rest: request failed"
fi
if [ -z "$pr" ]; then
  link="https://$host/$slug/compare/$base...$branch?expand=1"
  echo "$link" > "$work/published"
  echo "METHOD:     compare-url"
  echo "PUBLISHED:  $link"
  echo "VERDICT: PUSHED, NO PR (${why#; } — open it from the link)"
  exit 0
fi
echo "$pr" > "$work/published"
echo "METHOD:     $method"
echo "PUBLISHED:  $pr"
echo "VERDICT: PUBLISHED ($pr)"
