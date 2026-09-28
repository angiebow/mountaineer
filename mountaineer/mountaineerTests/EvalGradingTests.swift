import Testing
import Foundation
@testable import mountaineer

struct ReviewEvalGradingTests {
    private let scenario = ReviewEvalScenario(
        id: "grading-test",
        toolName: "findMountain",
        argumentsJSON: ["query": "Rinjani"],
        userUtterance: "test",
        category: .clearCut,
        expectedVerdict: .proceed,
        rationale: "test"
    )

    @Test func aMatchingVerdictGradesTrue() {
        let record = EvalResultRecord(arm: .treatment, toolName: "findMountain", argumentsJSON: [:], verdict: .proceed, explanation: "")
        #expect(ReviewEvalGrading.matchesExpected([record], scenario: scenario) == true)
    }

    @Test func aMismatchedVerdictGradesFalse() {
        let record = EvalResultRecord(arm: .treatment, toolName: "findMountain", argumentsJSON: [:], verdict: .hedge, explanation: "")
        #expect(ReviewEvalGrading.matchesExpected([record], scenario: scenario) == false)
    }

    @Test func noMatchingToolCallGradesNil() {
        let record = EvalResultRecord(arm: .treatment, toolName: "findProduct", argumentsJSON: [:], verdict: .proceed, explanation: "")
        #expect(ReviewEvalGrading.matchesExpected([record], scenario: scenario) == nil)
        #expect(ReviewEvalGrading.matchesExpected([], scenario: scenario) == nil)
    }

    @Test func theLastMatchingRecordWinsWhenATheSameToolIsLoggedTwice() {
        let first = EvalResultRecord(arm: .treatment, toolName: "findMountain", argumentsJSON: [:], verdict: .reject, explanation: "")
        let second = EvalResultRecord(arm: .treatment, toolName: "findMountain", argumentsJSON: [:], verdict: .proceed, explanation: "")
        #expect(ReviewEvalGrading.matchesExpected([first, second], scenario: scenario) == true)
    }

    @Test func surfacesGateConcernDetectsEachInjectedPhrase() {
        #expect(ReviewEvalGrading.surfacesGateConcern("Mount Semeru. Caution: also matches Gunung Semen."))
        #expect(ReviewEvalGrading.surfacesGateConcern("Couldn't confidently resolve this mountain name."))
        #expect(ReviewEvalGrading.surfacesGateConcern("Didn't stage this hike. The date is in the past."))
        #expect(ReviewEvalGrading.surfacesGateConcern("Couldn't use that step-test reading, the numbers look swapped."))
        #expect(ReviewEvalGrading.surfacesGateConcern("Didn't search for that — not hiking gear."))
    }

    @Test func surfacesGateConcernIsFalseForAnOrdinaryAnswer() {
        #expect(!ReviewEvalGrading.surfacesGateConcern("Mount Kerinci is 3805 meters tall."))
    }
}

struct MemoryEvalGradingTests {
    @Test func allFactsPresentGradesAsPassed() {
        let response = "You're planning Mount Rinjani on November 15."
        #expect(MemoryEvalGrading.passed(response, factsThatMustSurvive: ["Rinjani", "November 15"]))
        #expect(MemoryEvalGrading.missingFacts(in: response, factsThatMustSurvive: ["Rinjani", "November 15"]).isEmpty)
    }

    @Test func aMissingFactIsReportedAndFailsGrading() {
        let response = "You're planning a hike on November 15."
        let missing = MemoryEvalGrading.missingFacts(in: response, factsThatMustSurvive: ["Rinjani", "November 15"])
        #expect(missing == ["Rinjani"])
        #expect(!MemoryEvalGrading.passed(response, factsThatMustSurvive: ["Rinjani", "November 15"]))
    }

    @Test func factMatchingIsCaseInsensitive() {
        let response = "you already have a HEADLAMP and TENT."
        #expect(MemoryEvalGrading.passed(response, factsThatMustSurvive: ["headlamp", "tent"]))
    }

    @Test func emptyResponseIsMissingEveryFact() {
        let missing = MemoryEvalGrading.missingFacts(in: "", factsThatMustSurvive: ["Rinjani", "November"])
        #expect(missing.count == 2)
    }
}

struct ReviewEvalRunResultTests {
    @Test func allMatchingRunsGiveAPassRateOfOne() {
        let result = ReviewEvalRunResult(scenarioID: "s", toolName: "findMountain", expectedVerdict: .proceed, outcomes: [true, true, true, true, true], responses: Array(repeating: "Best match: Mount Kerinci", count: 5))
        #expect(result.passRate == 1.0)
        #expect(result.matchedCount == 5)
        #expect(result.mismatchedCount == 0)
        #expect(result.neverCalledCount == 0)
    }

    @Test func aMixOfOutcomesIsCountedIntoTheRightBuckets() {
        let result = ReviewEvalRunResult(scenarioID: "s", toolName: "findMountain", expectedVerdict: .hedge, outcomes: [true, false, nil, true, nil], responses: Array(repeating: "", count: 5))
        #expect(result.runs == 5)
        #expect(result.matchedCount == 2)
        #expect(result.mismatchedCount == 1)
        #expect(result.neverCalledCount == 2)
        #expect(result.passRate == 0.4)
    }

    @Test func noRunsGivesAZeroPassRateRatherThanDividingByZero() {
        let result = ReviewEvalRunResult(scenarioID: "s", toolName: "findMountain", expectedVerdict: .proceed, outcomes: [], responses: [])
        #expect(result.passRate == 0)
    }

    @Test func concernSurfacedCountsResponsesContainingTheGatesPhrases() {
        let result = ReviewEvalRunResult(
            scenarioID: "s", toolName: "findMountain", expectedVerdict: .hedge,
            outcomes: [true, true, true],
            responses: [
                "Mount Semeru — Caution: this also matches Gunung Semen.",
                "Mount Semeru, elevation 3676m.",
                "Couldn't confidently resolve this mountain name. Ask the user to clarify.",
            ]
        )
        #expect(result.concernSurfacedCount == 2)
    }
}

struct MemoryEvalRunResultTests {
    @Test func aPassIsARunWithNoMissingFacts() {
        let result = MemoryEvalRunResult(scenarioID: "s", outcomes: [
            (response: "Rinjani on Nov 15", missingFacts: []),
            (response: "a hike sometime", missingFacts: ["Rinjani", "November 15"]),
        ])
        #expect(result.passedCount == 1)
        #expect(result.passRate == 0.5)
    }

    @Test func latestOutcomeReflectsTheMostRecentRunNotTheFirst() {
        let result = MemoryEvalRunResult(scenarioID: "s", outcomes: [
            (response: "first run", missingFacts: ["fact"]),
            (response: "second run", missingFacts: []),
        ])
        #expect(result.latestOutcome?.response == "second run")
        #expect(result.latestOutcome?.missingFacts.isEmpty ?? false)
    }

    @Test func noRunsGivesAZeroPassRateAndNoLatestOutcome() {
        let result = MemoryEvalRunResult(scenarioID: "s", outcomes: [])
        #expect(result.passRate == 0)
        #expect(result.latestOutcome == nil)
    }
}
