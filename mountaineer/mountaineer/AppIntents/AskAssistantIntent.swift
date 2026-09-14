import AppIntents
import Foundation
import FoundationModels

/// The Siri entry point for the Foundation Models orchestrator described in
/// agentic_workflow_foundation_models.md — closes the gap where the plan's sequence
/// diagrams put Siri speech-to-text in front of the model, but only a text-only in-app
/// chat (`HikeAssistantService`, wired into `HikesView`) existed.
///
/// Unlike `ScheduleHikeIntent`, this intent doesn't declare `@Parameter`s for a
/// mountain or date — `query` is raw, free-form text, and the model (not Siri's
/// phrase grammar) decides which tool(s) to call and how to extract arguments from it.
/// That's the whole point: this is exactly the kind of multi-tool, free-form request
/// ("Am I ready for my next hike?") the declarative intents below can't express.
///
/// Builds its session from `HikeAssistantService.tools`/`.instructions` rather than a
/// second hand-written copy, so this Siri path and the in-app chat stay identical.
///
/// `perform()` (only — not the whole type) is `@MainActor` because it touches
/// `HealthService`/`LocationService`/`HikeAssistantService`, which are all
/// main-actor-isolated (they wrap `ObservableObject`s meant for SwiftUI). Isolating the
/// whole struct instead would make `AppIntent`'s nonisolated static requirements
/// (`title`, `parameterSummary`, etc.) main-actor-isolated too, which Swift 6 rejects as
/// a "conformance crosses into main actor-isolated code" error. `perform()` itself is a
/// plain `async throws` requirement with no isolation annotation, so a main-actor
/// witness is fine — the intents runtime always calls it via `await`.
struct AskAssistantIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask the Assistant"
    static let description = IntentDescription("Ask Mountaineer's on-device assistant a free-form question about your next hike, training readiness, packing list, or route to the summit.")
    // Speaks its answer back through Siri, same as the intents in HikeIntents.swift —
    // no need to bring the app to the foreground for a read-only answer. If the
    // assistant stages a hike (scheduleHike), the user still has to open the app and
    // tap Confirm before anything is saved (see PendingHikeStore) — the model can't
    // bypass that gate just because this ran from Siri instead of in-app chat.
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Question", requestValueDialog: "What would you like to ask?")
    var query: String

    static var parameterSummary: some ParameterSummary {
        Summary("Ask Mountaineer \(\.$query)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard case .available = SystemLanguageModel.default.availability else {
            return .result(dialog: "The on-device assistant isn't available right now.")
        }

        let healthService = HealthService()
        if healthService.authorizationState == .authorized {
            await healthService.fetchRecentActivity()
        }
        let locationService = LocationService()

        let session = LanguageModelSession(
            tools: HikeAssistantService.tools(healthService: healthService, locationService: locationService),
            instructions: HikeAssistantService.instructions
        )

        do {
            let response = try await session.respond(to: query)
            return .result(dialog: "\(response.content)")
        } catch {
            return .result(dialog: "Something went wrong: \(error.localizedDescription)")
        }
    }
}
