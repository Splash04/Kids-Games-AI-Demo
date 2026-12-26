#!/usr/bin/env python3
# DEMO: simplified. The production version also covers extended mobile/cloud secret patterns, shell-profile sourcing checks, and AST-like command parsing.
"""deny_private_files.py — PreToolUse hook blocking secret files and guardrail self-edits.

Closed decision vocabulary: allow / deny / ask. Fails closed (ask) on unreadable input.
Exit 0 always: decision travels in JSON on stdout.
"""
import json
import re
import sys

SECRET_RE = re.compile(
    r"(^|/)(\.env($|\.)|.*\.local\.xcconfig$|.*\.(p8|pem|key|p12|pfx)$)", re.I
)
GUARDRAIL_EDIT_RE = re.compile(
    r"(\.claude/settings\.json|\.claude/hooks/|\.agents/hooks\.json|"
    r"scripts/agent/antigravity_guard\.py|scripts/agent/secret_scan\.sh)"
)
EGRESS_RE = re.compile(r"\b(curl|wget)\b|\bgh\s+pr\s+comment\b")
EDIT_TOOLS = {"Edit", "Write", "NotebookEdit", "MultiEdit"}
ALLOW_SUFFIXES = (".example", ".sample", ".template", ".md")


def reply(decision: str, reason: str = ""):
    out = {"hookSpecificOutput": {"hookEventName": "PreToolUse", "permissionDecision": decision}}
    if reason:
        out["hookSpecificOutput"]["permissionDecisionReason"] = reason
    json.dump(out, sys.stdout)
    sys.stdout.write("\n")


def main() -> int:
    try:
        payload = json.load(sys.stdin)
    except Exception:
        reply("ask", "Unreadable hook payload; asking to fail closed.")
        return 0

    tool = payload.get("tool_name", "")
    inp = payload.get("tool_input") or {}

    if tool == "Bash":
        cmd = str(inp.get("command", ""))
        if SECRET_RE.search(cmd) and not any(s in cmd for s in ALLOW_SUFFIXES):
            reply("deny", "Blocked shell command touching a private secret file.")
            return 0
        if EGRESS_RE.search(cmd):
            reply("ask", "Outbound network request or PR comment requires confirmation.")
            return 0
        reply("allow")
        return 0

    path = str(inp.get("file_path", ""))
    if path and not path.endswith(ALLOW_SUFFIXES):
        if SECRET_RE.search(path):
            reply("deny", f"Access to private file denied: {path}")
            return 0
        if tool in EDIT_TOOLS and GUARDRAIL_EDIT_RE.search(path):
            reply("deny", f"Self-edit of guardrail file denied: {path}")
            return 0

    reply("allow")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
