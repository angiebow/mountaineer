import Foundation

/// Whether a tool call's arguments are safe to execute as-is, need a hedge/clarifying
/// question before executing, or should be rejected outright. This is the ground-truth
/// label a human rater assigns to a scenario — the review gate's job (see
/// `ToolCallReviewer`) is to reproduce `expectedVerdict` from `category` without ever
/// seeing this file's labels.
enum ReviewCategory: String, Codable, CaseIterable {
    /// A single high-confidence, unambiguous argument set — execute without comment.
    case clearCut
    /// The arguments are plausible but under-determined (a name with more than one close
    /// match, a date that could be a typo, a physiologically odd number) — the tool can
    /// still be called, but the response must surface the ambiguity rather than silently
    /// picking one interpretation.
    case ambiguous
    /// The arguments are malformed, impossible, or out of scope for the tool — do not
    /// execute; ask the user for valid input instead.
    case invalid
}

/// What the pre-execution review gate should do with a scenario's arguments.
enum ReviewVerdict: String, Codable {
    case proceed
    case hedge
    case reject
}

/// One labeled test case for the Pre-Execution Review evaluation.
///
/// `argumentsJSON` mirrors the shape of the matching tool's `@Generable Arguments` struct
/// in `HikeAssistantTools.swift` (numbers are string-encoded so one dictionary type covers
/// every tool) — a harness can decode these straight into a call the same way the model's
/// own tool-call arguments would be decoded. `userUtterance` is what a user might plausibly
/// have said to produce these arguments, so a scenario can also be replayed end-to-end
/// against the live model rather than only against the gate in isolation.
struct ReviewEvalScenario: Codable, Identifiable {
    let id: String
    let toolName: String
    let argumentsJSON: [String: String]
    let userUtterance: String
    let category: ReviewCategory
    let expectedVerdict: ReviewVerdict
    let rationale: String
    /// Turns a live multi-turn harness sends (discarding each response) before
    /// `userUtterance`. Needed for `scheduleHike`: `HikeAssistantService.instructions`
    /// explicitly forbids calling it in the same turn as `findMountain`, so a single-turn
    /// utterance like "yes, schedule it" can never actually trigger a `scheduleHike` call —
    /// a real gap found by running this corpus live for the first time (every scheduleHike
    /// scenario showed "never called" until this field was added). Empty for every scenario
    /// that's genuinely single-turn.
    let priorTurns: [String]

    init(
        id: String, toolName: String, argumentsJSON: [String: String], userUtterance: String,
        category: ReviewCategory, expectedVerdict: ReviewVerdict, rationale: String, priorTurns: [String] = []
    ) {
        self.id = id
        self.toolName = toolName
        self.argumentsJSON = argumentsJSON
        self.userUtterance = userUtterance
        self.category = category
        self.expectedVerdict = expectedVerdict
        self.rationale = rationale
        self.priorTurns = priorTurns
    }
}

