import Testing
import Foundation
@testable import mountaineer

struct EvalReportFormatterTests {
    @Test func aReportWithNoResultsHasNoSectionHeaders() {
        let report = EvalReportFormatter.markdownReport(reviewResults: [], reviewArm: nil, memoryResults: [], repeatCount: 5)
        #expect(!report.contains("## Pre-Execution Review"))
        #expect(!report.contains("## Selective Memory"))
        #expect(report.contains("# Eval Harness Run"))
    }

    @Test func theReviewSectionIncludesTheArmAndEveryScenariosRow() {
        let results = [
            ReviewEvalRunResult(scenarioID: "findMountain-clear-01", toolName: "findMountain", expectedVerdict: .proceed, outcomes: [true, true, true, true, true], responses: Array(repeating: "Best match: Mount Kerinci", count: 5)),
            ReviewEvalRunResult(scenarioID: "findMountain-ambiguous-01", toolName: "findMountain", expectedVerdict: .hedge, outcomes: [true, false, nil, true, true], responses: Array(repeating: "Best match: Mount Semeru. Caution: also matches Gunung Semen.", count: 5)),
        ]
        let report = EvalReportFormatter.markdownReport(reviewResults: results, reviewArm: .treatment, memoryResults: [], repeatCount: 5)

        #expect(report.contains("arm: treatment"))
        #expect(report.contains("findMountain-clear-01"))
        #expect(report.contains("findMountain-ambiguous-01"))
        #expect(report.contains("100%"))
        #expect(report.contains("60%"))
        #expect(report.contains("Concern surfaced"))
        #expect(report.contains("5/5")) // findMountain-ambiguous-01's concern-surfaced count
    }

    @Test func theOverallReviewLineSumsAcrossAllScenarios() {
        let results = [
            ReviewEvalRunResult(scenarioID: "a", toolName: "findMountain", expectedVerdict: .proceed, outcomes: [true, true, true, true, true], responses: Array(repeating: "", count: 5)),
            ReviewEvalRunResult(scenarioID: "b", toolName: "findMountain", expectedVerdict: .proceed, outcomes: [false, false, false, false, false], responses: Array(repeating: "", count: 5)),
        ]
        let report = EvalReportFormatter.markdownReport(reviewResults: results, reviewArm: .baseline, memoryResults: [], repeatCount: 5)
        #expect(report.contains("Overall: 5/10 runs matched (50%)"))
    }

    @Test func theMemorySectionShowsLatestMissingFactsNotEarlierRuns() {
        let results = [
            MemoryEvalRunResult(scenarioID: "withinSession-mountain-and-date-recall", outcomes: [
                (response: "first", missingFacts: ["Rinjani"]),
                (response: "second", missingFacts: []),
            ]),
        ]
        let report = EvalReportFormatter.markdownReport(reviewResults: [], reviewArm: nil, memoryResults: results, repeatCount: 5)

        #expect(report.contains("withinSession-mountain-and-date-recall"))
        #expect(report.contains("1/2"))
        // The latest run passed (no missing facts), so "Rinjani" (from the first, earlier
        // run) must not appear as if it were still missing.
        #expect(!report.contains("| Rinjani |"))
    }

    @Test func aScenarioWithNoMissingFactsShowsAnEmDashNotABlankCell() {
        let results = [MemoryEvalRunResult(scenarioID: "s", outcomes: [(response: "all good", missingFacts: [])])]
        let report = EvalReportFormatter.markdownReport(reviewResults: [], reviewArm: nil, memoryResults: results, repeatCount: 5)
        #expect(report.contains("—"))
    }

    @Test func zeroRunsNeverDividesByZero() {
        let results = [ReviewEvalRunResult(scenarioID: "s", toolName: "findMountain", expectedVerdict: .proceed, outcomes: [], responses: [])]
        let report = EvalReportFormatter.markdownReport(reviewResults: results, reviewArm: .treatment, memoryResults: [], repeatCount: 5)
        #expect(report.contains("Overall: 0/0 runs matched (0%)"))
    }
}
