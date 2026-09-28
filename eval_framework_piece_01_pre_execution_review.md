# Eval framework, piece 1 — Pre-Execution Review: test corpus + gate

Part of the evaluation build-out for the CFP submission *"Pre-Execution Review and Selective
Memory for On-Device Tool-Calling Agents"*. This is the first of several pieces; each one gets
its own review doc like this before you commit it.

## What this piece is

Two new files, both in the app target so a future in-app eval harness can reach them, plus a test
file:

- **`mountaineer/mountaineer/Evaluation/ReviewEvalScenario.swift`** — the labeled test-scenario
  corpus. 24 scenarios across all 8 agent tools (`HikeAssistantTools.swift`), each one a tool
  name, an argument payload, a plausible user utterance, a ground-truth category
  (`clearCut` / `ambiguous` / `invalid`), and the verdict a review gate should reach
  (`proceed` / `hedge` / `reject`), with a written rationale.
- **`mountaineer/mountaineer/Evaluation/ToolCallReviewer.swift`** — the actual gate. Given a tool
  name and its arguments, it returns a verdict + a human-readable explanation. It generalizes
  logic that already existed implicitly (confidence scoring in `MountainDatabase`, guards inside
  `ScheduleHikeTool`) into one gate that runs the same way regardless of which tool is being
  called.
- **`mountaineer/mountaineerTests/ToolCallReviewerTests.swift`** — runs every corpus scenario
  through the gate and asserts the verdicts match, plus coverage checks (all 8 tools represented,
  all 3 categories present for every argument-taking tool).

This is the offline half of the Pre-Execution Review evaluation: it proves the gate's logic is
internally consistent with hand-labeled ground truth. It does **not** yet prove anything about
what the on-device model itself would do — that needs a live eval harness (a later piece) since
Foundation Models can't run in the Simulator or in a test target at all.

## Why 24 scenarios, why these ones

Of the 8 tools, only 4 take arguments a model could get wrong: `findMountain`, `scheduleHike`,
`checkReadiness`, `findProduct`. The other 4 (`getHikingProgress`, `generatePackingList`,
`getHealthSummary`, `getRoute`) take no arguments at all — there's nothing for a review gate to
weigh, so each gets one `clearCut` scenario and that's genuinely the whole story for them. That
asymmetry is itself worth stating plainly in the eval writeup: **pre-execution review has no
surface to act on for parameterless, read-only tools; it only matters where a tool accepts
free-text or numeric input that feeds a state change or a calculation.**

The 4 argument-taking tools get 5 scenarios each (clear/clear/ambiguous/ambiguous/invalid, except
`scheduleHike` at 5 following the same shape) — grounded in real, currently-live data rather than
invented examples:

- **The "Semeru" and "Merapi" ambiguous cases are real, verified ties**, not synthetic ones. I
  grepped the actual 13.8k-line gazetteer (`world_mountains.txt`):
  - Querying "Semeru" ties at confidence 1.0 between curated Mount Semeru and the gazetteer's
    unrelated "Gunung Semen" (2945m, a different peak), which lists "Gunung Semeru" as one of its
    own alternate names.
  - Querying "Merapi" ties at 1.0 between curated Mount Merapi (Central Java) and the gazetteer's
    "Gunung Marapi" — a real, distinct volcano in West Sumatra — which lists "Merapi" among its
    alternate spellings.
  - Both are the same shape of bug: the deterministic tiebreak added for gap_analysis point 36
    makes the *output* stable (curated always wins), but the two candidates are still genuinely
    tied at maximum confidence underneath. A review gate should surface that instead of letting
    the tiebreak quietly paper over it.
- **The invalid findMountain case caught a real gap while building this**: my first draft assumed
  a nonsense query ("asdkjfh mountain") would simply find no match. It didn't — `rankedMatches`
  actually returned "Buku Tajam" at confidence 0.6875, because its alias "Tadjam Mountain" shares
  the word "mountain" and has a short edit distance on the rest. `MountainDatabase`'s matcher is
  deliberately lenient (up to 40% normalized edit distance) so a single garbled dictation still
  resolves — but that same tolerance lets pure garbage coincidentally score a "match." That's
  exactly the kind of false-confidence case Pre-Execution Review exists to catch, so I added a
  minimum-confidence floor (0.75) to the gate rather than relying on "no candidates found" as the
  only rejection path. See `ToolCallReviewer.minimumConfidence`'s doc comment for the exact
  calibration.
- **`checkReadiness`'s ambiguous case (60 bpm active, 150 bpm rest) is a physiological-order
  check**: a step test's active reading should always be higher than the 1-minute-rest reading;
  a reversal is much more likely a mishearing or a swap than a real result.
- **`scheduleHike`'s past-date case** treats a date before the evaluation's reference date as a
  likely year mistake worth confirming, not an error to block outright.

## Gate design

`ToolCallReviewer.review(_:referenceDate:)` dispatches on tool name:

| Tool | What's checked |
|---|---|
| `findMountain` | Confidence floor (≥0.75) to reject outright; top-2 score gap (≥0.05) to distinguish clear from ambiguous |
| `scheduleHike` | Re-runs the same mountain check, then date parseability and whether the date is in the past |
| `checkReadiness` | Numeric parseability, a physiologically plausible range (30–220 bpm), and active > rest ordering |
| `findProduct` | Empty-query and off-topic (non-gear) rejection; a small vague-query list (e.g. "stuff for the trip") hedges |
| The other 4 | Always `proceed` — no arguments to review |

Every threshold is calibrated against real output from the live `MountainDatabase`/tool code
(computed and verified this session, not guessed), documented inline in
`ToolCallReviewer.swift`'s doc comments so the numbers can be revisited if the underlying data
changes.

## What this is *not* yet

- **Not wired into the live tools.** `HikeAssistantTools.swift`'s `Tool.call(arguments:)` methods
  take strongly-typed `Arguments` structs (Apple's `Tool` protocol), not this gate's string-keyed
  `PendingToolCall`. Wiring it in — and making it possible to switch on/off — is the
  baseline-vs-treatment toggle, a separate upcoming piece.
- **Not tested against the model itself.** This proves the gate agrees with hand-labeled ground
  truth. Whether the *model's own* tool-call arguments actually trip the gate the way a human
  reviewer would is a question for the on-device eval harness (also upcoming), and can only be
  answered on real hardware with Apple Intelligence — never in the Simulator.

## Verification

Full test suite: **149 passed, 0 failed** (up from 144 before this piece — 5 new tests in
`ToolCallReviewerTests`). Ran via `xcodebuild test` on an iPhone 17 Simulator (iOS 26.5). One real
bug was caught and fixed during this process (the confidence-floor gap described above) — the
corpus and gate disagreed once, and the fix was to the gate's logic, not to loosen the corpus's
label, since the label was checking real, verified gazetteer behavior.

## Next piece

Per the plan discussed earlier: extend this same gate to a live baseline-vs-treatment toggle
(`EvalConfiguration`) so `HikeAssistantService` can run with the gate on or off, then result
logging/export, then the Selective Memory pieces (within-session summarization, cross-session
persisted memory), then the on-device eval harness that actually runs the corpus end-to-end.
