import Foundation

/// Formats `EvalHarness`'s in-memory run results into a Markdown report — the missing link
/// between an on-device run (whose pass rates only exist as `@Published` state in the app's
/// UI) and a reviewable file. Pure and fully unit-tested; `EvalHarness.exportMarkdownReport()`
/// is the thin, device-only wrapper that writes this string to a file and hands it to the
/// share sheet.
enum EvalReportFormatter {
    static func markdownReport(
        reviewResults: [ReviewEvalRunResult],
        reviewArm: EvalArm?,
        memoryResults: [MemoryEvalRunResult],
        repeatCount: Int,
        generatedAt: Date = Date()
    ) -> String {
        var lines: [String] = []
        let formatter = ISO8601DateFormatter()
        lines.append("# Eval Harness Run — \(formatter.string(from: generatedAt))")
        lines.append("")
        lines.append("Generated on-device by `EvalHarnessView` (Debug build only). Each scenario was run \(repeatCount) times; \"pass rate\" is not a single pass/fail but the fraction of those runs that matched the expected outcome — Foundation Models samples with some randomness, so a single run is not a reliable signal on its own.")
        lines.append("")

        if !reviewResults.isEmpty {
            lines.append("## Pre-Execution Review — arm: \(reviewArm?.rawValue ?? "unknown")")
            lines.append("")
            lines.append("`Concern surfaced` is the count whose final reply mentions the gate's concern in the user-facing text — this is the number to compare against the same scenario's report from the *other* arm; `Matched`/`Pass rate` reflect the gate's own verdict, which runs identically in both arms (see `ReviewEvalRunResult`'s doc comment) and is not itself the Baseline-vs-Treatment signal.")
            lines.append("")
            lines.append("| Scenario | Expected | Matched | Wrong verdict | Never called | Errored | Pass rate | Concern surfaced |")
            lines.append("|---|---|---|---|---|---|---|---|")
            for result in reviewResults {
                lines.append("| \(result.scenarioID) | \(result.expectedVerdict.rawValue) | \(result.matchedCount) | \(result.mismatchedCount) | \(result.neverCalledCount) | \(result.erroredCount) | \(percentString(result.passRate)) | \(result.concernSurfacedCount)/\(result.runs) |")
            }
            lines.append("")
            let totalMatched = reviewResults.reduce(0) { $0 + $1.matchedCount }
            let totalRuns = reviewResults.reduce(0) { $0 + $1.runs }
            let totalConcernSurfaced = reviewResults.reduce(0) { $0 + $1.concernSurfacedCount }
            lines.append("**Overall: \(totalMatched)/\(totalRuns) runs matched (\(percentString(safeRate(totalMatched, totalRuns)))); \(totalConcernSurfaced)/\(totalRuns) surfaced the gate's concern to the user (\(percentString(safeRate(totalConcernSurfaced, totalRuns))))**")
            lines.append("")
        }

        if !memoryResults.isEmpty {
            lines.append("## Selective Memory")
            lines.append("")
            lines.append("| Scenario | Passed | Pass rate | Latest run's missing facts |")
            lines.append("|---|---|---|---|")
            for result in memoryResults {
                let missing = result.latestOutcome?.missingFacts.joined(separator: ", ") ?? ""
                lines.append("| \(result.scenarioID) | \(result.passedCount)/\(result.runs) | \(percentString(result.passRate)) | \(missing.isEmpty ? "—" : missing) |")
            }
            lines.append("")
            let totalPassed = memoryResults.reduce(0) { $0 + $1.passedCount }
            let totalRuns = memoryResults.reduce(0) { $0 + $1.runs }
            lines.append("**Overall: \(totalPassed)/\(totalRuns) runs passed (\(percentString(safeRate(totalPassed, totalRuns))))**")
        }

        return lines.joined(separator: "\n")
    }

    private static func safeRate(_ count: Int, _ total: Int) -> Double {
        total == 0 ? 0 : Double(count) / Double(total)
    }

    private static func percentString(_ rate: Double) -> String {
        String(format: "%.0f%%", rate * 100)
    }
}
