#!/usr/bin/env python3
"""PreToolUse hook (Bash): the build, commit and push rules of AGENTS.md, held by code instead of prose.

  xcodebuild <action>      deny   -> scripts/agent/run_check.sh build|test (a raw build prints its whole
                                     log into the conversation and skips the shared simulator and cache).
                                     Only while run_check.sh is installed: with no adapter there is
                                     nothing better to point at, so the rule stays silent.
  git commit               deny   -> scripts/agent/commit_precheck.sh --commit "<subject>" (the gates)
                           allow     the merge commit made while a merge is in progress
  git commit --amend / --no-verify, git push --force     deny, always
  git push                 ask    -> pushing needs the developer's own yes, separate from the merge's

Why a hook: a skill is advice. A rule written in AGENTS.md and in several skills still depends on every
model, on every run, choosing to follow it.

Design rules worth keeping if you edit this:
  * SAY WHAT TO DO INSTEAD. The reason is shown to the agent; a bare "denied" gets the same command
    retried three other ways.
  * A MENTION IS NOT A CALL. `grep xcodebuild`, `echo "git commit"`, a heredoc that writes a script and
    `git log --grep push` are ordinary work. Only the command word of a shell segment is judged.
  * READ-ONLY xcodebuild STAYS OPEN: -version, -showsdks, -list, -showBuildSettings, -showdestinations, -help.
  * It guards against habit, not intent. A command built at run time (`$tool build`, `sh -c "$x"`) is not
    seen; the commit gate and the review catch what reaches a diff.

The harness's own scripts call xcodebuild and git commit themselves; that never passes through this hook,
which sees only the command line the agent wrote.

Exit 0 always: the decision travels in the JSON, not in the status.
"""
import json
import os
import re
import shlex
import subprocess
import sys
from pathlib import Path

# The project root is two levels above .claude/hooks/. The build rule needs the adapter it points at.
ROOT = Path(os.environ.get("CLAUDE_PROJECT_DIR") or Path(__file__).resolve().parents[2])
BUILD_ADAPTER = ROOT / "scripts/agent" / "run_check.sh"
XCODE_READ_ONLY = {"-version", "-showsdks", "-list", "-showBuildSettings", "-showdestinations", "-help",
                   "-usage", "-checkFirstLaunchStatus", "-find", "-license"}
# Options of a wrapper word that take a value, so `nice -n 10 git commit` and `env -u X git commit` still
# reach the command word. Any other leading option of a wrapper is a flag (`env -i`, `sudo -E`).
WRAPPER_VALUE_OPTIONS = {"env": {"-u", "-C", "-S", "--unset", "--chdir", "--split-string"},
                         "nice": {"-n", "--adjustment"}, "sudo": {"-u", "-g", "-C", "-h", "-p", "-U", "-r", "-t", "-T"},
                         "time": {"-f", "-o"}, "xcrun": {"-sdk", "--sdk", "-toolchain", "--toolchain"}}
XCODE_ACTIONS = {"build", "test", "build-for-testing", "test-without-building", "archive", "clean", "analyze",
                 "install", "installsrc", "docbuild"}
PREFIXES = {"env", "time", "nice", "command", "exec", "xcrun", "caffeinate", "nohup", "sudo",
            # shell keywords that sit in front of the command word: `if true; then git commit …; fi`
            "if", "then", "else", "elif", "do", "while", "until", "!", "{"}
HEREDOC_RE = re.compile(r"<<-?\s*(['\"]?)([A-Za-z_][A-Za-z0-9_]*)\1.*?^\s*\2\s*$", re.S | re.M)
SPLIT_RE = re.compile(r"\|\||&&|[;|&\n]|\$\(|`|\(")


def segments(command):
    """The words of each simple command in the line, heredoc bodies and quoted text left out of the split."""
    command = HEREDOC_RE.sub(" ", command)
    # Blank out quoted strings before splitting on operators, so `echo "a; git commit"` stays one segment.
    masked = re.sub(r"'[^']*'|\"(?:\\.|[^\"\\])*\"", lambda m: "Q" * len(m.group(0)), command)
    out, start = [], 0
    for m in SPLIT_RE.finditer(masked):
        out.append(command[start:m.start()])
        start = m.end()
    out.append(command[start:])
    for text in out:
        try:
            words = shlex.split(text, comments=True)
        except ValueError:
            words = text.split()
        # drop leading VAR=value assignments and wrappers such as `env`, `time`, `xcrun`
        while words and (re.match(r"^[A-Za-z_][A-Za-z0-9_]*=", words[0]) or os.path.basename(words[0]) in PREFIXES):
            wrapper = os.path.basename(words[0])
            words = words[1:]
            takes_value = WRAPPER_VALUE_OPTIONS.get(wrapper, set())
            while words and words[0].startswith("-") and words[0] != "--":
                words = words[2:] if words[0] in takes_value else words[1:]
            if words and words[0] == "--":
                words = words[1:]
        if words:
            yield words


