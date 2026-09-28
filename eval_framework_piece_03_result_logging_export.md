# Eval framework, piece 3 — result logging and export

Third piece of the evaluation build-out. Piece 2 made the gate actually run inside the live
agent; this piece makes what it decided durable and exportable, instead of only visible
transiently in the string a tool hands back to the model.

## What this piece is

- **`mountaineer/mountaineer/Evaluation/EvalResultLog.swift`** (new) —
  `EvalResultRecord` (a Codable row: timestamp, arm, tool name, arguments, verdict,
  explanation) and `EvalResultLog`, a simple in-memory log with `record`, `allRecords`,
  `clear`, `exportJSON() -> Data`, and `exportToDisk(directory:) -> URL`.
- **`mountaineer/mountaineer/Evaluation/ReviewedTools.swift`** (modified) — each of the 4
  `Reviewed*Tool` wrappers now calls `EvalResultLog.record(...)` right after computing its
  `ToolCallReviewer` outcome, before branching on the verdict.
- **`mountaineer/mountaineer/Evaluation/EvalConfiguration.swift`** (modified) — `EvalArm` is now
  `Codable` (needed so `EvalResultRecord.arm` can round-trip through JSON).
- **`mountaineer/mountaineerTests/EvalResultLogTests.swift`** (new, 4 tests).

## Why a plain array instead of a database

The evaluation's scale is dozens of scenarios per run, or one person's chat session — nowhere
near a volume that needs a database, an actor, or a queue. `EvalResultLog` is a static array,
matching how small pieces 1 and 2 stayed (a pure function and a `UserDefaults` flag,
respectively). It's not actor-isolated explicitly because every caller today
(`ReviewedTools.swift`) already runs on the main actor under this project's
`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` build setting — the same reason
`GetHealthSummaryTool`/`GetRouteTool` don't add their own synchronization either.

## What gets logged, and when

Every time a `Reviewed*Tool` runs (which only happens in the `.treatment` arm — see piece 2), it
appends one record with the arm, the tool name, the arguments it reviewed, and the verdict +
explanation `ToolCallReviewer` produced — *before* branching into reject/hedge/proceed behavior,
so a record exists even for calls whose real logic never ran (a `.reject`).

This means: a live conversation with the assistant running in treatment mode now leaves a durable
trail of every ambiguous or invalid tool-call attempt the gate caught, independent of whether the
conversation was part of a formal eval run or just someone using the app with the flag flipped on.

## Export

`exportJSON()` produces a pretty-printed, `ISO8601`-dated JSON array — the format an eval harness
(a later piece) or a person reviewing results by hand can diff against `ReviewEvalCorpus`'s ground
truth, or against a separately exported baseline run. `exportToDisk(directory:)` writes that same
JSON to `Application Support/EvalResults/results-<timestamp>.json` by default (an injectable
directory keeps tests off the real filesystem location), for pulling off the simulator or device —
the same on-disk-export shape `HikeSnapshotStore`/`HikePhotoStore` already use elsewhere in this
app, rather than inventing a new pattern.

## Verification

Full test suite: **163 passed, 0 failed** (up from 159 after piece 2 — 4 new tests). Ran via
`xcodebuild test` on an iPhone 17 Simulator (iOS 26.5).

One real bug caught during this process: my first test round-tripped the exported JSON through a
plain `JSONDecoder()` and failed with a `DecodingError.typeMismatch` on `timestamp` — the exporter
encodes dates as ISO8601 strings, but I'd forgotten to set the same `.iso8601` strategy on the
*decoding* side in the test. Fixed by matching the decoder's date strategy to the encoder's; this
was a test bug, not a bug in `EvalResultLog` itself, but worth noting since it's exactly the kind
of mismatch a real downstream consumer of this export (a Python analysis script, say) would hit if
it assumed a different date format without checking.

`EvalResultLogTests` covers: record/clear round-tripping, full-fidelity JSON export/decode,
disk export to an injected temp directory, and — the one that actually matters most — that calling
the live `Reviewed*Tool` wrappers (not a hand-built record) produces the correct logged verdict for
both a `.proceed` case (Kerinci) and a `.reject` case (an off-topic product query).

## Next piece

Selective Memory's first half: within-session summarization, so a long assistant chat session
degrades gracefully instead of hitting Foundation Models' fixed 4,096-token context window. Then
cross-session persisted agent memory. Then the on-device eval harness that ties all of this
together and actually runs `ReviewEvalCorpus` against a live model session.
