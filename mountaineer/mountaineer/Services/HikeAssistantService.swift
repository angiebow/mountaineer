import Foundation
import FoundationModels
import Combine

struct AssistantMessage: Identifiable {
    let id = UUID()
    let isFromUser: Bool
    let text: String
}

/// The Foundation Models orchestrator described in agentic_workflow_foundation_models.md.
/// Wraps a `LanguageModelSession` with tools over the app's existing deterministic
/// services (MountainDatabase, HikeStore, ReadinessCalculator, HealthService) — the
/// model decides which to call and in what order from free-text input, instead of the
/// fixed App Shortcuts phrase grammar `ScheduleHikeIntent` relies on.
@MainActor
final class HikeAssistantService: ObservableObject {
    @Published private(set) var messages: [AssistantMessage] = []
    @Published private(set) var isResponding = false
    @Published private(set) var unavailableReason: String?

    private var session: LanguageModelSession?
    private let healthService: HealthService
    private let locationService: LocationService

    init(healthService: HealthService, locationService: LocationService) {
        self.healthService = healthService
        self.locationService = locationService
    }

    func start() {
        switch SystemLanguageModel.default.availability {
        case .available:
            break
        case .unavailable(let reason):
            unavailableReason = Self.describe(reason)
            return
        }

        session = LanguageModelSession(
            tools: Self.tools(healthService: healthService, locationService: locationService),
            instructions: Self.instructions
        )
    }

    /// Shared tool list and instructions so the in-app chat surface here and the
    /// `AskAssistantIntent` Siri path build byte-for-byte the same orchestrator instead
    /// of two hand-maintained copies drifting apart.
    static func tools(healthService: HealthService, locationService: LocationService) -> [any FoundationModels.Tool] {
        [
            FindMountainTool(),
            ScheduleHikeTool(),
            GetHikingProgressTool(),
            CheckReadinessTool(),
            GeneratePackingListTool(),
            GetHealthSummaryTool(healthService: healthService),
            GetRouteTool(locationService: locationService),
            FindProductTool()
        ]
    }

    static let instructions = """
        You are a hiking assistant for the Mountaineer app. Help the user schedule \
        hikes, check their training readiness, see their packing list, review their \
        recent activity, and check the route to the summit.

        When the user asks to schedule a hike: first call findMountain to resolve the \
        name (it tolerates misspellings), then state the resolved mountain, region, \
        and date back to the user and ask them to confirm — only call scheduleHike \
        after they explicitly confirm in their next message. Never call scheduleHike \
        in the same turn as findMountain. scheduleHike only stages the hike; tell the \
        user they still need to open Mountaineer and tap Confirm on the Hikes tab \
        before it's actually saved.

        When checking readiness, checkReadiness only includes a cardio recovery \
        verdict if the user gives you both a step-test active heart rate and a \
        1-minute-recovery heart rate — if they haven't, mention they can do a quick \
        15-minute step test and report both numbers for the full picture.

        Keep responses short and conversational. Use the tools rather than guessing \
        at information you don't have.
        """

    func send(_ text: String) async {
        guard let session else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        messages.append(AssistantMessage(isFromUser: true, text: trimmed))
        isResponding = true
        defer { isResponding = false }

        do {
            let response = try await session.respond(to: trimmed)
            messages.append(AssistantMessage(isFromUser: false, text: response.content))
        } catch {
            messages.append(AssistantMessage(isFromUser: false, text: "Something went wrong: \(error.localizedDescription)"))
        }
    }

    private static func describe(_ reason: SystemLanguageModel.Availability.UnavailableReason) -> String {
        switch reason {
        case .deviceNotEligible:
            return "This device doesn't support Apple Intelligence."
        case .appleIntelligenceNotEnabled:
            return "Turn on Apple Intelligence in Settings to use the assistant."
        case .modelNotReady:
            return "The on-device model is still downloading. Try again shortly."
        @unknown default:
            return "The assistant isn't available right now."
        }
    }
}
