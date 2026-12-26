# When no engine answers

Open this when `REVIEW: unavailable — …`.

The engine ladder is `REVIEW_ENGINE` in `scripts/agent/project.conf` (Copilot, then Claude). The
`ENGINE:` line lists why each rung could not answer.

| Reason in `unavailable:` | Fix (a human's, never this skill's) |
|---|---|
| `not installed` | install the CLI |
| `no <engine> credential` | `copilot` → `/login`; `claude` → log in |
| `usage, rate or credit limit reached` | wait, or another rung |
| `rejected an argument` / `cannot run this model` | update the CLI |
| `timed out` | rerun; a hung CLI is killed at `REVIEW_TIMEOUT` |

## The in-session fallback

Only when a person asks for a review anyway: review the diff in this session, with the **same**
output contract (`<file>:<line>: <High|Medium>: <message>`, added lines only), and the first line of
the report reads:

```
ENGINE:   in-session fallback — NOT independent; this may be the author reviewing its own work
```

Inside `kids-games-task` the fallback is never taken: an unavailable review is reported as such and
the flow continues — the report's `REVIEW:` line says `unavailable`, and on CI that is the
notification.