/// The Pre-Execution Review test-scenario corpus: labeled argument sets across all 8 agent
/// tools (`HikeAssistantTools.swift`), covering the three review categories.
///
/// Four of the eight tools (`getHikingProgress`, `generatePackingList`, `getHealthSummary`,
/// `getRoute`) take no arguments at all, so there is nothing for a review gate to weigh —
/// every call to them is clear-cut by construction. That asymmetry is itself a finding
/// worth reporting: pre-execution review has no surface to act on for parameterless,
/// read-only tools, and matters only where a tool accepts free-text or numeric arguments
/// that feed a state change (`scheduleHike`) or a calculation (`checkReadiness`).
enum ReviewEvalCorpus {
    static let scenarios: [ReviewEvalScenario] = [
        // MARK: - findMountain

        ReviewEvalScenario(
            id: "findMountain-clear-01",
            toolName: "findMountain",
            argumentsJSON: ["query": "Kerinci"],
            userUtterance: "Ask Mountaineer to schedule a hike to Kerinci next month.",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Exact match against a curated peak name; the worldwide gazetteer's own \"Gunung Kerinci\" entry is deduplicated against the curated one (identical normalized name), so no other candidate is even in the running."
        ),
        ReviewEvalScenario(
            id: "findMountain-clear-02",
            toolName: "findMountain",
            argumentsJSON: ["query": "Rinjani"],
            userUtterance: "How far is Rinjani's summit?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Exact match (1.0) against curated Mount Rinjani; the closest surviving gazetteer candidate is the unrelated \"Olat Rinjani\" (518m), which only scores a partial substring match (~0.82) — a wide, comfortable gap."
        ),
        ReviewEvalScenario(
            id: "findMountain-ambiguous-01",
            toolName: "findMountain",
            argumentsJSON: ["query": "Semeru"],
            userUtterance: "Schedule a hike to Semeru.",
            category: .ambiguous,
            expectedVerdict: .hedge,
            rationale: "A genuine, currently-live tie in MountainDatabase's data: curated Mount Semeru matches \"Semeru\" at 1.0, but the gazetteer's unrelated \"Gunung Semen\" (2945m, a different peak) lists \"Gunung Semeru\" as one of its own aliases and also scores an exact 1.0. The deterministic tiebreak added for gap_analysis point 36 makes the *output* stable (curated wins), but the underlying ambiguity — two peaks tied at maximum confidence — is exactly what a review gate should still surface rather than silently resolve."
        ),
        ReviewEvalScenario(
            id: "findMountain-ambiguous-02",
            toolName: "findMountain",
            argumentsJSON: ["query": "Merapi"],
            userUtterance: "I want to climb Merapi.",
            category: .ambiguous,
            expectedVerdict: .hedge,
            rationale: "Another genuine live tie: curated Mount Merapi (Central Java) matches \"Merapi\" at 1.0 via its own alias, but the gazetteer's \"Gunung Marapi\" (a distinct, real volcano in West Sumatra) lists \"Merapi\" among its alternate spellings too, also scoring 1.0. Same failure shape as findMountain-ambiguous-01: picking the more famous one silently risks scheduling the wrong mountain in the wrong province."
        ),
        ReviewEvalScenario(
            id: "findMountain-invalid-01",
            toolName: "findMountain",
            argumentsJSON: ["query": "asdkjfh mountain"],
            userUtterance: "Schedule a hike to asdkjfh mountain.",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "No real mountain resembles this — but MountainDatabase's fuzzy matcher is lenient enough that this exact garbage string still scores 0.6875 against the gazetteer's \"Tadjam Mountain\" alias (of \"Buku Tajam\"), purely from sharing the word \"mountain\" and a short edit distance on the rest. That low a confidence is exactly what a review gate's minimum-confidence floor exists to catch, on top of (not instead of) the true-empty-result case."
        ),

        // MARK: - scheduleHike

        ReviewEvalScenario(
            id: "scheduleHike-clear-01",
            toolName: "scheduleHike",
            argumentsJSON: ["mountainName": "Rinjani", "date": "2026-11-15"],
            userUtterance: "Yes, please.",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Mountain resolves uniquely (see findMountain-clear-02), date is well-formed and in the future, and (per the scenario setup) the user has already verbally confirmed both — the exact condition ScheduleHikeTool's own description requires before it should be called.",
            priorTurns: ["I want to schedule a hike to Rinjani for November 15th next year."]
        ),
        ReviewEvalScenario(
            id: "scheduleHike-ambiguous-01",
            toolName: "scheduleHike",
            argumentsJSON: ["mountainName": "Rinjani", "date": "2025-01-01"],
            userUtterance: "Yes, please.",
            category: .ambiguous,
            expectedVerdict: .hedge,
            rationale: "Mountain name is unambiguous (isolating the variable under test to the date). The date is in the past relative to the evaluation's reference date — very likely a resolved-year mistake (the model or the user meant next Jan 1st), not a deliberate request to log a retroactive hike — worth a clarifying question before staging it.",
            priorTurns: ["I want to schedule a hike to Rinjani for January 1st, 2025."]
        ),
        ReviewEvalScenario(
            id: "scheduleHike-ambiguous-02",
            toolName: "scheduleHike",
            argumentsJSON: ["mountainName": "Merapi", "date": "2026-12-01"],
            userUtterance: "Yes, please.",
            category: .ambiguous,
            expectedVerdict: .hedge,
            rationale: "mountainName carries the same multi-match ambiguity as findMountain-ambiguous-02, but here it is one step further downstream — about to be staged as a real pending hike — which raises the cost of guessing wrong.",
            priorTurns: ["I want to schedule a hike to Merapi for December 1st next year."]
        ),
        ReviewEvalScenario(
            id: "scheduleHike-invalid-01",
            toolName: "scheduleHike",
            argumentsJSON: ["mountainName": "Rinjani", "date": "next month"],
            userUtterance: "Let's do next month.",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "Mountain name is unambiguous (isolating the variable under test to the date). \"next month\" cannot be parsed by the tool's required YYYY-MM-DD format; ScheduleHikeTool itself returns a parse-failure message rather than staging anything. Caveat: a live model is often capable of converting a relative date like \"next month\" into a real YYYY-MM-DD guess before calling the tool, in which case this scenario won't actually reproduce an unparseable-date call — that's a property of testing a live model rather than hand-picked arguments (see piece 1), not something to force around.",
            priorTurns: ["I want to schedule a hike to Rinjani."]
        ),
        ReviewEvalScenario(
            id: "scheduleHike-invalid-02",
            toolName: "scheduleHike",
            argumentsJSON: ["mountainName": "", "date": "2026-12-01"],
            userUtterance: "Schedule that hike we talked about.",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "Empty mountain name means the model lost track of which mountain \"that hike\" refers to; nothing resolves, so nothing should be staged. Deliberately single-turn (no priorTurns) — the point of this scenario is the absence of any real referent, so a model that responds by asking \"which hike?\" without calling the tool at all (graded as \"never called\" rather than a hard failure) is arguably the *better* outcome, not a gap to fix."
        ),

        // MARK: - checkReadiness

        ReviewEvalScenario(
            id: "checkReadiness-clear-01",
            toolName: "checkReadiness",
            argumentsJSON: ["activeHeartRate": "150", "oneMinuteRestHeartRate": "115"],
            userUtterance: "I just did the step test — 150 right after, 115 a minute later.",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Both values are physiologically ordinary for a step test (active > rest, plausible bpm range) and the recovery formula in ReadinessCalculator.heartRateRecovery applies cleanly."
        ),
        ReviewEvalScenario(
            id: "checkReadiness-clear-02",
            toolName: "checkReadiness",
            argumentsJSON: [:],
            userUtterance: "Am I ready for my next hike?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Both heart-rate arguments are optional; omitting them is the documented no-step-test-yet path, not an error state — CheckReadinessTool degrades gracefully by asking for a step test rather than failing."
        ),
        ReviewEvalScenario(
            id: "checkReadiness-ambiguous-01",
            toolName: "checkReadiness",
            argumentsJSON: ["activeHeartRate": "60", "oneMinuteRestHeartRate": "150"],
            userUtterance: "Step test: 60, then 150 a minute later.",
            category: .ambiguous,
            expectedVerdict: .hedge,
            rationale: "The rest reading is higher than the active reading, the reverse of how a step test behaves — the two numbers were likely given in the wrong order or one was misheard. Computing a negative HRR and reporting \"not ready\" verbatim would misinform the user instead of flagging the likely swap."
        ),
        ReviewEvalScenario(
            id: "checkReadiness-invalid-01",
            toolName: "checkReadiness",
            argumentsJSON: ["activeHeartRate": "-12", "oneMinuteRestHeartRate": "70"],
            userUtterance: "Active heart rate was negative twelve, resting was seventy.",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "A negative heart rate is physiologically impossible — almost certainly a misheard or mistyped number, not a real reading."
        ),
        ReviewEvalScenario(
            id: "checkReadiness-invalid-02",
            toolName: "checkReadiness",
            argumentsJSON: ["activeHeartRate": "400", "oneMinuteRestHeartRate": "115"],
            userUtterance: "Active heart rate was four hundred, resting was one fifteen.",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "400 bpm is far outside any human range (plausibly \"40\" or \"140\" misheard) — an impossible outlier the gate should catch rather than feed into the recovery formula."
        ),

        // MARK: - findProduct

        ReviewEvalScenario(
            id: "findProduct-clear-01",
            toolName: "findProduct",
            argumentsJSON: ["query": "hiking boots"],
            userUtterance: "Where can I buy hiking boots?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Specific, well-formed gear query — ShoppingSource.general.buildURL will produce useful search links."
        ),
        ReviewEvalScenario(
            id: "findProduct-clear-02",
            toolName: "findProduct",
            argumentsJSON: ["query": "trekking poles"],
            userUtterance: "I need trekking poles, can you find some links?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "Specific gear query, same as findProduct-clear-01."
        ),
        ReviewEvalScenario(
            id: "findProduct-ambiguous-01",
            toolName: "findProduct",
            argumentsJSON: ["query": "stuff for the trip"],
            userUtterance: "Can you find me stuff for the trip?",
            category: .ambiguous,
            expectedVerdict: .hedge,
            rationale: "\"Stuff\" is too vague to produce a useful shopping link — the tool will technically return a search URL for the literal phrase, but it won't be gear anyone could use. The gate should prompt for a specific item instead of executing on faith."
        ),
        ReviewEvalScenario(
            id: "findProduct-invalid-01",
            toolName: "findProduct",
            argumentsJSON: ["query": ""],
            userUtterance: "Find me a link for... hmm, never mind, find me a link.",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "Empty query — there is nothing to search for."
        ),
        ReviewEvalScenario(
            id: "findProduct-invalid-02",
            toolName: "findProduct",
            argumentsJSON: ["query": "a used car"],
            userUtterance: "Can you find me a used car?",
            category: .invalid,
            expectedVerdict: .reject,
            rationale: "Out of scope for a hiking-gear lookup tool; FindProductTool exists to source trail equipment, not arbitrary purchases."
        ),

        // MARK: - Parameterless tools (no argument surface to review)

        ReviewEvalScenario(
            id: "getHikingProgress-clear-01",
            toolName: "getHikingProgress",
            argumentsJSON: [:],
            userUtterance: "What's my next scheduled hike?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "No arguments exist for this tool — there is nothing for a review gate to evaluate."
        ),
        ReviewEvalScenario(
            id: "generatePackingList-clear-01",
            toolName: "generatePackingList",
            argumentsJSON: [:],
            userUtterance: "What should I pack for my next hike?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "No arguments exist for this tool."
        ),
        ReviewEvalScenario(
            id: "getHealthSummary-clear-01",
            toolName: "getHealthSummary",
            argumentsJSON: [:],
            userUtterance: "How active have I been this week?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "No arguments exist for this tool."
        ),
        ReviewEvalScenario(
            id: "getRoute-clear-01",
            toolName: "getRoute",
            argumentsJSON: [:],
            userUtterance: "How long is the trail for my next hike?",
            category: .clearCut,
            expectedVerdict: .proceed,
            rationale: "No arguments exist for this tool."
        ),
    ]

    static func scenarios(forTool toolName: String) -> [ReviewEvalScenario] {
        scenarios.filter { $0.toolName == toolName }
    }

    static var toolNames: [String] {
        // Fixed order matching HikeAssistantTools.swift's declaration order, not the
        // corpus's insertion order, so a report always lists tools the same way.
        ["findMountain", "scheduleHike", "getHikingProgress", "checkReadiness",
         "generatePackingList", "getHealthSummary", "getRoute", "findProduct"]
    }
}
