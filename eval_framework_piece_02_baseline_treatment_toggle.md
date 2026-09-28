# Eval framework, piece 2 — baseline-vs-treatment toggle

Second piece of the evaluation build-out for the CFP submission. This wires piece 1's gate
(`ToolCallReviewer`) into the *actual* live agent (`HikeAssistantService`), behind a switch that
picks which arm of the evaluation runs.

## What this piece is

- **`mountaineer/mountaineer/Evaluation/EvalConfiguration.swift`** — `EvalArm` (`.baseline` /
  `.treatment`) and `EvalConfiguration.currentArm`, a `UserDefaults`-backed process-wide setting.
  Defaults to `.baseline`.
- **`mountaineer/mountaineer/Evaluation/ReviewedTools.swift`** — `ReviewedFindMountainTool`,
  `ReviewedScheduleHikeTool`, `ReviewedCheckReadinessTool`, `ReviewedFindProductTool`. Each wraps
  its real counterpart from `HikeAssistantTools.swift`, keeping the identical `name`,
  `description`, and `Arguments` type, so the model sees no difference in the tool's contract —
  only what happens right before the wrapped tool's body runs differs.
- **`mountaineer/mountaineer/Services/HikeAssistantService.swift`** (modified) —
  `tools(healthService:locationService:)` now branches on `EvalConfiguration.currentArm`: baseline
  returns the same 8 tools as before this piece; treatment swaps in the 4 `Reviewed*` wrappers for
  the 4 argument-taking tools, leaving the 4 parameterless tools untouched in both arms (there's
  nothing for the gate to check on them — see piece 1's doc).
- **`mountaineer/mountaineerTests/ReviewedToolsTests.swift`** (new, 10 tests).

## How the wrappers behave

| Gate verdict | What happens |
|---|---|
| `.reject` | The wrapped tool's real `call(arguments:)` **never runs** — including any side effect it has. For `scheduleHike`, this means a rejected call never stages a pending hike. The gate's explanation is returned instead, phrased so the model asks the user to clarify. |
| `.hedge` | The real tool still runs (the user still gets a factual answer), but the gate's explanation is appended as a `Caution:` line, so the model's reply to the user surfaces the ambiguity instead of quietly picking one interpretation. |
| `.proceed` | The wrapped tool runs completely unchanged; no visible difference from baseline. |

This is the actual mechanism the "helpfulness/harmfulness" evaluation (from the "Reinforced Agent"
paper cited in the abstract) needs: baseline and treatment are byte-identical except for this one
switch, so any difference in outcomes is attributable to Pre-Execution Review specifically, not to
some other confound.

## Why `.reject` fully skips the side effect (and why that's the important line to test)

The most important behavioral claim of "Pre-Execution Review" is in the name: it has to run
*before* execution, not after. For a purely informational tool like `findMountain`, "reject" just
means the answer isn't trustworthy. But for `scheduleHike`, which calls `PendingHikeStore.stage(_:)`
as a real, persisted side effect, "reject" has to mean the staging genuinely never happens — a gate
that only filtered the *response text* after the tool already ran would be reviewing the outcome,
not the execution. `ReviewedToolsTests.reviewedScheduleHikeNeverStagesAPendingHikeWhenRejected`
asserts this directly: it calls the reviewed tool with an unparseable date, then checks
`PendingHikeStore.load()` is still `nil`.

## Why the toggle is `UserDefaults`, not a Settings screen

This is a debug/eval switch, not a user-facing feature — the gap-analysis item was "a
baseline-vs-treatment toggle" for the *evaluation*, not a new setting for hikers. The eval harness
(a later piece) is expected to flip `EvalConfiguration.currentArm` programmatically before running
the scenario corpus against a live session; a person is never meant to see or use this switch in
the shipped app. If that assumption turns out to be wrong — if you want a manual toggle to test the
assistant chat by hand in each arm — that's a small addition to a future piece, not a redesign of
this one.

## Verification

Full test suite: **159 passed, 0 failed** (up from 149 after piece 1 — 10 new tests). Ran via
`xcodebuild test` on an iPhone 17 Simulator (iOS 26.5).

`ReviewedToolsTests` covers: the toggle's default and persistence, each wrapper's reject/hedge/
proceed behavior against real (not mocked) `MountainDatabase`/`PendingHikeStore` data — including
the exact "Semeru" tie and "asdkjfh mountain" false-positive cases piece 1 verified against the
gate directly — and that `HikeAssistantService.tools(...)` exposes the same 8 tool names in both
arms (only the concrete type behind 4 of them changes).

## What this doesn't cover yet

- Nothing has run this against the live on-device model — that's the eval harness (a separate,
  later piece), and can only happen on real Apple Intelligence hardware.
- No result logging/export yet. Right now a reviewed tool's outcome is only visible in the string
  it returns to the model; there's no structured record of which verdict fired for which scenario,
  which the next piece needs before an eval harness has anything to report.

## Next piece

Result logging/export — a structured recorder that captures each reviewed tool call's arguments,
verdict, and explanation, so an eval harness run can be exported and compared against
`ReviewEvalCorpus`'s ground truth, or against a baseline run, without re-reading chat transcripts
by hand.
