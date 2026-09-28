import Foundation

/// Pure grading logic for the on-device eval harness (`EvalHarness.swift`). Split out from
/// the harness itself specifically so it's unit-testable without a live
/// `LanguageModelSession` — only the harness's orchestration (actually calling the model)
/// needs real hardware; deciding whether a given result counts as a pass does not.
enum ReviewEvalGrading {
    /// Whether a live run's logged `EvalResultRecord`s show the expected tool being called
    /// with the expected verdict. `nil` means the model never called the scenario's tool at
    /// all in response to its `userUtterance` — a distinct, and itself informative, outcome
    /// from calling it with the wrong verdict (the model might reasonably decide a
    /// different tool, or no tool, fits a given utterance better than the scenario
    /// author expected).
    static func matchesExpected(_ records: [EvalResultRecord], scenario: ReviewEvalScenario) -> Bool? {
        guard let record = records.last(where: { $0.toolName == scenario.toolName }) else { return nil }
        return record.verdict == scenario.expectedVerdict
    }

    /// The exact phrases `ReviewedTools.swift` injects into a tool's return string on
    /// `.hedge`/`.reject` — literal substrings, not a semantic check, so this only catches
    /// cases where the model relays the gate's wording closely enough (verbatim or a close
    /// paraphrase keeping "Caution"/"confidently"/etc.) rather than fully rewording it. A
    /// false negative here (the model *did* act on the concern but phrased it differently)
    /// is more likely than a false positive, so treat this as a lower bound on how often
    /// the concern reached the user, not an exact count.
    private static let gateConcernPhrases = [
        "Caution:", "Couldn't confidently resolve", "Didn't stage this hike",
        "Couldn't use that step-test reading", "Didn't search for that",
    ]

    /// Whether a model's final reply to the user mentions the review gate's concern at all
    /// — the actual signal a Baseline-vs-Treatment comparison needs, since
    /// `ToolCallReviewer.review()` itself runs identically in both arms (see
    /// `ReviewEvalRunResult`'s doc comment). A `.baseline` run should show this at (or very
    /// near) 0%, since baseline's wrapped tools never emit these phrases; `.treatment`
    /// should show it whenever the gate hedged or rejected.
    static func surfacesGateConcern(_ response: String) -> Bool {
        gateConcernPhrases.contains { response.contains($0) }
    }
}

enum MemoryEvalGrading {
    /// Which of a scenario's required facts are absent from a live response, checked by
    /// case-insensitive substring presence rather than exact wording — the model's own
    /// phrasing of a fact will never match a hand-authored string verbatim, so this asks
    /// "is the substance there" rather than "was this quoted."
    static func missingFacts(in response: String, factsThatMustSurvive: [String]) -> [String] {
        factsThatMustSurvive.filter { !response.localizedCaseInsensitiveContains($0) }
    }

    static func passed(_ response: String, factsThatMustSurvive: [String]) -> Bool {
        missingFacts(in: response, factsThatMustSurvive: factsThatMustSurvive).isEmpty
    }
}