def git_subcommand(words):
    """('commit', its arguments, where it runs) for `git [-C dir] [-c k=v] commit …`; (None, [], None) when it
    is not git. "Where" is the -C folders in order, or None when --git-dir/--work-tree point somewhere this
    hook does not follow."""
    if os.path.basename(words[0]) != "git":
        return None, [], None
    i, dirs = 1, []
    while i < len(words) and words[i].startswith("-"):
        if words[i] == "-C" and i + 1 < len(words) and dirs is not None:
            dirs.append(words[i + 1])
        elif words[i].startswith(("--git-dir", "--work-tree")):
            dirs = None
        i += 2 if words[i] in ("-C", "-c", "--git-dir", "--work-tree", "--namespace") else 1
    return (words[i], words[i + 1:], dirs) if i < len(words) else (None, [], None)


def merge_in_progress(cwd):
    try:
        r = subprocess.run(["git", "rev-parse", "--git-path", "MERGE_HEAD"], cwd=cwd or None,
                           capture_output=True, text=True, timeout=5)
        path = r.stdout.strip()
        return r.returncode == 0 and bool(path) and os.path.exists(os.path.join(cwd or ".", path))
    except (OSError, subprocess.SubprocessError):
        return False


def decide(payload):
    if payload.get("tool_name") != "Bash":
        return None
    command = (payload.get("tool_input") or {}).get("command", "") or ""
    verdict = None
    for words in segments(command):
        name = os.path.basename(words[0])
        if name == "xcodebuild" and BUILD_ADAPTER.is_file():
            # a query flag does not make a build read-only: `xcodebuild build -showBuildSettings` still builds
            if any(w in XCODE_ACTIONS for w in words[1:]) or not any(w in XCODE_READ_ONLY for w in words[1:]):
                return ("deny", "Do not call xcodebuild directly: its full log lands in the conversation and it "
                                "skips the shared simulator and build cache. Run `scripts/agent/run_check.sh build` "
                                "(or `test`); read a saved log with `--details --only errors`. Read-only queries "
                                "(-version, -list, -showBuildSettings) are fine.")
            continue
        sub, args, dirs = git_subcommand(words)
        if sub == "commit":
            # a short-flag cluster hides it too: `-nm x` is -n -m x. Only flags that take no value may
            # stand before the n, so an attached value (`-mfun`, `-nm"Merge x"`) is read as git reads it.
            if ("--amend" in args or "--no-verify" in args
                    or any(re.match(r"^-[aeiopqsvz]*n", a) for a in args)):
                return ("deny", "`git commit --amend` and `--no-verify` are never used here: a fix is a new commit "
                                "through `scripts/agent/commit_precheck.sh --commit \"<subject>\"`.")
            # the merge must be in progress in the repository this commit runs in, not merely in the cwd
            where = None if dirs is None else os.path.join(payload.get("cwd") or ".", *dirs)
            if where is not None and merge_in_progress(where):
                continue  # the merge commit of the task flow's merge step
            return ("deny", "Commit only through `scripts/agent/commit_precheck.sh --commit \"<subject>\"` after "
                            "staging the files yourself: it runs the branch, secret and harness gates."
                            " A plain `git commit` skips them. (The one exception is the merge commit while "
                            "a merge is in progress.)")
        if sub == "push":
            if any(a in ("--force", "-f", "--force-with-lease", "--mirror") or a.startswith("--force-with-lease=")
                   or (a.startswith("+") and len(a) > 1)
                   or re.match(r"^-[46dnquv]*f", a) for a in args):  # `-fu` is -f -u, `-f4` is -f -4
                return ("deny", "Never force-push. If the remote moved: `git fetch origin`, merge it into the base "
                                "with --no-ff, test the result, then ask for the push again.")
            verdict = ("ask", "A push publishes the branch. It needs the developer's own yes to the push, separate "
                              "from the approval to merge.")
    return verdict


def main():
    try:
        payload = json.loads(sys.stdin.read())
    except (json.JSONDecodeError, ValueError):
        emit("ask", "The wrapper hook could not parse its input, so it cannot tell whether this command builds, "
                    "commits or pushes. Approve only if you know it does not.")
        return
    verdict = decide(payload)
    if verdict is not None:
        emit(*verdict)


def emit(decision, reason):
    json.dump({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": decision,
        "permissionDecisionReason": reason,
    }}, sys.stdout)
    sys.stdout.write("\n")


if __name__ == "__main__":
    main()
    sys.exit(0)
