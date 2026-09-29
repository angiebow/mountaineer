import Foundation
import FoundationModels
import Combine

/// One `ReviewEvalCorpus` scenario's outcome across `EvalHarness.repeatCount` live runs
/// against the on-device model — as opposed to `ToolCallReviewer` tested directly (piece 1),
/// this exercises the whole pipeline: the model reads `scenario.userUtterance`, decides
/// whether and how to call `scenario.toolName` itself, and (in the `.treatment` arm) that
/// call passes through the real review gate.
///
/// A single run's pass/fail is not a trustworthy number on its own — Foundation Models
/// samples with some randomness, so the same utterance can produce a different tool choice
/// or different extracted arguments from one run to the next, especially for the corpus's
/// ambiguous/invalid scenarios, which are hard by design. `outcomes` holds one result per
/// repeated run so `passRate` reports a rate instead of a single noisy sample.
///
/// `matchedExpectedVerdict` alone is **not** the helpfulness/harmfulness signal the CFP
/// evaluation needs: `ToolCallReviewer.review()` runs identically regardless of arm (see
/// `ReviewedTools.swift`), so the verdict-matches-ground-truth rate mostly re-tests whether
/// the gate agrees with a human judge when fed the model's own real arguments — a valid
/// generalization of piece 1's hand-picked-argument test, but not itself proof that
/// `.treatment` changed anything the user actually saw. `responses` (the model's final
/// reply text for each run) is what a Baseline-vs-Treatment comparison actually has to
/// inspect: does the reply surface the gate's concern in `.treatment` but not in
/// `.baseline`, for the same scenario.
struct ReviewEvalRunResult: Identifiable {
    let id = UUID()
    let scenarioID: String
    let toolName: String
    let expectedVerdict: ReviewVerdict
    /// One entry per run: `true` (matched), `false` (called the tool, wrong verdict), or
    /// `nil` (never called this scenario's tool at all that run).
    let outcomes: [Bool?]
    /// The model's final reply text for each run, same order as `outcomes`.
    let responses: [String]
    /// One entry per run, same order as `outcomes`: the error description when the model
    /// session threw (guardrail block, context overflow, timeout…), nil otherwise. Empty when
    /// the caller doesn't track errors. Without this, a failed session looked identical to
    /// "the model chose not to call the tool".
    var errors: [String?] = []

    var runs: Int { outcomes.count }
    var erroredCount: Int { errors.compactMap { $0 }.count }
    var matchedCount: Int { outcomes.filter { $0 == true }.count }
    var mismatchedCount: Int { outcomes.filter { $0 == false }.count }
    var neverCalledCount: Int {
        outcomes.indices.filter { outcomes[$0] == nil && (errors.indices.contains($0) ? errors[$0] == nil : true) }.count
    }
    var passRate: Double { runs == 0 ? 0 : Double(matchedCount) / Double(runs) }
    /// How many runs' final replies mention the gate's concern in the user-facing text —
    /// see `ReviewEvalGrading.surfacesGateConcern(_:)`. This is the number that should
    /// differ between a `.baseline` and `.treatment` report of the same scenario; the
    /// verdict-based counts above should not.
    var concernSurfacedCount: Int { responses.filter(ReviewEvalGrading.surfacesGateConcern).count }
}

/// One `MemoryEvalScenario` outcome across `EvalHarness.repeatCount` live runs: the scripted
/// turns were sent to a real session (or, for `.crossSession`, a real session followed by an
/// entirely fresh one), the probe question was asked, and each run's response is graded
/// against `factsThatMustSurvive`. See `ReviewEvalRunResult`'s doc comment for why this is
/// repeated rather than run once.
struct MemoryEvalRunResult: Identifiable {
    let id = UUID()
    let scenarioID: String
    /// One entry per run: the response text and which required facts were missing from it
    /// (empty means that run passed).
    let outcomes: [(response: String, missingFacts: [String])]

