# Research playbook

Open this at step 4. Search before reading whole files; open one concept at a time.

## Where things are decided

| Question | Open |
|---|---|
| What exists now? | `.okf/features/implementation-status.md` |
| May I choose this value? | `.okf/features/product-decisions.md` |
| Where does code belong? | `.okf/architecture/system.md` |
| What does a service own? | `.okf/architecture/service-contracts.md` |
| What is persisted? | `.okf/architecture/data-schema.md` |
| How must UI behave (non-readers, sensory safety)? | `.okf/design/accessible-design.md` |
| How are strings localised? | `.okf/engineering/localization.md` |
| How is it tested? | `.okf/engineering/testing.md` |

Search the bundle by keyword — singular words, never questions: `rg -l -i "<keyword>" .okf`.

## Copy-safety

Before imitating any file, find its row in `.okf/reference/repo-map.md`:

| Tag | Use it? |
|---|---|
| `(R)` | yes — the pattern to copy |
| `(U)` | no — works, but a pattern being retired |
| `(D)` | no — on its way out |
| `(?)` | read it, then prefer an `(R)` sibling |

## History

```bash
git log --oneline -S "<SymbolName>" -- "03 iOS"     # who introduced / removed it
git log --oneline --grep "KG-0" -- <path>                   # ticket-tagged changes to a file
git show <sha> --stat                                       # what a prior fix touched
```

A prior fix names the right files and the accepted pattern. A `TODO(KG-NNN)` marker for this
ticket (`rg -n "TODO\(KG-NNN\)"`) is usually the exact landing point.

## Lessons

Step 4b asks the findings ledger what earlier tasks learned about the files this plan changes:

```bash
# (production repo queries its private findings log for relevant lessons)
```

Pass the owning files from steps 3–4. A lesson matches a path when the ledger row stores that path
(or a directory above it), or its summary or evidence names the path, its basename (not a generic
one such as `SKILL.md`) or its module directory (`Modules/<Name>/`). The output is one
`<fingerprint> [<status>] <summary>` line per lesson, then `VERDICT: LESSONS <n>`.

- **Promoted** (`→ <doc>`): open that doc and follow it; the plan's `Pattern` or `Risk` cites it.
- **Ledgered**: act on its summary — change the plan, or add the check it asks for — or say in
  one clause why it does not apply here.
- Every printed fingerprint goes on the plan's `LESSONS:` line with that account. No ledger file
  or `LESSONS 0` → `LESSONS: none`.

## Project rules a plan must respect

- Swift 6 strict concurrency; offline gameplay; no new third-party dependency without a concrete need.
- Deterministic rules live outside views and scenes, tested with seeded, sleep-free Swift Testing.
- Parent credentials in Keychain; parental data in private stores; no child data leaves the device.
- Every interaction works without reading, colour, sound, precise input, speed or required motion.
