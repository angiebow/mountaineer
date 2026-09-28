import Foundation

/// The two arms the Pre-Execution Review evaluation compares: `baseline` is the app's
/// shipped behavior (tools run straight through, no gate), `treatment` runs every
/// argument-taking tool call through `ToolCallReviewer` first. This is only the switch —
/// the evaluation itself (an upcoming eval-harness piece) is what measures whether
/// treatment actually helps.
enum EvalArm: String, CaseIterable, Codable {
    case baseline
    case treatment
}

/// Process-wide setting for which arm `HikeAssistantService.tools(healthService:
/// locationService:)` builds. Defaults to `.baseline` so the shipped app's behavior is
/// unchanged unless something explicitly opts into `.treatment` — this is a debug/eval
/// switch, not a user-facing setting, so it's backed by `UserDefaults` rather than a
/// Settings screen; an eval harness (a later piece) is expected to flip it before running
/// the scenario corpus, not a person tapping a toggle in the app.
enum EvalConfiguration {
    private static let userDefaultsKey = "eval.arm"

    static var currentArm: EvalArm {
        get {
            guard let raw = UserDefaults.standard.string(forKey: userDefaultsKey), let arm = EvalArm(rawValue: raw) else {
                return .baseline
            }
            return arm
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: userDefaultsKey)
        }
    }
}
