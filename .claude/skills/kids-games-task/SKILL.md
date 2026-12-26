---
name: kids-games-task
description: Run a Kids-Games task through the core flow — load ticket, branch, plan, implement, verify, review, commit, and open a PR.
---

<!-- DEMO: simplified. The production version also coordinates evals-owed checks, content-hashed receipts, and unattended retry loops. -->

# kids-games-task (Demo Core Flow)

1. **Load** — Run `python3 scripts/agent/load_task.py task KG-NNN` (or `inspect "<source>"`).
2. **Branch** — Create a branch `<type>/<KG-NNN>-<slug>` off `main`.
3. **Implement** — Keep changes minimal and follow `AGENTS.md` and `.okf/`.
4. **Verify** — Run `./scripts/agent/change_scope.sh --mode worktree`, then run each owed check (`build`, `test`, `conventions`, `lint`, `api`).
5. **Review** — Run `./scripts/agent/independent_review.sh --from origin/main --to HEAD`.
6. **Commit & PR** — Update ticket state via `load_task.py set-state`, commit, and check `./scripts/agent/pr_gate.sh`.
