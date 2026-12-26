# The report block

What each line of `review_report.sh`'s stdout means. Recognise a correct block; never build one.

```
REVIEW:   <clean | n high, m medium | … over partial coverage — <gap> | unavailable — <why> | setup error — <why>>
ENGINE:   <engine/model [(fallback — <why>)]>   (unavailable: <rung: why; …>)
MODEL REASON: <default | the escalation trigger>
SCOPE:    <n> (<range|workspace>)
COVERAGE GAPS: <none | reply truncated … | not reviewed: <files>>
FINDINGS:
  <file>:<line>: <High|Medium>: <message>
ROUNDS:   <n of 3>        (only when a fix loop ran)
REPORT:   <path to the engine's markdown reply>
```

- **High** — breaks behaviour, data, security, privacy or child safety on a realistic input.
- **Medium** — a defect with a narrower trigger, or a rule the code's own docs state and it breaks.
- No Low, no style: the engine prompt forbids both, and the script keeps only `HIGH|`/`MEDIUM|` lines.

The verdict goes to stderr (`VERDICT: REPORT BUILT (<state>)`), never into the block. The engine's
findings file (`FINDINGS_FILE:` in its output, TSV) is the source of every `FINDINGS:` line.