    var runs: Int { outcomes.count }
    var passedCount: Int { outcomes.filter { $0.missingFacts.isEmpty }.count }
    var passRate: Double { runs == 0 ? 0 : Double(passedCount) / Double(runs) }
    /// The most recent run's response and missing facts, shown in the UI as a representative
    /// example alongside the aggregate pass rate.
    var latestOutcome: (response: String, missingFacts: [String])? { outcomes.last }
}

/// Wraps a tool with no review surface (the 4 parameterless tools, and `rememberFact`) so
/// the harness can tell "the model never called this tool" apart from "the model called it,
/// but nothing logs that fact" — a real gap found running the corpus live for the first
/// time: `ReviewEvalCorpus`'s `getHikingProgress-clear-01` etc. always showed "never called"
/// even when the model plausibly did call them, simply because only the 4 `Reviewed*Tool`s
/// write to `EvalResultLog`. Always logs `.proceed` (there is nothing to review), then
/// forwards to the wrapped tool unchanged — this never alters behavior, only visibility.
struct LoggingOnlyTool<Base: Tool>: Tool where Base.Arguments: Generable {
    let base: Base
    let arm: EvalArm
    var name: String { base.name }
    var description: String { base.description }
    typealias Arguments = Base.Arguments

    func call(arguments: Arguments) async throws -> Base.Output {
        EvalResultLog.record(EvalResultRecord(arm: arm, toolName: name, argumentsJSON: [:], verdict: .proceed, explanation: "No arguments to review."))
        return try await base.call(arguments: arguments)
    }
}

/// Runs both evaluation corpora against a live `LanguageModelSession` and records graded
/// results. This is the one piece of the evaluation framework that can *only* run on real
/// Apple Intelligence hardware — `SystemLanguageModel.default.availability` is never
/// `.available` in the Simulator, so nothing here can be exercised by this project's test
/// target. Everything it depends on (`ToolCallReviewer`, `ConversationSummarizer`,
/// `AgentMemoryStore`, and the grading logic in `EvalGrading.swift`) is unit-tested on its
/// own; this class is the thin, necessarily unverified-until-run-on-device glue that finally
/// puts them in front of the real model.
///
/// Reachable on-device via `EvalHarnessView`, wired into `ContentView` behind `#if DEBUG` —
/// it never ships in a release build.
@MainActor
final class EvalHarness: ObservableObject {
    /// How many times each scenario is run before its pass rate is reported. 5 was chosen
    /// as a practical balance: enough to distinguish "consistently correct" from "correct
    /// about half the time" without making a full corpus run (24 review + 9 memory
    /// scenarios, each needing its own live model call(s)) prohibitively slow on-device.
    static let repeatCount = 5

    @Published private(set) var reviewResults: [ReviewEvalRunResult] = []
    @Published private(set) var memoryResults: [MemoryEvalRunResult] = []
    @Published private(set) var lastReviewArm: EvalArm?
    @Published private(set) var isRunning = false
    @Published private(set) var statusMessage: String?
    @Published var reportFileURL: URL?

    private let healthService: HealthService
    private let locationService: LocationService

    init(healthService: HealthService, locationService: LocationService) {
        self.healthService = healthService
        self.locationService = locationService
    }

    var modelAvailability: SystemLanguageModel.Availability {
        SystemLanguageModel.default.availability
    }

    func exportLoggedResults() {
        do {
            let url = try EvalResultLog.exportToDisk()
            statusMessage = "Exported to \(url.lastPathComponent)"
        } catch {
            statusMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    /// Writes `EvalReportFormatter.markdownReport(...)` for whatever's currently in
    /// `reviewResults`/`memoryResults` to a temp `.md` file and sets `reportFileURL`, which
    /// `EvalHarnessView` hands to a `ShareLink` — AirDrop it to a Mac, save to Files, or send
    /// it however's convenient, so the run's results exist as a file that can actually be
    /// reviewed and turned into documentation, not just something visible in this screen's
    /// list while the app happens to be open.
    func exportMarkdownReport() {
        let report = EvalReportFormatter.markdownReport(
            reviewResults: reviewResults,
            reviewArm: lastReviewArm,
            memoryResults: memoryResults,
            repeatCount: Self.repeatCount
        )

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate, .withColonSeparatorInTime]
        let filename = "eval-report-\(formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")).md"

