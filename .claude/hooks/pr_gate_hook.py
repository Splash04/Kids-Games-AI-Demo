#!/usr/bin/env python3
"""PreToolUse hook: refuse to open a pull request until the pre-PR gate says READY.

Registered for Bash. Reads the hook payload on stdin and answers with a PreToolUse permission
decision on stdout. When the command is one of the routes that opens a PR, it runs
scripts/agent/pr_gate.sh (fresh checks for the change, a review on record) and passes its answer on:
READY says nothing, so the normal permission flow runs; BLOCKED denies with the gate's verdict and
its NEXT: lines, which is the fix, in order.

Routes recognised (a regex over the command text, so a command that matches none costs nothing):
  - `gh pr create` / `gh pr new`, `hub pull-request`
  - `gh api` that writes to a `.../pulls` collection (POST, or a field flag, which makes gh POST)
  - `gh api graphql` and `curl` to api.github.com with a `createPullRequest` mutation, or a POST
    to a `.../pulls` collection
  - a write call whose URL is built from `$...` or a backtick and mentions `pull`, or a GraphQL call
    whose body comes from a file or a shell expansion and does not visibly start as a read
    (`query …` / `{ … }`): cannot be read statically, so it asks

Design rules worth keeping if you edit this:
  * UNCERTAINTY ASKS, IT DOES NOT ALLOW. Unparseable input, or a command that may open a PR
    through a URL the hook cannot read, asks a human.
  * A GATE THAT CANNOT ANSWER DENIES. A missing gate script, a crash, a timeout or an answer that is
    neither READY nor BLOCKED all mean the PR must not open: a gate that fails open is not a gate.
  * THE DECISION VOCABULARY IS CLOSED: allow / deny / ask / defer. Anything else is a hook
    *error*, and a hook error is non-blocking. This hook only ever answers deny or ask, or nothing.
  * READY IS SILENCE, NOT `allow`. Answering allow would override the user's own deny rules.
  * The reason string is shown to the agent and names the fix, or the model retries the call three
    different ways: open PRs through publish-change, which runs the same gate.

Limits, stated so nobody mistakes this for a sandbox:
  * It reads command TEXT, it does not parse shell. `echo gh pr create` and a commit message that
    quotes the command match too; that false positive is accepted (it costs one gate run).
  * A PR opened from inside a script file the command runs is invisible here. That is why
    publish.sh runs the gate itself.
  * `cd other && gh pr create` gates the payload's `cwd`, not `other`.
  * The maintainer's own terminal is deliberately not gated: this guards agent tool calls.

Environment: KG_PR_GATE overrides the gate path (tests, harness_lint); KG_PR_GATE_TIMEOUT is the gate's
timeout in seconds (default 100, under the 120 s the hook is registered with).
Exit 0 always: the decision travels in the JSON, not in the status.
"""
import json
import os
import re
import signal
import subprocess
import sys

GATE_REL = "scripts/agent/pr_gate.sh"
DEFAULT_TIMEOUT_S = 100

