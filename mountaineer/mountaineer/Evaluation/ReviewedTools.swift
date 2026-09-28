import Foundation
import FoundationModels

/// Wraps each of the 4 argument-taking agent tools (the only ones `ToolCallReviewer` has
/// anything to say about — see `ReviewEvalScenario`'s doc comment) with a review pass
/// before their real logic runs.
///
/// Each wrapper keeps the wrapped tool's exact `name`, `description`, and `Arguments`
/// shape — from the model's point of view the tool's contract is identical either way,
/// only what happens immediately before the body runs differs. Every wrapper takes an
/// `arm`, which controls two things: what gets logged to `EvalResultLog`, and — this is
/// the part worth being precise about — whether the gate's verdict is actually **enforced**:
///
/// - `.treatment`: the verdict is enforced. On `.reject`, the wrapped tool's real logic
///   (and any side effect it has, notably `ScheduleHikeTool` staging a pending hike) never
///   runs — the gate's explanation comes back instead. On `.hedge`, the real logic still
///   runs but the gate's caution is appended. `.proceed` runs unchanged.
/// - `.baseline`: the verdict is only **observed**, never enforced — the wrapped tool's
///   real logic always runs exactly as it would unwrapped, regardless of what the gate
///   says. The verdict is still computed and logged, purely so a baseline run and a
///   treatment run of the same scenario produce comparable `EvalResultLog` records; this
///   is what actually makes "run Baseline, then run Treatment, compare" a meaningful
///   comparison instead of Baseline silently producing no records at all.
///
/// `HikeAssistantService.tools(healthService:locationService:)` only ever constructs these
/// with `arm: .treatment` (baseline there uses the plain, unwrapped tools directly — zero
/// eval overhead for the shipped app, since a real user is never in an eval run).
/// `EvalHarness` is the one caller that constructs these with either arm, for both sides of
/// its baseline-vs-treatment comparison.
struct ReviewedFindMountainTool: Tool {
    let name = "findMountain"
    let description = FindMountainTool().description
    typealias Arguments = FindMountainTool.Arguments
    let arm: EvalArm

    func call(arguments: Arguments) async throws -> String {
        let argumentsJSON = ["query": arguments.query]
        let outcome = ToolCallReviewer.review(PendingToolCall(toolName: name, argumentsJSON: argumentsJSON))
        EvalResultLog.record(EvalResultRecord(arm: arm, toolName: name, argumentsJSON: argumentsJSON, verdict: outcome.verdict, explanation: outcome.explanation))

        guard arm == .treatment else {
            return try await FindMountainTool().call(arguments: arguments)
        }

        switch outcome.verdict {
        case .reject:
            return "Couldn't confidently resolve this mountain name. \(outcome.explanation)"
        case .hedge:
            let result = try await FindMountainTool().call(arguments: arguments)
            return "\(result) Caution: \(outcome.explanation)"
        case .proceed:
            return try await FindMountainTool().call(arguments: arguments)
        }
    }
}

struct ReviewedScheduleHikeTool: Tool {
    let name = "scheduleHike"
    let description = ScheduleHikeTool().description
    typealias Arguments = ScheduleHikeTool.Arguments
    let arm: EvalArm

    func call(arguments: Arguments) async throws -> String {
        let argumentsJSON = ["mountainName": arguments.mountainName, "date": arguments.date]
        let outcome = ToolCallReviewer.review(PendingToolCall(toolName: name, argumentsJSON: argumentsJSON))
        EvalResultLog.record(EvalResultRecord(arm: arm, toolName: name, argumentsJSON: argumentsJSON, verdict: outcome.verdict, explanation: outcome.explanation))

        guard arm == .treatment else {
            return try await ScheduleHikeTool().call(arguments: arguments)
        }

        switch outcome.verdict {
        case .reject:
            return "Didn't stage this hike. \(outcome.explanation)"
        case .hedge:
            let result = try await ScheduleHikeTool().call(arguments: arguments)
            return "\(result) Caution: \(outcome.explanation)"
        case .proceed:
            return try await ScheduleHikeTool().call(arguments: arguments)
        }
    }
}

struct ReviewedCheckReadinessTool: Tool {
    let name = "checkReadiness"
    let description = CheckReadinessTool().description
    typealias Arguments = CheckReadinessTool.Arguments
    let arm: EvalArm

    func call(arguments: Arguments) async throws -> String {
        var argumentsJSON: [String: String] = [:]
        if let activeHeartRate = arguments.activeHeartRate { argumentsJSON["activeHeartRate"] = String(activeHeartRate) }
        if let oneMinuteRestHeartRate = arguments.oneMinuteRestHeartRate { argumentsJSON["oneMinuteRestHeartRate"] = String(oneMinuteRestHeartRate) }

        let outcome = ToolCallReviewer.review(PendingToolCall(toolName: name, argumentsJSON: argumentsJSON))
        EvalResultLog.record(EvalResultRecord(arm: arm, toolName: name, argumentsJSON: argumentsJSON, verdict: outcome.verdict, explanation: outcome.explanation))

        guard arm == .treatment else {
            return try await CheckReadinessTool().call(arguments: arguments)
        }

        switch outcome.verdict {
        case .reject:
            return "Couldn't use that step-test reading. \(outcome.explanation)"
        case .hedge:
            let result = try await CheckReadinessTool().call(arguments: arguments)
            return "\(result) Caution: \(outcome.explanation)"
        case .proceed:
            return try await CheckReadinessTool().call(arguments: arguments)
        }
    }
}

struct ReviewedFindProductTool: Tool {
    let name = "findProduct"
    let description = FindProductTool().description
    typealias Arguments = FindProductTool.Arguments
    let arm: EvalArm

    func call(arguments: Arguments) async throws -> String {
        let argumentsJSON = ["query": arguments.query]
        let outcome = ToolCallReviewer.review(PendingToolCall(toolName: name, argumentsJSON: argumentsJSON))
        EvalResultLog.record(EvalResultRecord(arm: arm, toolName: name, argumentsJSON: argumentsJSON, verdict: outcome.verdict, explanation: outcome.explanation))

        guard arm == .treatment else {
            return try await FindProductTool().call(arguments: arguments)
        }

        switch outcome.verdict {
        case .reject:
            return "Didn't search for that. \(outcome.explanation)"
        case .hedge:
            let result = try await FindProductTool().call(arguments: arguments)
            return "\(result) Caution: \(outcome.explanation)"
        case .proceed:
            return try await FindProductTool().call(arguments: arguments)
        }
    }
}