        // Documents (not the temporary directory) so the report is part of the app's data
        // container and can be pulled straight off the device over the same USB/network
        // connection Xcode already uses (`devicectl device copy from --domain-type
        // appDataContainer`), instead of requiring AirDrop/the share sheet every time.
        // ShareLink (below, via reportFileURL) still works from this location too — it's a
        // fallback, not a replacement.
        guard let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            statusMessage = "Report export failed: no Documents directory."
            return
        }
        let url = documentsURL.appendingPathComponent(filename)

        do {
            try report.write(to: url, atomically: true, encoding: .utf8)
            reportFileURL = url
            statusMessage = "Report saved: \(filename)"
        } catch {
            statusMessage = "Report export failed: \(error.localizedDescription)"
        }
    }

    /// Runs every `ReviewEvalCorpus` scenario `Self.repeatCount` times each, in the given
    /// arm — one fresh session per run, so no run's tool calls leak into another's grading.
    ///
    /// Deliberately does **not** call `HikeAssistantService.tools(...)` — that factory gives
    /// `.baseline` the plain, unwrapped tools (correct for the shipped app: zero eval
    /// overhead for a real user, who is never running an eval), but those never call
    /// `ToolCallReviewer` or write to `EvalResultLog` at all, which would make every
    /// `.baseline` scenario grade as "tool never called" regardless of what the model
    /// actually did — not a real result, just a blind spot. Instead this builds the tool
    /// list directly out of the `Reviewed*Tool`s for *both* arms, so `.baseline` runs still
    /// observe and log what the gate would have said (without letting it change the tool's
    /// real output — see `ReviewedTools.swift`'s doc comment) and a baseline run is
    /// genuinely comparable to a treatment run of the same scenario.
    func runReviewCorpus(arm: EvalArm) async {
        guard case .available = modelAvailability else {
            statusMessage = "Apple Intelligence isn't available on this device/session."
            return
        }

        isRunning = true
        defer { isRunning = false }
        reviewResults = []
        lastReviewArm = arm

        let tools: [any FoundationModels.Tool] = [
            ReviewedFindMountainTool(arm: arm),
            ReviewedScheduleHikeTool(arm: arm),
            ReviewedCheckReadinessTool(arm: arm),
            ReviewedFindProductTool(arm: arm),
            LoggingOnlyTool(base: GetHikingProgressTool(), arm: arm),
            LoggingOnlyTool(base: GeneratePackingListTool(), arm: arm),
            LoggingOnlyTool(base: GetHealthSummaryTool(healthService: healthService), arm: arm),
            LoggingOnlyTool(base: GetRouteTool(locationService: locationService), arm: arm),
            LoggingOnlyTool(base: RememberFactTool(), arm: arm)
        ]

        for (index, scenario) in ReviewEvalCorpus.scenarios.enumerated() {
            statusMessage = "Running Pre-Execution Review corpus (\(arm.rawValue))… scenario \(index + 1)/\(ReviewEvalCorpus.scenarios.count)"

            var outcomes: [Bool?] = []
            var responses: [String] = []
            var errors: [String?] = []
            for _ in 0..<Self.repeatCount {
                EvalResultLog.clear()
                let session = LanguageModelSession(
                    tools: tools,
                    instructions: HikeAssistantService.composedInstructions(persistedFacts: [], conversationSummary: nil)
                )
                // priorTurns (e.g. establishing a mountain+date before a bare "Yes, please"
                // confirmation) are sent and their responses discarded — only their tool
                // calls, accumulated in EvalResultLog since it's cleared once above, and
                // final-turn response text are graded. See ReviewEvalScenario.priorTurns'
                // doc comment for why scheduleHike scenarios need this.
                var runError: String?
                for priorTurn in scenario.priorTurns {
                    do { _ = try await session.respond(to: priorTurn) } catch { runError = runError ?? "\(error)" }
                }
                var response: LanguageModelSession.Response<String>?
                do { response = try await session.respond(to: scenario.userUtterance) } catch { runError = "\(error)" }
                errors.append(runError)
                let records = EvalResultLog.allRecords()
                outcomes.append(ReviewEvalGrading.matchesExpected(records, scenario: scenario))
                responses.append(response?.content ?? "")
            }

            reviewResults.append(ReviewEvalRunResult(
                scenarioID: scenario.id,
                toolName: scenario.toolName,
                expectedVerdict: scenario.expectedVerdict,
                outcomes: outcomes,
                responses: responses,
                errors: errors
            ))
        }

        let totalMatched = reviewResults.reduce(0) { $0 + $1.matchedCount }
        let totalRuns = reviewResults.reduce(0) { $0 + $1.runs }
        statusMessage = "Pre-Execution Review corpus done: \(totalMatched)/\(totalRuns) runs matched across \(reviewResults.count) scenarios (\(Self.repeatCount) runs each)."
    }

    /// Runs every `MemoryEvalCorpus` scenario `Self.repeatCount` times each. `.withinSession`
    /// scenarios replay their scripted user turns into one `HikeAssistantService`, then ask
    /// `probeQuestion` in that same session. `.crossSession` scenarios replay the scripted
    /// turns into a first `HikeAssistantService`, then start an entirely separate instance
    /// (sharing no chat history — only whatever `AgentMemoryStore` persisted to disk) and
    /// ask `probeQuestion` there instead, to genuinely test cross-session recall rather than
    /// within-process continuity.
    func runMemoryCorpus() async {
        guard case .available = modelAvailability else {
            statusMessage = "Apple Intelligence isn't available on this device/session."
            return
        }

        isRunning = true
        defer { isRunning = false }
        memoryResults = []

        for (index, scenario) in MemoryEvalCorpus.scenarios.enumerated() {
            statusMessage = "Running Selective Memory corpus… scenario \(index + 1)/\(MemoryEvalCorpus.scenarios.count)"

            var outcomes: [(response: String, missingFacts: [String])] = []
            for _ in 0..<Self.repeatCount {
                AgentMemoryStore.clear()

                let firstSession = HikeAssistantService(healthService: healthService, locationService: locationService)
                firstSession.start()
                for turn in scenario.turns where turn.isFromUser {
                    await firstSession.send(turn.text)
                }

                let responderSession: HikeAssistantService
                switch scenario.scope {
                case .withinSession:
                    responderSession = firstSession
                case .crossSession:
                    responderSession = HikeAssistantService(healthService: healthService, locationService: locationService)
                    responderSession.start()
                }

                await responderSession.send(scenario.probeQuestion)
                let response = responderSession.messages.last(where: { !$0.isFromUser })?.text ?? ""
                let missing = MemoryEvalGrading.missingFacts(in: response, factsThatMustSurvive: scenario.factsThatMustSurvive)
                outcomes.append((response: response, missingFacts: missing))
            }

            memoryResults.append(MemoryEvalRunResult(scenarioID: scenario.id, outcomes: outcomes))
        }

        AgentMemoryStore.clear()
        let totalPassed = memoryResults.reduce(0) { $0 + $1.passedCount }
        let totalRuns = memoryResults.reduce(0) { $0 + $1.runs }
        statusMessage = "Selective Memory corpus done: \(totalPassed)/\(totalRuns) runs passed across \(memoryResults.count) scenarios (\(Self.repeatCount) runs each)."
    }
}