PR_CREATE_RE = re.compile(r"\bgh\s+pr\s+(create|new)\b")
HUB_RE = re.compile(r"\bhub\s+pull-request\b")
GH_API_RE = re.compile(r"\bgh\s+api\b")
CURL_RE = re.compile(r"\bcurl\b")
GITHUB_API_RE = re.compile(r"api\.github\.com")
MUTATION_RE = re.compile(r"createPullRequest")
# A pulls COLLECTION: the path ends in /pulls. `/pulls/23/comments` is a pull's sub-resource.
PULLS_RE = re.compile(r"/pulls(?=$|[\s'\"?])")
# `-X POST`, `-XPOST`, `--method POST`, `--method=POST` (gh), `--request POST` (curl).
GH_POST_RE = re.compile(r"(?<!\S)(?:-X\s*|--method[=\s]\s*)['\"]?POST\b", re.I)
GH_GET_RE = re.compile(r"(?<!\S)(?:-X\s*|--method[=\s]\s*)['\"]?GET\b", re.I)
CURL_POST_RE = re.compile(r"(?<!\S)(?:-X\s*|--request[=\s]\s*)['\"]?POST\b", re.I)
# gh api sends a POST as soon as it has fields, so a field flag is a write.
GH_FIELD_RE = re.compile(r"(?<!\S)(?:-[A-Za-z]*[fF]|--(?:field|raw-field|input)\b)")
CURL_DATA_RE = re.compile(r"(?<!\S)(?:-[A-Za-z]*[dF]|--(?:data\S*|json|form\S*)(?=[\s=]|$))")
DYNAMIC_RE = re.compile(r"[$`]")
# A request body read from a file (`--input f`, `-F query=@f`, curl `-d @f`): the hook cannot see a
# mutation inside it.
GRAPHQL_RE = re.compile(r"\bgraphql\b")
FILE_BODY_RE = re.compile(r"(?<!\S)--input\b|=@|(?<!\S)-[A-Za-z]*d\s*@|--data[\w-]*[=\s]\s*@")
# A visible read operation: `query='query …'` / `query="{ …"` (gh) or `"query": "query …"` (JSON).
# GraphQL variables are written `$name`, so a read query with variables must not count as dynamic.
READ_OP_RE = re.compile(r"""query=['"]\s*(?:query\b|\{)|"query"\s*:\s*\\?"\s*(?:query\b|\{)""")
# Shell separators. Each command is judged on its own, so a GET in one cannot excuse a POST in
# another. A separator inside quotes splits too; that only ever makes a segment shorter, and the
# write test of the segment holding `gh api` still sees its own flags.
SEGMENT_RE = re.compile(r"\|\||&&|[;|&\n]")


def writes_gh(cmd):
    return not GH_GET_RE.search(cmd) and bool(GH_POST_RE.search(cmd) or GH_FIELD_RE.search(cmd))


def writes_curl(cmd):
    return bool(CURL_POST_RE.search(cmd) or CURL_DATA_RE.search(cmd))


def classify(cmd):
    """'pr' when the command opens a PR, 'maybe' when it might, None otherwise."""
    if PR_CREATE_RE.search(cmd) or HUB_RE.search(cmd):
        return "pr"
    gh_api = bool(GH_API_RE.search(cmd))
    curl_api = bool(CURL_RE.search(cmd) and GITHUB_API_RE.search(cmd))
    if not (gh_api or curl_api):
        return None
    if MUTATION_RE.search(cmd):
        return "pr"
    for seg in SEGMENT_RE.split(cmd):
        if not PULLS_RE.search(seg):
            continue
        if GH_API_RE.search(seg) and writes_gh(seg):
            return "pr"
        if CURL_RE.search(seg) and GITHUB_API_RE.search(seg) and writes_curl(seg):
            return "pr"
    # A GraphQL call whose body is a file or a shell expansion: the mutation, if any, is out of
    # sight — unless the visible text already shows the operation is a read (`query …` or `{ … }`).
    if GRAPHQL_RE.search(cmd) and (FILE_BODY_RE.search(cmd) or DYNAMIC_RE.search(cmd)) \
            and not READ_OP_RE.search(cmd):
        return "maybe"
    # A write to a URL the regexes cannot read: a variable or a command substitution that talks
    # about pulls. Not provably a PR, not provably safe.
    writing = writes_gh(cmd) if gh_api else writes_curl(cmd)
    if writing and DYNAMIC_RE.search(cmd) and "pull" in cmd.lower():
        return "maybe"
    return None


def gate_path():
    explicit = os.environ.get("KG_PR_GATE")
    if explicit:
        return explicit
    project = os.environ.get("CLAUDE_PROJECT_DIR")
    if project:
        return os.path.join(project, GATE_REL)
    return os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), GATE_REL)


def work_dir(payload):
    for cand in (payload.get("cwd"), os.environ.get("CLAUDE_PROJECT_DIR")):
        if isinstance(cand, str) and os.path.isdir(cand):
            return cand
    return os.getcwd()


