# Kids-Games-AI-Demo

[![API CI](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/api-ci.yml/badge.svg)](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/api-ci.yml)
[![iOS CI](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/ios-ci.yml/badge.svg)](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/ios-ci.yml)
[![Contract Sync](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/contract-sync.yml/badge.svg)](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/contract-sync.yml)
[![Leaks Audit](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/leaks-audit.yml/badge.svg)](https://github.com/Splash04/Kids-Games-AI-Demo/actions/workflows/leaks-audit.yml)

<table>
  <tr>
    <td valign="top" width="280">
      <img src="docs/assets/kids-games-demo.gif" alt="Kids-Games-AI-Demo walkthrough" width="260" />
    </td>
    <td valign="top">
      <p>By <strong>Ihar Kharytaniuk</strong> (<a href="https://github.com/Splash04">@Splash04</a> · <a href="https://www.linkedin.com/in/ihar-kharytaniuk-60357261/">LinkedIn</a>)</p>
      <p>A curated, single-game (<strong>Find a Pair</strong>) public showcase of an accessible, sensory-safe, offline-first iOS app paired with a contract-first Supabase API (<code>04 API/</code>) and a <strong>multi-host AI agent harness</strong> (Claude Code, OpenCode, and Antigravity).</p>
      <p><strong>Note:</strong> A real production project harness is deeper than what is exported here. This repository demonstrates the architecture, deterministic guardrails, and developer workflow using simplified scripts that keep the exact same CLI interfaces, exit codes, and verdict formats.</p>
      <p><strong>What’s inside:</strong></p>
      <ul>
        <li><strong>iOS app</strong> (<code>03 iOS/</code>) — Swift 6, SwiftUI, SwiftData, StoreKit 2, offline-first</li>
        <li><strong>Backend API</strong> (<code>04 API/</code>) — OpenAPI contract, Swift/TS codegen, Supabase Edge Functions &amp; pgTAP tests</li>
        <li><strong>AI harness</strong> (<code>.claude/</code>, <code>.agents/</code>, <code>scripts/agent/</code>) — shared skills, conceptual eval stubs, guardrails, and PR gates</li>
      </ul>
    </td>
  </tr>
</table>

## 3-Minute Interview Tour

| Interviewer question | Where to look | Runnable command |
|---|---|---|
| **Offline-first fallback** | `03 iOS/KidsGamesApp/Services/AppServices.swift` | `./scripts/bootstrap.sh --no-api --no-open` |
| **Kids privacy, RLS & cohort minimum** | `04 API/supabase/migrations/` & `04 API/supabase/tests/database/rls.test.sql` | `./scripts/agent/run_check.sh api` |
| **Swift 6 strict concurrency** | `.okf/engineering/swift-concurrency.md` & `scripts/agent/concurrency_check.sh` | `./scripts/agent/concurrency_check.sh` |
| **Contract-first OpenAPI → Swift / TS codegen** | `04 API/contract/openapi.yaml` & `scripts/api/codegen.sh` | `./scripts/api/codegen.sh --check` |
| **Prompt-injection defense (task intake)** | `scripts/agent/load_task.py` (`clean_untrusted`, `wrap_untrusted`) | `python3 scripts/agent/tests/demo_smoke_test.py` |
| **Multi-host AI harness & guardrails** | `AGENTS.md`, `opencode.json`, `.agents/`, `.claude/settings.json` | `./scripts/agent/change_scope.sh --mode worktree` |
| **Context-budget & eval discipline** | `scripts/agent/context_cost.py` & `.claude/evals/results/demo-results.jsonl` | `python3 scripts/agent/demo_eval.py` |

## Why This Architecture

| Decision | Why | Record |
|---|---|---|
| **Allowlist export (`export.sh`)** | A forgotten private file stays private by default; every export runs a leak scan and required local denylist | [API showcase and CI](.okf/logs/2026-12-16-api-showcase-and-ci.md) |
| **Contract-first OpenAPI codegen** | One source of truth generates both Swift (`KidsGamesAPIClient`) and TypeScript (`_shared/*.gen.ts`) so client and server never drift | [Contract-first codegen](.okf/logs/2026-12-20-contract-first-codegen.md) |
| **Multi-host AI harness** | Same skills, rules, and PreToolUse guardrails work across Claude Code, OpenCode, and Antigravity — no vendor lock-in | `AGENTS.md`, `opencode.json`, `.agents/` |

## Harness Architecture

```mermaid
flowchart LR
  Task["Ticket / Source"] --> Load["load_task.py\n(sanitize + nonce wrap)"]
  Load --> Host["Claude Code / OpenCode / Antigravity"]
  Host --> Guard["Pre-tool guardrails\n(deny private files, self-edit block)"]
  Host --> Scope["change_scope.sh"]
  Scope --> Checks["build · test · conventions · lint · api"]
  Checks --> Review["independent_review.sh"]
  Review --> Gate["pr_gate.sh"]
```

## Quick Start

```bash
# One-command fresh-clone setup (checks Docker, starts local API, writes iOS config, opens Xcode)
./scripts/bootstrap.sh

# Offline-first mode (no Docker required)
./scripts/bootstrap.sh --no-api --no-open
```

## Task Flow Walkthrough

1. `python3 scripts/agent/load_task.py task KG-001` — loads a ticket with fail-closed sanitization.
2. Create a branch off `main` (e.g., `feature/KG-001-puzzle-hint-delay`).
3. Make the minimal edit inside the owning module.
4. `./scripts/agent/change_scope.sh --mode worktree` — classifies changed files into owed checks.
5. Run each owed check (`build`, `test`, `conventions`, `lint`, `api`).
6. `./scripts/agent/independent_review.sh --from origin/main --to HEAD` — review with a separate model.
7. `./scripts/agent/pr_gate.sh` — verifies branch, clean tree, and verify receipt before opening a PR.

## Skill Evaluation (Conceptual)

This demo includes one sanitized stub eval case (`.claude/evals/cases/demo-verify-change.yaml`) to
illustrate the evaluation methodology without shipping the production runner, private lanes, or
transcripts:

- **Whole-tree SHA versioning:** Every eval case hashes its skill file, copied scripts, and fixtures
  so edits automatically mark affected evaluations as owed.
- **Repeated runs:** Cases run multiple times to separate reliable behavior from flaky passes.
- **Hard-rule tiers:** Structural safety invariants (calling `change_scope.sh`, never skipping
  checks) are graded as hard rules separately from prose quality.

## What is simplified

The table below is auto-generated from `# DEMO:` banners during export.

<!-- SIMPLIFIED_TABLE_START -->
| File | What is simplified |
|---|---|
| `.claude/evals/cases/demo-add-endpoint.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/evals/cases/demo-commit-change.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/evals/cases/demo-load-task.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/evals/cases/demo-plan-task.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/evals/cases/demo-review-change.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/evals/cases/demo-start-branch.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/evals/cases/demo-verify-change.yaml` | Conceptual evaluation stub only — no runner, private lane names, thresholds, or transcripts. |
| `.claude/hooks/deny_private_files.py` | The production version also covers extended mobile/cloud secret patterns, shell-profile sourcing checks, and AST-like command parsing. |
| `.github/workflows/contract-sync.yml` | Also runs a read-only codegen drift check on main pushes and manual dispatch so the README badge stays current. |
| `.github/workflows/leaks-audit.yml` | The production version also runs offline parity test suites for the built-in secret regex engine. |
| `03 iOS/KidsGamesApp/App/CompanionNamePickerView.swift` | Uses a system symbol placeholder instead of the private character art renderer. |
| `03 iOS/KidsGamesApp/App/HomeScreen.swift` | The production version also routes to the companion yard home screen. |
| `03 iOS/KidsGamesApp/App/LaunchScreenView.swift` | Uses the Find a Pair card icon instead of PosedCharacterView(character: .dog) because the demo ships the games list without the companion pet screen. |
| `03 iOS/KidsGamesApp/App/MainApp.swift` | The production version also launches the interactive yard and speech companion; the demo shows the animated launch overlay and transitions directly to the game menu. |
| `03 iOS/KidsGamesApp/Models/GameInfo.swift` | The production version also registers additional game modules and custom vector icons. |
| `03 iOS/KidsGamesApp/Modules/Common/Art/GameIcon.swift` | The production version also renders custom vector icons for removed games. |
| `03 iOS/KidsGamesApp/Modules/Common/Style/KGWorld.swift` | The production version also defines colour worlds for all games. |
| `03 iOS/KidsGamesApp/Modules/GameContainer/Views/GameHostView.swift` | The production version also hosts the other game modules. |
| `03 iOS/KidsGamesAppTests/HomeSettingsServiceTests.swift` | Omits the rollback-switch check for the excluded yard home screen. |
| `03 iOS/KidsGamesAppTests/KGStyleSnapshotTests.swift` | Uses the demo game catalog (Find a Pair) for the locked card snapshot state. |
| `03 iOS/KidsGamesAppTests/KGStyleTests.swift` | Omits mirror assertions for excluded feature-module touch constants. |
| `03 iOS/KidsGamesAppTests/PaymentSimulationTests.swift` | Checks subscription state directly because only the free Find a Pair game ships in the demo catalog. |
| `03 iOS/KidsGamesAppTests/RemoteConfigServiceTests.swift` | Uses only the demo game catalog (Find a Pair) in assertions. |
| `03 iOS/KidsGamesAppTests/SubscriptionPromptSnapshotTests.swift` | Uses the demo game catalog (Find a Pair) for the paywall snapshot fixture. |
| `03 iOS/KidsGamesAppTests/SubscriptionServiceTests.swift` | Checks subscription state directly because only the free Find a Pair game ships in the demo catalog. |
| `03 iOS/KidsGamesAppTests/TextureScaleTests.swift` | Uses synthetic wide ground dimensions instead of excluded game layout constants. |
| `03 iOS/KidsGamesAppTests/TimeLimitServiceTests.swift` | Uses only the demo game catalog (Find a Pair) for time-limit enforcement tests. |
| `03 iOS/KidsGamesAppUITests/GameSmokeTests.swift` | The production version also smoke-tests the companion yard and additional games. |
| `AGENTS.md` | The production version also documents shadow runs, eval lanes, review routing, and full quality gates. |
| `scripts/agent/antigravity_guard.py` | The production version also enforces symlink realpath walking, wrapper checks, and full PR-gate delegation. |
| `scripts/agent/change_scope.sh` | The production version also computes transitive impact buckets, harness-lint, and evals-owed checks. |
| `scripts/agent/concurrency_check.sh` | The production version also runs runtime thread-sanitizer checks and inspects actor-reentrancy boundaries. |
| `scripts/agent/context_cost.py` | The production version also reports per-skill breakdowns, markdown tables, and historical floor comparisons. |
| `scripts/agent/convention_check.sh` | The production version also supports staged-only mode, inline allowance reasons, and extended rule formatting. |
| `scripts/agent/conventions.rules` | The production version also enforces additional safety, concurrency, and design-system rules. |
| `scripts/agent/independent_review.sh` | The production version also routes across a fallback ladder, escalates difficulty, verifies findings, and tracks review history. |
| `scripts/agent/lint_check.sh` | The production version also supports staged-only linting and custom rule packs. |
| `scripts/agent/load_task.py` | The production version also fetches GitHub issues and web pages with HTML extraction, index verification, and bundle-wide link rewriting. |
| `scripts/agent/pr_gate.sh` | The production version also validates content-hashed per-check receipts, live push checks, and evals-owed status. |
| `scripts/agent/project.conf` | The production version also configures full quality gates, matrix smoke testing, and multi-engine review ladders. |
| `scripts/agent/review.rules` | The production version also loads additional checklist modules and ranks findings by historical signal. |
| `scripts/agent/run_check.sh` | The production version also allocates per-checkout simulators, writes content-hashed receipts, and supports coverage, quality, and smoke matrix runs. |
| `scripts/agent/secret_scan.sh` | The production version also pairs a built-in shape engine with betterleaks 2.x JSONL parsing and per-line diff filtering. |
| `scripts/agent/snapshot.conf` | The production version also tracks per-suite input hashes and a committed snapshot lock file. |
| `scripts/agent/snapshots.sh` | The production version also tracks per-suite input hashes, a committed lock file, and base-branch baselines in a separate worktree. |
| `scripts/agent/tests/demo_smoke_test.py` | The production version also covers full guardrail matrices and multi-host adapter parity. |
| `scripts/ci/secret_audit.sh` | The production version also runs offline secret-shape parity suites and betterleaks 2.x JSONL ignore matching. |
<!-- SIMPLIFIED_TABLE_END -->

## Branch Protection (Maintainer Reference)

To protect `main` on GitHub so all required CI checks pass before merge:

```bash
gh api --method PUT repos/Splash04/Kids-Games-AI-Demo/branches/main/protection \
  -H "Accept: application/vnd.github+json" \
  --input - <<'EOF'
{
  "required_status_checks": {
    "strict": true,
    "contexts": ["api-ci", "ios-ci", "snapshots", "leaks-audit"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": {
    "required_approving_review_count": 1
  },
  "restrictions": null
}
EOF
```

## License

Copyright (c) 2026 Ihar Kharytaniuk. **All rights reserved.** See [`LICENSE`](LICENSE).
This repository is made available strictly for viewing and running locally for evaluation purposes;
no open-source license is granted.

---

By **Ihar Kharytaniuk** ([@Splash04](https://github.com/Splash04) · [LinkedIn](https://www.linkedin.com/in/ihar-kharytaniuk-60357261/))
