# Evaluation experiment design

For the CFP submission *"Pre-Execution Review and Selective Memory for On-Device Tool-Calling
Agents"* (deadline **2026-09-30, 11:59pm SGT** — 2 days from today). This document specifies what
to actually run before then, what it will and won't prove, and where the design is intentionally
scoped down to fit the time available rather than describing an idealized study you don't have
time to run.

## 1. Research questions

The abstract makes two claims. This experiment exists to produce evidence for (or honestly
against) each:

- **RQ1 (Pre-Execution Review):** Does a lightweight pre-execution review gate, applied to a
  small on-device agent's tool calls, correct more of the base agent's errors than it introduces
  on cases the base agent already got right? (This is the "Reinforced Agent" paper's
  helpfulness/harmfulness framing, applied here.)
- **RQ2 (Selective Memory):** Does the agent's chosen persistence mechanism (in-session
  summarization + explicit cross-session fact recording) actually preserve the specific facts a
  later question needs, more often than not?

## 2. What's already built and usable right now

- `ReviewEvalCorpus` — 24 hand-labeled scenarios across all 8 base tools, covering `clearCut` /
  `ambiguous` / `invalid` categories, with verified ground truth against `MountainDatabase`'s
  real data (piece 1).
- `MemoryEvalCorpus` — 9 scenarios, 6 `withinSession` + 3 `crossSession` (pieces 4–5).
- `EvalHarness` — runs either corpus live against the on-device model, `Self.repeatCount = 5`
  times per scenario, on real hardware (piece 6 + today's multi-run fix).
- **A genuine baseline/treatment split for Pre-Execution Review**, fixed today: both arms now
  log a comparable verdict per tool call (baseline observes without enforcing, treatment
  enforces) — see `ReviewedTools.swift`. **This is the one comparison in this whole framework
  that is currently apples-to-apples and ready to run.**
- `EvalReportFormatter` + the pull script (`scripts/pull_eval_report.sh`) — get a run's numbers
  off the device and into this repo as Markdown, automatically.

## 3. What's NOT built, and the explicit decision to not build it now

**Selective Memory has no baseline arm.** Right now, running the memory corpus only tells you
"how often does the current mechanism retain the required facts" — there's no "what if the model
had no summarization and no `rememberFact` tool at all" comparison to measure the delta against,
the same way Pre-Execution Review now has.

Building that properly means: a second tool/session configuration with `rememberFact` removed
and summarization disabled, a third arm concept in `EvalHarness`, and updates to the report
format and 9 scenarios' worth of interpretation — realistically a few more hours of
implementation plus device time to run it, on top of everything else that still needs doing
before Sept 30.

**Recommendation: do not build it now.** Report Selective Memory's numbers as a **descriptive
result** ("the mechanism retained required facts in X% of runs") rather than a comparative claim,
and say so plainly in the paper — a smaller, honest claim beats a rushed comparative one with a
hastily-built baseline arm that hasn't been checked as carefully as piece 1–2's was. Frame a
proper baseline comparison for Selective Memory as **future work** in the paper. I'll ask you to
confirm this trade-off below rather than deciding it silently, since it does mean RQ2's evidence
is weaker than RQ1's.

## 4. Procedure (what to actually run, in order)

1. **Pre-Execution Review, Treatment arm.** Eval tab → Treatment → Run corpus (24 scenarios × 5
   runs ≈ 120 live model calls). Generate Markdown report. Tell me; I pull it via
   `scripts/pull_eval_report.sh`.
2. **Pre-Execution Review, Baseline arm.** Same corpus, flip to Baseline, Run corpus again.
   Generate report. Pull it.
3. **Selective Memory.** Run corpus (9 scenarios × 5 runs, each needing several sequential model
   turns — expect this to be the slowest single run). Generate report. Pull it.
4. Steps 1–3 give three Markdown files in this repo. I'll combine them into one results
   analysis doc (`eval_results_analysis.md`) with the actual tables, deltas, and interpretation —
   the same review-before-commit pattern as every other piece.

If time allows before the deadline, repeat step 1–2 once more on a different day/battery
state as a rough check that the numbers aren't a one-off artifact — but steps 1–3 once each is
the minimum viable dataset the paper needs, and is what this plan assumes you'll have time for.

## 5. Metrics

**Pre-Execution Review (RQ1)** — computed per scenario category (`clearCut`/`ambiguous`/
`invalid`) and overall, from the two reports in step 1–2.

**Correction, not "Matched," is the number that matters.** `ToolCallReviewer.review()` runs
identically in both arms now (Baseline observes it, Treatment enforces it — see
`ReviewedTools.swift`), so the report's `Matched`/`Pass rate` columns mostly re-test whether the
gate agrees with ground truth given the model's real arguments, and should land at roughly the
*same* rate in both arms — that's expected, not a bug, and not evidence of anything by itself.
The actual comparative signal each report now also includes is **`Concern surfaced`**: whether
the model's final, user-facing reply mentions the gate's concern at all (`ReviewEvalGrading.
surfacesGateConcern`, matched against the literal phrases `ReviewedTools` injects — a lower
bound, since a model that paraphrases instead of quoting won't be caught). From the two reports:

- **Correction rate**: for `ambiguous`/`invalid` scenarios, Treatment's `Concern surfaced` rate
  minus Baseline's — Baseline's wrapped tools never emit these phrases, so its rate should sit at
  or near 0%; Treatment's should be meaningfully higher wherever the gate hedges/rejects.
- **Degradation rate**: for `clearCut` scenarios, Treatment's `Concern surfaced` rate — this
  should also sit near 0%, since nothing should be flagged on cases with nothing wrong with them;
  a non-trivial rate here is the gate crying wolf, the harmfulness half of the metric.
- A healthy result is a clear gap on `ambiguous`/`invalid` scenarios and near-zero on `clearCut`
  ones, in both arms' reports.

**Selective Memory (RQ2)** — from the single report in step 3, per scenario and split by scope:

- Pass rate per scenario (already computed by `MemoryEvalGrading`/`EvalReportFormatter`).
- Aggregate pass rate for `withinSession` vs `crossSession` separately — these test different
  mechanisms (summarization vs explicit persistence) and a paper claiming "selective memory
  works" should be honest if one half is much weaker than the other.

## 6. Statistical honesty (small numbers, said plainly)

5 repeats × 24 (or 9) scenarios is enough to distinguish "this scenario is consistently handled"
from "this scenario is a coin flip," but it is **not** enough for a rigorous confidence interval —
with n=5, a single differing run swings a scenario's rate by 20 percentage points. The paper
should report raw counts (e.g. "42/120 runs") alongside percentages, not percentages alone, and
should describe this as a **pilot evaluation**, not a large-scale study — which is an accurate and
defensible framing for a CFP talk, not a limitation to hide.

## 7. Threats to validity (for the paper's limitations section)

- **Single device, single model version.** Everything runs on one iPhone 17; Apple Intelligence's
  on-device model could differ across devices/OS versions in ways this evaluation can't detect.
- **Corpus authored by the same person building the gate.** I wrote both `ReviewEvalCorpus` and
  `ToolCallReviewer` — there's a real risk the corpus's ground truth is shaped by what the gate
  can already catch, rather than being independently derived. This is disclosed, not hidden.
- **Non-deterministic sampling.** Already observed directly (12/24 vs 13/24 across two identical
  runs) — the very reason repeats were added.
- **Small corpus.** 24 and 9 scenarios respectively is enough to illustrate the mechanism, not
  enough to claim broad coverage of the tool-calling failure space.

## 8. Open decision — please confirm

Section 3's recommendation (skip a Selective Memory baseline arm, report it descriptively, name
it as future work) trades rigor for actually finishing by Sept 30. If you'd rather I build the
baseline arm for memory too, I can — it's a real, boundable task, just one that costs more
implementation and device-run time we don't have much of. Let me know which way to go before I
start pulling reports and writing the analysis doc.
