# Eval framework, piece 4 — Selective Memory: test corpus + within-session summarization

Fourth piece of the evaluation build-out, and the first for the paper's second technique,
"Selective Memory." Mirrors piece 1's shape (a labeled test corpus alongside the actual
mechanism) but for memory instead of tool-call review.

## What this piece is

- **`mountaineer/mountaineer/Evaluation/MemoryEvalScenario.swift`** (new) — `MemoryEvalScenario`:
  a scripted conversation (`[ConversationTurn]`), a later `probeQuestion`, and
  `factsThatMustSurvive` — the specific names/dates/numbers a correct summary or answer has to
  retain, checked by keyword presence rather than exact wording. `MemoryScenarioScope`
  distinguishes `.withinSession` (this piece) from `.crossSession` (a later piece, once a
  persisted memory store exists) so both pieces share one corpus format. 6 scenarios, all
  `.withinSession` for now.
- **`mountaineer/mountaineer/Evaluation/SessionMemoryBudget.swift`** (new) — tracks estimated
  token usage against Foundation Models' fixed 4,096-token context window (Apple TN3193, the
  same source cited in the CFP abstract) and decides when a running conversation should be
  summarized.
- **`mountaineer/mountaineer/Evaluation/ConversationSummarizer.swift`** (new) — splits a
  conversation into an older portion to compress and a recent portion to keep verbatim, builds the
  summarization prompt, and calls the live model to produce the summary text.
- **`mountaineer/mountaineer/Services/HikeAssistantService.swift`** (modified) — `send(_:)` now
  checks `SessionMemoryBudget.shouldSummarize` before each new message and, if triggered, replaces
  the running session with a fresh one seeded with a rolling `conversationSummary` plus the most
  recent turns.
- **`mountaineer/mountaineerTests/SessionMemoryTests.swift`** (new, 14 tests across 3 suites).

## Why 6 scenarios, and why these ones

Each scenario targets a distinct way a memory mechanism can fail, not just "does it remember
something":

- **Mountain + date recall** (the baseline case) — facts stated once early, never repeated.
- **Numeric recall** (heart-rate readings) — tests that specific numbers, not just "a step test
  happened," survive.
- **Corrected-value recall** — the user changes a date mid-conversation before it's ever staged.
  A summary that captures the *first* value instead of the corrected one is worse than forgetting
  entirely, because it states the wrong answer with false confidence. The summarization prompt
  explicitly instructs "if something stated earlier was later corrected, keep only the corrected
  value" for exactly this reason.
- **Disambiguation recall** — directly downstream of `findMountain-ambiguous-02` in
  `ReviewEvalCorpus` (the real Merapi/Marapi tie from piece 1): once a user resolves which of two
  real peaks they mean, that resolution has to survive or the whole clarifying exchange was
  wasted.
- **Declined-suggestion recall** — a negative fact ("I don't need trekking poles, I have some") is
  easy for a summarizer to drop since nothing was *decided* to keep; losing it risks the assistant
  re-suggesting an item the user already dismissed.
- **A 14-turn, multi-topic conversation** — long enough to plausibly cross
  `SessionMemoryBudget`'s real trigger threshold, testing whether facts from the very first two
  turns survive being furthest from the "recent, kept verbatim" window by the time summarization
  fires.

A corpus self-check (`everyScenariosFactsThatMustSurviveActuallyAppearSomewhereInItsOwnTurns`)
verifies every claimed fact genuinely appears in its scenario's scripted turns — a guard against
a scenario that's accidentally testing nothing real (analogous to catching the mislabeled corpus
entries in piece 1's build).

## Why token budget is estimated, not exact

Foundation Models doesn't expose its on-device tokenizer to app code, so
`SessionMemoryBudget.estimatedTokens` uses a ~4-characters-per-token proxy (a standard rule of
thumb for English text) rather than an exact count. This deliberately errs toward
*overestimating* usage: summarizing a little earlier than strictly necessary only costs a shorter
recap, while summarizing too late risks a hard runtime failure when a session's transcript
actually exceeds the 4,096-token window. The trigger fires at 70% of budget, leaving headroom for
the summary text itself, the model's own instructions, and a few more turns before the true limit.

## How the live wiring works

`HikeAssistantService.send(_:)` checks the budget before every new message. When triggered,
`summarizeAndRestartSession()`:

1. Splits `messages` via `ConversationSummarizer.split` — everything except the last 4 turns goes
   into the "to summarize" bucket.
2. Calls the live model (via the *existing* session, before replacing it) with a prompt that folds
   in any prior summary, so repeated summarization rounds compound instead of only ever covering
   the latest chunk.
3. On success: stores the new summary, trims `messages` down to just the kept recent turns, and
   creates a **new** `LanguageModelSession` whose instructions include the summary text.
4. On failure: leaves the existing session and messages untouched. Losing older context on a
   transient hiccup is a smaller problem than losing the ability to respond to the user's current
   message at all — the next `send(_:)` call will simply try summarizing again.

## What's verified, and what honestly isn't

Fully unit-tested (pure logic, no model needed): the budget's trigger math, the message-splitting
logic (never drops or duplicates a message, keeps exactly the right count verbatim), the prompt
builder (asks for names/dates/numbers/corrections/declines, folds in a prior summary correctly),
and the corpus itself (every scenario well-formed, long enough to be a genuine summarization case).

**Not verified, and can't be from here**: whether the live on-device model, given
`ConversationSummarizer`'s prompt, actually produces a summary that retains
`factsThatMustSurvive` for any of the 6 scenarios. That requires a real `LanguageModelSession` on
real Apple Intelligence hardware — the same hard limitation `agentic_flow_diagram.md` already
documents for the rest of this agent. Grading that is the on-device eval harness's job (a later,
final piece).

## Verification

Full test suite: **177 passed, 0 failed** (up from 163 after piece 3 — 14 new tests across
`SessionMemoryBudgetTests`, `ConversationSummarizerTests`, and `MemoryEvalCorpusTests`). Ran via
`xcodebuild test` on an iPhone 17 Simulator (iOS 26.5). No regressions to `HikeAssistantService`'s
existing behavior — `send(_:)`'s early-exit and error-handling paths are unchanged; the only new
behavior (the summarization check) is a no-op for any conversation short of the trigger threshold,
which is every conversation this app's existing (untestable-live) code paths would have produced
before this piece.

## Next piece

Cross-session persisted agent memory — the second half of Selective Memory, extending
`MemoryEvalCorpus` with `.crossSession` scenarios and adding the store itself (something that
survives past a single `LanguageModelSession`/app launch, unlike `conversationSummary`, which lives
only as long as `HikeAssistantService` does). After that: the on-device eval harness that actually
runs both corpora against a live model session and grades the results.
