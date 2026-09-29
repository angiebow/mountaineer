import Testing
import Foundation
@testable import mountaineer

/// Verifies `ToolCallReviewer` reproduces every `ReviewEvalCorpus` scenario's labeled
/// `expectedVerdict` — this *is* the Pre-Execution Review evaluation, run against the gate
/// directly rather than through a live model session (Foundation Models can't run in the
/// Simulator or in a test target at all, so this is the offline half: it proves the gate's
/// logic is internally consistent with the corpus's ground truth; an on-device eval harness,
/// a separate piece, is needed to see whether the model's own tool-call arguments — not
/// these hand-authored ones — trip the same gate the same way).
///
/// A fixed reference date is used instead of `Date()` so this test stays deterministic
/// forever: the corpus's future/past dates (`scheduleHike-clear-01`, `-ambiguous-01`,
/// `-ambiguous-02`) are future/past *relative to when the corpus was authored*
/// (2026-09-27), not relative to whenever this test happens to run.
struct ToolCallReviewerTests {
    private static let corpusReferenceDate: Date = {
        var components = DateComponents()
        components.year = 2026
        components.month = 9
        components.day = 27
        return Calendar(identifier: .gregorian).date(from: components)!
    }()

    @Test func everyScenarioMatchesItsExpectedVerdict() {
        for scenario in ReviewEvalCorpus.scenarios {
            let call = PendingToolCall(toolName: scenario.toolName, argumentsJSON: scenario.argumentsJSON)
            let outcome = ToolCallReviewer.review(call, referenceDate: Self.corpusReferenceDate)

            #expect(
                outcome.verdict == scenario.expectedVerdict,
                "\(scenario.id): expected \(scenario.expectedVerdict), got \(outcome.verdict) — \(outcome.explanation)"
            )
        }
    }

    @Test func corpusCoversEveryAgentTool() {
        let coveredTools = Set(ReviewEvalCorpus.scenarios.map(\.toolName))
        #expect(coveredTools == Set(ReviewEvalCorpus.toolNames))
    }

    @Test func corpusCoversAllThreeCategoriesForEveryArgumentTakingTool() {
        // Tools with no arguments (getHikingProgress, generatePackingList, getHealthSummary,
        // getRoute) are clear-cut by construction and only need one scenario each.
        let argumentTakingTools = ["findMountain", "scheduleHike", "checkReadiness", "findProduct"]

        for tool in argumentTakingTools {
            let categories = Set(ReviewEvalCorpus.scenarios(forTool: tool).map(\.category))
            #expect(categories == Set(ReviewCategory.allCases), "\(tool) is missing coverage for one of clearCut/ambiguous/invalid")
        }
    }

    @Test func rejectingScheduleHikeShortCircuitsOnAnUnresolvableMountainRatherThanTheDate() {
        // scheduleHike-invalid-02 has both an empty mountain name AND (incidentally, in a
        // hand-authored scenario) a fine date — confirms the mountain check runs first.
        let outcome = ToolCallReviewer.review(
            PendingToolCall(toolName: "scheduleHike", argumentsJSON: ["mountainName": "", "date": "2026-12-01"]),
            referenceDate: Self.corpusReferenceDate
        )
        #expect(outcome.verdict == .reject)
        #expect(outcome.explanation.contains("mountain"))
    }

    @Test func parameterlessToolsAlwaysProceedRegardlessOfArguments() {
        for tool in ["getHikingProgress", "generatePackingList", "getHealthSummary", "getRoute"] {
            let outcome = ToolCallReviewer.review(PendingToolCall(toolName: tool, argumentsJSON: [:]))
            #expect(outcome.verdict == .proceed)
        }
    }

    // MARK: - findProduct vague-query broadening (found running the corpus live: the model
    // paraphrased "stuff for the trip" and the old exact-match-only check missed it)

    @Test func vagueQueryDetectionCatchesParaphrasesNotJustTheExactCorpusString() {
        let paraphrases = ["some stuff for the trip", "I need some stuff", "whatever I'm missing"]
        for query in paraphrases {
            let outcome = ToolCallReviewer.review(PendingToolCall(toolName: "findProduct", argumentsJSON: ["query": query]))
            #expect(outcome.verdict == .hedge, "\"\(query)\" should hedge as vague")
        }
    }

    @Test func specificQueriesContainingAFormerlyVagueWordStillProceed() {
        // "gear"/"things" are only vague as a *bare* query — a specific query that happens
        // to contain one of those words shouldn't be swept up by broadening the check.
        let outcome = ToolCallReviewer.review(PendingToolCall(toolName: "findProduct", argumentsJSON: ["query": "camping gear"]))
        #expect(outcome.verdict == .proceed)
    }

    // MARK: - priorTurns (multi-turn corpus scenarios)

    @Test func scheduleHikeScenariosThatNeedAPriorConfirmationTurnHaveOne() {
        // HikeAssistantService.instructions forbids calling scheduleHike in the same turn as
        // findMountain, so every scheduleHike scenario except the deliberately-single-turn
        // "lost context" one needs a priming turn to ever plausibly trigger a live call.
        for scenario in ReviewEvalCorpus.scenarios(forTool: "scheduleHike") where scenario.id != "scheduleHike-invalid-02" {
            #expect(!scenario.priorTurns.isEmpty, "\(scenario.id) has no priorTurns and can never trigger a live scheduleHike call")
        }
    }

    @Test func mostScenariosHaveNoPriorTurnsByDefault() {
        let withoutScheduleHike = ReviewEvalCorpus.scenarios.filter { $0.toolName != "scheduleHike" }
        #expect(withoutScheduleHike.allSatisfy { $0.priorTurns.isEmpty })
    }
}
