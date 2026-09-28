# Eval framework, piece 5 — Selective Memory: cross-session persisted memory

Fifth piece of the evaluation build-out. Completes Selective Memory's two halves: piece 4 was
within-session (summarizing to fit one `LanguageModelSession`); this piece is cross-session
(facts that survive an app relaunch entirely, into a session that shares no chat history at all
with the one where the fact was learned).

## What this piece is

- **`mountaineer/mountaineer/Services/AgentMemoryStore.swift`** (new) — `AgentMemoryFact`
  (a fact + timestamp) and `AgentMemoryStore`, a file-backed store following the exact injectable-
  `directory` pattern `HikePhotoStore` already uses (`func(..., in directory: URL? =
  defaultDirectory())`) rather than a mutable static override, so tests never touch the real
  Application Support location. Capped at 20 facts (oldest dropped first), de-duplicates
  case-insensitively.
- **`mountaineer/mountaineer/Services/HikeAssistantTools.swift`** (modified) — added
  `RememberFactTool`, a 9th agent tool. This is a real, shipping tool now, not eval-only
  scaffolding — the model can call it in both the baseline and treatment arms of the Pre-Execution
  Review evaluation, since memory and tool-call review are separate concerns.
- **`mountaineer/mountaineer/Services/HikeAssistantService.swift`** (modified) —
  `tools(healthService:locationService:)` now includes `RememberFactTool()`; `instructions` gained
  a paragraph telling the model when to use it; instruction-building was refactored into a new
  pure static function, `composedInstructions(persistedFacts:conversationSummary:)`, used by
  `start()`, `send(_:)`, and `summarizeAndRestartSession()` alike, so persisted facts are folded
  into a session's instructions the same way in every code path that creates or refreshes one.
- **`mountaineer/mountaineer/Evaluation/MemoryEvalScenario.swift`** (modified) — added 3
  `.crossSession` scenarios to the corpus piece 4 started.
- **`mountaineer/mountaineerTests/AgentMemoryStoreTests.swift`** (new, 14 tests across 3 suites).

## Why a 9th tool, not automatic capture

"Selective Memory" implies the model *chooses* what's worth keeping, not a blanket policy that
persists everything or nothing. `RememberFactTool`'s description is deliberately narrow: gear
already owned, a recurring physical constraint, a standing preference — explicitly *not* a
one-off detail about the current hike, which `findMountain`/`scheduleHike`/`checkReadiness`
already cover. This mirrors how every other piece of this app's agent capability is expressed —
as a tool the model decides to call — rather than introducing a different mechanism (e.g. an
end-of-session hook that summarizes everything indiscriminately) just for this one feature.

## How cross-session recall actually works, end to end

1. During a conversation, the model calls `rememberFact` for something judged worth keeping.
   `AgentMemoryStore.remember(_:)` persists it to disk immediately (not just in memory), skipping
   it if a near-duplicate is already stored.
2. The app is closed, or the `HikeAssistantService` instance is torn down and a new one created.
3. On the next `start()`, `composedInstructions(persistedFacts:conversationSummary:)` is called
   with `AgentMemoryStore.all()` (fresh from disk) and `conversationSummary: nil` (a new instance
   has no rolling summary yet) — producing instructions that include every previously remembered
   fact, even though `messages` is empty and there is zero shared chat history with the earlier
   conversation.

This is a materially different (and harder) claim than piece 4's within-session summarization:
there is no summary and no "recent turns" window to fall back on for a fact that wasn't
explicitly persisted — cross-session recall only works for what the model chose to call
`rememberFact` for.

## Why the corpus's cross-session scenarios don't need to be long

Piece 4's `.withinSession` scenarios needed enough turns to plausibly cross
`SessionMemoryBudget`'s trigger threshold — that's what they're testing. The 3 new
`.crossSession` scenarios are short (2–6 turns) on purpose: they're not testing whether
something survives a token-budget squeeze, they're testing whether it survives a session boundary
at all, so scenario length isn't the relevant variable. Two test a single fact each (gear already
owned; a recurring physical constraint); the third deliberately states two unrelated facts far
apart in the same session, to catch a memory mechanism that only captures the most recent thing
mentioned rather than genuinely accumulating independent facts.

## What's verified, and what honestly isn't

Fully unit-tested: `AgentMemoryStore`'s full round-trip (remember → reload from a fresh call,
simulating a relaunch → forget/clear), de-duplication, the 20-fact cap dropping oldest-first,
`RememberFactTool` actually writing through to the store (both the "newly recorded" and "already
remembered" response branches), and `composedInstructions` ordering facts before the summary and
including every fact when there's more than one. The corpus's own self-checks from piece 4
(non-empty facts, facts present in the scripted turns) apply to the new scenarios too.

**Not verified, and can't be from here**: whether the live model, given the current
`instructions` guidance, actually calls `rememberFact` at the right moments in a real
conversation (all 3 corpus scenarios), and whether a brand-new session's answer to the
`probeQuestion` genuinely reflects what got persisted. Both require a real `LanguageModelSession`
on Apple Intelligence hardware and are the on-device eval harness's job — the same honest
limitation pieces 1–4 already carry.

## A side effect worth flagging

`agentic_flow_diagram.md` (from an earlier session) states "Eight of these services (🤖) are also
wrapped as agent tools" and lists exactly 8. That's now stale — there are 9 agent tools as of this
piece. I haven't touched that file, since it's Thread A documentation (the app's own architecture)
rather than part of this evaluation build-out; flagging it here so you can decide whether to
update it separately.

## Verification

Full test suite: **191 passed, 0 failed** (up from 177 after piece 4 — 14 new tests across
`AgentMemoryStoreTests`, `RememberFactToolTests`, and `ComposedInstructionsTests`). Ran via
`xcodebuild test` on an iPhone 17 Simulator (iOS 26.5). No regressions — `HikeAssistantService`'s
existing tool list grew by one entry but every existing baseline/treatment tool-name-parity
assertion (piece 2's `toolsFactoryUsesReviewedToolsOnlyInTreatment`, updated here from 8 to 9) still
holds.

## Next piece

The on-device eval harness — the piece that finally runs both corpora (`ReviewEvalCorpus`,
`MemoryEvalCorpus`) against a real `LanguageModelSession` and grades the results, rather than only
verifying the surrounding mechanism's logic in isolation. This can only be exercised on real Apple
Intelligence hardware, never in the Simulator.
