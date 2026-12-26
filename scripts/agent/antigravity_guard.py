#!/usr/bin/env python3
# DEMO: simplified. The production version also enforces symlink realpath walking, wrapper checks, and full PR-gate delegation.
"""antigravity_guard.py — simplified Antigravity PreToolUse hook adapter.

Reads a PreToolUse JSON payload on stdin and denies access to secret files or
self-edits of guardrail configs; asks before outbound egress or `gh pr comment`.
Exit 0 always: decision travels in stdout JSON.
"""
import json
import re
import sys

SECRET_RE = re.compile(
    r"(^|/)(\.env($|\.)|.*\.local\.xcconfig$|.*\.(p8|pem|key|p12)$)", re.I
)
GUARDRAIL_EDIT_RE = re.compile(
    r"(\.claude/settings\.json|\.claude/hooks/|\.agents/hooks\.json|"
    r"scripts/agent/antigravity_guard\.py|scripts/agent/secret_scan\.sh)"
)
ASK_CMD_RE = re.compile(r"\b(curl|wget)\b|\bgh\s+pr\s+comment\b")
EDIT_TOOLS = {"write_file", "edit_file", "write_to_file", "replace_file_content", "multi_replace_file_content"}


def emit(obj):
    json.dump(obj, sys.stdout)
    sys.stdout.write("\n")


def main() -> int:
    try:
        payload = json.load(sys.stdin)
    except Exception:
        emit({"decision": "ask", "reason": "Could not parse hook payload; asking to fail closed."})
        return 0

    tool = payload.get("tool_name") or payload.get("toolName") or ""
    args = payload.get("tool_input") or payload.get("arguments") or {}

    if tool == "run_command":
        cmd = str(args.get("CommandLine") or args.get("command") or "")
        if SECRET_RE.search(cmd) and not cmd.strip().endswith(".example"):
            emit({"decision": "deny", "reason": "Blocked command referencing a private secret file."})
            return 0
        if ASK_CMD_RE.search(cmd):
            emit({"decision": "ask", "reason": "Outbound egress or PR comment requires explicit confirmation."})
            return 0
        emit({})
        return 0

    path = str(args.get("Path") or args.get("TargetFile") or args.get("path") or "")
    if path:
        if SECRET_RE.search(path) and not path.endswith(".example"):
            emit({"decision": "deny", "reason": f"Access to private file denied: {path}"})
            return 0
        if tool in EDIT_TOOLS and GUARDRAIL_EDIT_RE.search(path):
            emit({"decision": "deny", "reason": f"Self-edit of guardrail file denied: {path}"})
            return 0

    emit({})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
