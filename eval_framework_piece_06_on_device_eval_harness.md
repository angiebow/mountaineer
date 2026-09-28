# Eval framework, piece 6 (final) — on-device eval harness

Sixth and final piece of the gap-table build-out. This is the piece that actually runs
`ReviewEvalCorpus` and `MemoryEvalCorpus` against a live on-device model, rather than only
verifying the surrounding mechanism's logic in isolation the way pieces 1–5 did.

## What this piece is

- **`mountaineer/mountaineer/Evaluation/EvalGrading.swift`** (new) — pure grading logic:
  `ReviewEvalGrading.matchesExpected(_:scenario:)` checks a live run's logged
  `EvalResultRecord`s against a scenario's `expectedVerdict`; `MemoryEvalGrading.missingFacts`/
  `passed` check a live response's text against `factsThatMustSurvive` by case-insensitive
  substring presence.
- **`mountaineer/mountaineer/Evaluation/EvalHarness.swift`** (new) — `EvalHarness`, an
  `ObservableObject` that runs both corpora against real `LanguageModelSession`/
  `HikeAssistantService` instances and records graded results.
- **`mountaineer/mountaineer/Views/EvalHarnessView.swift`** (new) — a SwiftUI screen to run
  either corpus, pick the Pre-Execution Review arm, see per-scenario pass/fail, and export
  logged results. The entire file is wrapped in `#if DEBUG`.
- **`mountaineer/mountaineer/ContentView.swift`** (modified) — a 5th tab, `EvalHarnessView`,
  added behind `#if DEBUG` — compiled out of Release builds entirely, so it can never reach the
  App Store. Verified by building both configurations: **Debug build succeeds with the tab
  present; Release build succeeds with it compiled out.**
- **`mountaineer/mountaineerTests/EvalGradingTests.swift`** (new, 8 tests).

## How to actually run it

This only works on a real device with Apple Intelligence enabled — `SystemLanguageModel.default
.availability` is never `.available` in the Simulator, so none of this can be exercised from
where I'm working. To use it:

1. Build and run the app on your device in a **Debug** configuration (the default for a normal
   Xcode Run).
2. Open the new "Eval" tab (flask icon).
3. **Pre-Execution Review**: pick Baseline or Treatment, tap "Run corpus." Each of the 24
   `ReviewEvalCorpus` scenarios gets a fresh `LanguageModelSession` (so one scenario's tool calls
   never leak into another's grading), sends `scenario.userUtterance`, and checks whether the
   model's own tool call — not the hand-authored `argumentsJSON`, its *actual* choice — produced
   the expected verdict.
4. **Selective Memory**: tap "Run corpus." Each of the 9 `MemoryEvalScenario`s replays its
   scripted user turns into a real `HikeAssistantService`, then asks `probeQuestion` — in the
   *same* session for `.withinSession` scenarios, or in a **brand-new** `HikeAssistantService`
   instance for `.crossSession` ones (sharing no chat history at all — only whatever
   `AgentMemoryStore` persisted to disk survives), and grades the response against
   `factsThatMustSurvive`.
5. "Export logged tool-review results" writes `EvalResultLog`'s full export to
   `Application Support/EvalResults/` for pulling off the device.

## Why this needed a live harness rather than more unit tests

Pieces 1–5 unit-tested every *policy* in isolation: does the gate reach the right verdict given
hand-picked arguments (piece 1), does the wrapper skip a side effect on reject (piece 2), does
logging capture the right fields (piece 3), does the summarizer's message-splitting and prompt
stay correct (piece 4), does the persisted-memory store round-trip (piece 5). None of that can
tell you whether the *actual model*, given a free-text utterance, produces the tool calls the
corpus assumes, or whether its summaries and remembered facts genuinely retain what a probe
question needs. That gap is real and can only be closed by running the whole pipeline end to end
against Apple Intelligence — which is exactly what `EvalHarness` does, and exactly why it's the
one piece in this whole build-out that I cannot verify myself from this environment.

## Grading design choices worth knowing about

- **A `nil` review-match (model never called the expected tool) is tracked separately from a
  `false` match (called it, but with the wrong verdict).** These are genuinely different
  findings: the model might reasonably decide a different tool — or no tool — fits a given
  utterance better than the scenario's author assumed. Collapsing both into "fail" would hide
  that distinction from the eventual paper writeup.
- **Fact-presence grading is substring-based, not exact-match.** The live model's own phrasing of
  "Mount Rinjani" or "November 15th" will never match a corpus string character-for-character;
  grading asks whether the substance survived, not whether it was quoted. This is a real
  limitation for scenarios with more abstract required facts (piece 4/5's numeric and
  disambiguation cases were deliberately written with short, distinctive keywords — "35", "Ready",
  "Central Java" — for exactly this reason).
- **`EvalResultLog` and `AgentMemoryStore` are cleared before each scenario** so results from one
  scenario can never leak into another's grading — this matters more than it might seem, since
  both are otherwise-persistent, cross-call state by design (that's the whole point of piece 3's
  log and piece 5's store).

## Verification

Full test suite: **199 passed, 0 failed** (up from 191 after piece 5 — 8 new tests in
`EvalGradingTests`, covering the pure grading functions only, since the harness's actual model
calls can't run here). Ran via `xcodebuild test` on an iPhone 17 Simulator (iOS 26.5).

Additionally: `xcodebuild build` verified for **both** Debug (tab present, harness code compiled
in) and Release (tab and harness code compiled out entirely via `#if DEBUG`) configurations on the
same simulator — confirming the harness genuinely can't ship, without needing to inspect the
resulting binary by hand.

## What's honestly still open

- **Nothing in this harness has been run yet.** All 33 corpus scenarios (24 review + 9 memory)
  are ready to run, but doing so requires your own device with Apple Intelligence — that run, and
  whatever it finds, is the actual evaluation data the CFP submission needs, and is now something
  you can go do.
- **The CFP abstract's still-open citation question** (the "human-in-the-loop confirmation" claim
  that was flagged as unsourced during abstract drafting) is unrelated to this build-out and
  remains wherever it was left.
- **`agentic_flow_diagram.md`'s "8 tools" claim** is stale as of piece 5 (there are 9, including
  `rememberFact`) — noted there and again here in case it's useful to update alongside whatever
  the harness run finds.

## Summary of the whole build-out

| Piece | What it added | Tests after |
|---|---|---|
| 1 | Pre-Execution Review scenario corpus + `ToolCallReviewer` gate | 149 |
| 2 | Baseline/treatment toggle, `Reviewed*Tool` wrappers wired into `HikeAssistantService` | 159 |
| 3 | `EvalResultLog` — structured result recording + JSON export | 163 |
| 4 | Selective Memory corpus (within-session) + `SessionMemoryBudget`/`ConversationSummarizer` | 177 |
| 5 | Selective Memory corpus (cross-session) + `AgentMemoryStore`/`RememberFactTool` | 191 |
| 6 | `EvalHarness` + `EvalHarnessView` — runs both corpora live, on-device only | 199 |

All 7 items from the original gap table are now built: (a) test corpora for both techniques, (b)
a generalized review gate, (c) the baseline/treatment toggle, (d) result logging/export, (e)
within-session summarization, (f) cross-session persisted memory, (g) the on-device eval harness.