def timeout_s():
    try:
        value = float(os.environ.get("KG_PR_GATE_TIMEOUT", DEFAULT_TIMEOUT_S))
    except ValueError:
        return DEFAULT_TIMEOUT_S
    return value if value > 0 else DEFAULT_TIMEOUT_S


def run_gate(gate, cwd):
    """(exit status, stdout), or (None, why it could not run)."""
    limit = timeout_s()
    try:
        # Own process group, so a timeout also kills what the gate started: a surviving child
        # would keep the output pipe open and the hook would wait for it.
        proc = subprocess.Popen(["bash", gate], cwd=cwd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL, text=True, errors="replace",
                                start_new_session=True)
    except OSError as e:
        return None, f"could not start: {e}"
    try:
        out, _ = proc.communicate(timeout=limit)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
        proc.communicate()
        return None, f"timed out after {limit:g}s"
    return proc.returncode, out


def decide(payload):
    if payload.get("tool_name") != "Bash":
        return None
    cmd = payload["tool_input"].get("command")
    if not isinstance(cmd, str):
        return None
    kind = classify(cmd)
    if kind is None:
        return None
    if kind == "maybe":
        return ("ask",
                "This command writes to the GitHub API through a URL the pre-PR gate hook cannot read, "
                "and it mentions pulls: cannot tell whether it opens a pull request. Approve only if it "
                "does not; to open a PR, run it through publish-change (it runs the pre-PR gate).")

    gate = gate_path()
    if not os.path.isfile(gate):
        return ("deny",
                f"the pre-PR gate is missing ({gate}); a PR cannot be opened without it. Restore it, "
                "then open the PR through publish-change.")
    status, out = run_gate(gate, work_dir(payload))
    if status is None:
        return ("deny",
                f"the pre-PR gate could not run ({out}); a PR cannot be opened without its answer. "
                "Run scripts/agent/pr_gate.sh yourself and fix what it reports.")
    lines = out.splitlines()
    verdicts = [ln.strip() for ln in lines if ln.startswith("VERDICT:")]
    nexts = [ln[len("NEXT:"):].strip() for ln in lines if ln.startswith("NEXT:")]
    if status == 0:
        if any(v == "VERDICT: PR READY" for v in verdicts):
            return None
        return ("deny",
                "the pre-PR gate exited 0 without `VERDICT: PR READY`, so its answer cannot be trusted. "
                "Run scripts/agent/pr_gate.sh and fix what it reports.")
    if status == 1:
        verdict = verdicts[-1] if verdicts else "VERDICT: PR BLOCKED"
        fix = f" Fix, in order: {' · '.join(nexts)}." if nexts else ""
        return ("deny",
                f"pull request refused by the pre-PR gate: {verdict}.{fix} "
                "Open PRs through publish-change (it runs the same gate).")
    return ("deny",
            f"the pre-PR gate could not run (it exited {status}); a PR cannot be opened without its "
            "answer. Run scripts/agent/pr_gate.sh yourself and fix what it reports.")


def main():
    raw = sys.stdin.read()
    try:
        payload = json.loads(raw)
    except (json.JSONDecodeError, ValueError):
        payload = None
    if not isinstance(payload, dict) or not isinstance(payload.get("tool_input", {}), dict):
        # Cannot tell what is being asked. Ask the human — do not wave it through.
        emit("ask", "The pre-PR gate hook could not parse its input, so it cannot tell whether "
                    "this call opens a pull request. Approve only if it does not.")
        return
    payload.setdefault("tool_input", {})

    try:
        verdict = decide(payload)
    except Exception as e:  # a crash here would be a non-blocking hook error: ask instead
        verdict = ("ask", f"The pre-PR gate hook failed ({type(e).__name__}: {e}), so it cannot tell "
                          "whether this call opens a pull request. Approve only if it does not.")
    if verdict is None:
        # No opinion: say nothing and let the normal permission flow run.
        return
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
