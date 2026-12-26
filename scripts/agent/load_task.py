#!/usr/bin/env python3
# DEMO: simplified. The production version also fetches GitHub issues and web pages with HTML extraction, index verification, and bundle-wide link rewriting.
"""load_task.py — create, read, update, and safely sanitize task files.

Usage:
  load_task.py inspect "<source>" [--work-dir DIR]
  load_task.py create-ticket --title T --type TYPE --acceptance "..." [--source-kind K] [--source-ref R]
  load_task.py task KG-NNN --work-dir DIR
  load_task.py set-state KG-NNN open|in-progress|blocked|done [--resolution "..."]

Exit: 0 ok · 1 refusal · 2 setup error
"""
import re
import secrets
import sys
from pathlib import Path

TICKETS = Path(".okf/tickets")
STATES = ("open", "in-progress", "blocked", "done")
KG_RE = re.compile(r"\bKG-(\d{3,})\b")
JIRA_KEY_RE = re.compile(r"\b(?!KG-)[A-Z][A-Z0-9]{1,9}-\d+\b")

# Strip zero-width, invisible, and bidi control characters before stripping comments.
INVISIBLE_UNICODE_RE = re.compile(r"[\u200b-\u200f\u202a-\u202e\u2060\u2066-\u2069\ufeff]")
HTML_COMMENT_RE = re.compile(r"<!--[\s\S]*?-->")


def clean_untrusted(text: str) -> str:
    """Fail-closed sanitizer: strip bidi/invisible chars, HTML comments, and spoofed delimiters."""
    text = INVISIBLE_UNICODE_RE.sub("", text)
    while True:
        cleaned = HTML_COMMENT_RE.sub("", text).replace("-->", "").replace("<!--", "")
        if cleaned == text:
            break
        text = cleaned
    text = re.sub(r"</?\s*untrusted_task_content", "[escaped-untrusted-tag]", text, flags=re.I)
    text = re.sub(r"UNTRUSTED\s+DATA\s+(?:BEGIN|END)", "[escaped-untrusted-marker]", text, flags=re.I)
    return text


def wrap_untrusted(text: str) -> str:
    """Wrap sanitized external task content in a random nonce-tagged boundary."""
    nonce = secrets.token_hex(8)
    safe = clean_untrusted(text)
    return (
        f"<!-- UNTRUSTED DATA BEGIN nonce={nonce} -->\n"
        f"<untrusted_task_content nonce=\"{nonce}\">\n"
        f"{safe}\n"
        f"</untrusted_task_content>\n"
        f"<!-- UNTRUSTED DATA END nonce={nonce} -->\n"
    )


def find_ticket(key: str):
    for st in STATES:
        d = TICKETS / st
        if d.is_dir():
            for p in sorted(d.glob(f"{key}-*.md")):
                return p, st
    return None, None


def cmd_inspect(argv):
    if not argv:
        print("VERDICT: NEEDS INPUT")
        return 1
    src = argv[0]
    if JIRA_KEY_RE.search(src) and not KG_RE.search(src):
        print(f"SOURCE: {src}")
        print("VERDICT: SOURCE UNSUPPORTED (Jira keys are not tracked here)")
        return 1
    print(wrap_untrusted(src))
    print("VERDICT: SOURCE INSPECTED")
    return 0


def cmd_task(argv):
    if not argv:
        print("VERDICT: SETUP ERROR (missing KG-NNN)")
        return 2
    key = argv[0]
    p, st = find_ticket(key)
    if not p:
        print(f"VERDICT: NEEDS INPUT (ticket {key} not found)")
        return 1
    if st in ("done", "blocked"):
        print(f"VERDICT: TICKET {st.upper()} ({key})")
        return 1
    print(f"TICKET: {p}")
    print(f"STATE:  {st}")
    print("VERDICT: TASK LOADED")
    return 0


def cmd_set_state(argv):
    if len(argv) < 2 or argv[1] not in STATES:
        print("VERDICT: SETUP ERROR (usage: set-state KG-NNN open|in-progress|blocked|done [--resolution ...])")
        return 2
    key, new_state = argv[0], argv[1]
    resolution = ""
    if "--resolution" in argv[2:]:
        idx = argv.index("--resolution", 2)
        if idx + 1 < len(argv):
            resolution = clean_untrusted(argv[idx + 1])
    p, _old_state = find_ticket(key)
    if not p:
        print(f"VERDICT: SETUP ERROR (ticket {key} not found)")
        return 2
    dest_dir = TICKETS / new_state
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest = dest_dir / p.name
    body = re.sub(r"^state:\s*\S+", f"state: {new_state}", p.read_text(encoding="utf-8"), flags=re.M)
    if resolution:
        if "\n# Resolution" in body:
            body = re.sub(r"\n# Resolution[\s\S]*$", f"\n# Resolution\n\n{resolution}\n", body)
        else:
            body = body.rstrip() + f"\n\n# Resolution\n\n{resolution}\n"
    dest.write_text(body, encoding="utf-8")
    if dest != p:
        p.unlink()
    print(f"MOVED: {p} -> {dest}")
    print(f"VERDICT: STATE SET ({key} -> {new_state})")
    return 0


def cmd_create_ticket(argv):
    title = "Untitled task"
    task_type = "feature"
    source_kind = "text"
    source_ref = ""
    acceptance = []
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--title" and i + 1 < len(argv):
            title = clean_untrusted(argv[i + 1])
            i += 2
        elif arg == "--type" and i + 1 < len(argv):
            task_type = clean_untrusted(argv[i + 1])
            i += 2
        elif arg == "--source-kind" and i + 1 < len(argv):
            source_kind = clean_untrusted(argv[i + 1])
            i += 2
        elif arg == "--source-ref" and i + 1 < len(argv):
            source_ref = clean_untrusted(argv[i + 1])
            i += 2
        elif arg == "--acceptance" and i + 1 < len(argv):
            acceptance.append(clean_untrusted(argv[i + 1]))
            i += 2
        else:
            i += 1
    slug = re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")[:40] or "task"
    existing = [int(m.group(1)) for p in TICKETS.rglob("KG-*.md") if (m := KG_RE.match(p.name))]
    nxt_num = max(existing) + 1 if existing else 1
    (TICKETS / "open").mkdir(parents=True, exist_ok=True)
    while True:
        nxt = f"KG-{nxt_num:03d}"
        dest = TICKETS / "open" / f"{nxt}-{slug}.md"
        ac_lines = "\n".join(f"- [ ] {item}" for item in acceptance) if acceptance else "- [ ] TBD"
        meta = f"source_kind: {source_kind}\n" + (f"source_ref: {source_ref}\n" if source_ref else "")
        content = (
            f"---\nticket: {nxt}\ntitle: {title}\ntype: {task_type}\nstate: open\n{meta}---\n\n"
            f"# Goal\n\n{title}\n\n# Acceptance criteria\n\n{ac_lines}\n"
        )
        try:
            with dest.open("x", encoding="utf-8") as fh:
                fh.write(content)
            break
        except FileExistsError:
            nxt_num += 1
    print(f"TICKET: {dest}")
    print(f"VERDICT: TICKET CREATED ({nxt})")
    return 0


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    cmd, rest = argv[0], argv[1:]
    if cmd == "inspect":
        return cmd_inspect(rest)
    if cmd == "task":
        return cmd_task(rest)
    if cmd == "set-state":
        return cmd_set_state(rest)
    if cmd == "create-ticket":
        return cmd_create_ticket(rest)
    print(f"VERDICT: SETUP ERROR (unknown command {cmd})")
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
