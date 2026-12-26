#!/usr/bin/env bash
# start_branch.sh — create (or return to) the task branch <type>/<KEY>-<slug> off the fresh base.
#
# Usage: start_branch.sh --key KG-NNN --type fix|feature|enh|chore|docs --slug two-to-four-words
#                        [--base main] [--unattended]
#
# Deterministic on purpose: the name, the base and the dirty-tree rule are rules, not judgement.
#
#   name      <type>/<KEY>-<slug>, slug lowercase-kebab, at most 4 words. No other task text — a
#             branch name is public and permanent, and fetched task text can carry credentials.
#   base      origin/<base> after a fetch, never a stale local trunk; local <base> only when the
#             checkout has no remote (said so in BASE:).
#   existing  a branch for this KEY already exists → switch to it (a resumed run), never a second one.
#   dirty     uncommitted edits ride along only when the new branch starts at the current HEAD
#             (git carries them; nothing is stashed). Otherwise, and always under --unattended,
#             refuse — stashing someone's work without a human watching is data-loss-adjacent.
#
# Output: KEY/BRANCH/BASE/CREATED lines, then VERDICT: BRANCH READY | REFUSED (<why>) | SETUP ERROR
# Exit: 0 ready · 1 refused · 2 setup error
set -uo pipefail
usage() { grep '^#' "$0" | sed '1d; s/^# \{0,1\}//'; exit 0; }
root=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "VERDICT: SETUP ERROR (not a git repository)"; exit 2; }
cd "$root" || exit 2
[ -f scripts/agent/project.conf ] && . scripts/agent/project.conf
key=""; type=""; slug=""; base="${BASE_BRANCH:-main}"; unattended=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) usage ;;
    --key) key="${2:-}"; shift 2 ;; --type) type="${2:-}"; shift 2 ;; --slug) slug="${2:-}"; shift 2 ;;
    --base) base="${2:-}"; shift 2 ;; --unattended) unattended=1; shift ;;
    *) echo "VERDICT: SETUP ERROR (unknown argument $1)"; exit 2 ;;
  esac
done
refuse() { echo "KEY:     ${key:-none}"; echo "VERDICT: REFUSED ($1)"; exit 1; }
[[ "$key" =~ ^KG-[0-9]{3,}$ ]] || refuse "the key must be KG-NNN — never invented; got '${key}'"
case "$type" in fix|feature|enh|chore|docs) ;; *) refuse "type must be fix|feature|enh|chore|docs, got '$type'" ;; esac
[[ "$slug" =~ ^[a-z0-9]+(-[a-z0-9]+){0,3}$ ]] || refuse "slug must be 1-4 lowercase kebab words, got '$slug'"
name="$type/$key-$slug"
w=scripts/agent/git_write.sh; [ -x "$w" ] || w="git"

existing=$(git branch --list "*/$key-*" --format='%(refname:short)' | head -1)
current=$(git symbolic-ref --short HEAD 2>/dev/null || echo detached)
dirty=$([ -n "$(git status --porcelain)" ] && echo yes || echo no)

if [ -n "$existing" ]; then
  if [ "$current" != "$existing" ]; then
    [ "$dirty" = yes ] && refuse "a branch for $key exists ($existing) but the tree is dirty — commit or discard first"
    git switch -q "$existing" || refuse "could not switch to $existing"
  fi
  echo "KEY:     $key"; echo "BRANCH:  $existing"; echo "BASE:    (existing branch)"; echo "CREATED: already-existed"
  echo "VERDICT: BRANCH READY ($existing — resumed, not recreated)"; exit 0
fi

if git remote get-url origin >/dev/null 2>&1; then
  git fetch -q origin "$base" 2>/dev/null || refuse "fetch of origin/$base failed — a stale base would mis-attribute commits"
  base_ref="origin/$base"
else
  base_ref="$base"
fi
git rev-parse -q --verify "$base_ref" >/dev/null || refuse "no base $base_ref"
if [ "$dirty" = yes ]; then
  [ "$unattended" -eq 1 ] && refuse "dirty tree under --unattended — never carried or stashed without a human"
  [ "$(git rev-parse HEAD)" = "$(git rev-parse "$base_ref")" ] \
    || refuse "dirty tree and HEAD is not $base_ref — the edits would need a stash; do that yourself"
fi
"$w" checkout -b "$name" "$base_ref" >/dev/null 2>&1 || refuse "could not create $name from $base_ref"
echo "KEY:     $key"; echo "BRANCH:  $name"; echo "BASE:    $base_ref$([ "$base_ref" = "$base" ] && echo ' (no remote — local trunk)')"
echo "CREATED: yes$([ "$dirty" = yes ] && echo ' (uncommitted edits carried over)')"
echo "VERDICT: BRANCH READY ($name)"
