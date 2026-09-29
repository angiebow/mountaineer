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

    /// The rolling recap of everything summarized out of `messages` so far — Selective
    /// Memory's within-session half (`SessionMemoryBudget`/`ConversationSummarizer`).
    /// `nil` until the conversation first crosses the summarization threshold.
    private(set) var conversationSummary: String?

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
            instructions: currentInstructions
        )
    }

    /// Shared tool list and instructions so the in-app chat surface here and the
    /// `AskAssistantIntent` Siri path build byte-for-byte the same orchestrator instead
    /// of two hand-maintained copies drifting apart.
    ///
    /// The 4 argument-taking tools are swapped for their `Reviewed*` counterparts
    /// (`Evaluation/ReviewedTools.swift`) when `EvalConfiguration.currentArm == .treatment`
    /// — the Pre-Execution Review evaluation's treatment arm. The other 4 tools take no
    /// arguments, so there's nothing for the review gate to add; they're identical in
    /// both arms. Default is `.baseline`, so shipped app behavior is unaffected unless an
    /// eval harness explicitly opts in.
    static func tools(healthService: HealthService, locationService: LocationService) -> [any FoundationModels.Tool] {
        let healthAndRoute: [any FoundationModels.Tool] = [
            GetHikingProgressTool(),
            GeneratePackingListTool(),
            GetHealthSummaryTool(healthService: healthService),
            GetRouteTool(locationService: locationService)
        ]

        // rememberFact (AgentMemoryStore) is Selective Memory's cross-session half, a
        // separate concern from Pre-Execution Review — identical in both arms.
        let memory: [any FoundationModels.Tool] = [RememberFactTool()]

        switch EvalConfiguration.currentArm {
        case .baseline:
            return [FindMountainTool(), ScheduleHikeTool(), CheckReadinessTool(), FindProductTool()] + healthAndRoute + memory
        case .treatment:
            return [
                ReviewedFindMountainTool(arm: .treatment), ReviewedScheduleHikeTool(arm: .treatment),
                ReviewedCheckReadinessTool(arm: .treatment), ReviewedFindProductTool(arm: .treatment)
            ] + healthAndRoute + memory
        }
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

        If the user mentions gear they already own, a recurring physical constraint, or a \
        standing preference that would matter on future hikes too (not just this one), \
        call rememberFact to keep it in mind for later conversations.

        If a tool's result includes the word "Caution:", that is a safety check flagging \
        something genuinely uncertain (an ambiguous name, an unusual number) — always relay \
        that caution to the user in your own reply, close to its original wording, rather \
        than summarizing it away. Never state a result with more confidence than the tool \
        itself gave you.

        Keep responses short and conversational. Use the tools rather than guessing \
        at information you don't have.
        """

    func send(_ text: String) async {
        guard session != nil else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if SessionMemoryBudget.shouldSummarize(messages: messages, instructions: currentInstructions) {
            await summarizeAndRestartSession()
        }

        guard let session else { return }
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

    private var currentInstructions: String {
        Self.composedInstructions(persistedFacts: AgentMemoryStore.all(), conversationSummary: conversationSummary)
    }

    /// Builds the full instructions string handed to a `LanguageModelSession`: the base
    /// `instructions`, plus any facts persisted across sessions
    /// (`AgentMemoryStore` — Selective Memory's cross-session half), plus the current
    /// rolling in-session summary (`ConversationSummarizer` — Selective Memory's
    /// within-session half), in that order. Pulled out as a pure static function (rather
    /// than kept only as `currentInstructions`'s private body) so this composition is
    /// unit-testable without a live `LanguageModelSession` or `HikeAssistantService`
    /// instance.
    static func composedInstructions(persistedFacts: [AgentMemoryFact], conversationSummary: String?) -> String {
        var result = instructions

        if !persistedFacts.isEmpty {
            let factLines = persistedFacts.map { "- \($0.text)" }.joined(separator: "\n")
            result += "\n\nThings remembered about the user from past conversations:\n\(factLines)"
        }

        if let conversationSummary {
            result += "\n\nSummary of the conversation so far:\n\(conversationSummary)"
        }

        return result
    }

    /// Compresses older turns into `conversationSummary` and starts a fresh
    /// `LanguageModelSession` seeded with it, keeping only the most recent messages
    /// verbatim in `messages`. Called from `send(_:)` right before the user's new message
    /// would otherwise push the running session over `SessionMemoryBudget`'s trigger
    /// threshold. A failed summarization attempt leaves the existing session and messages
    /// untouched — losing older context on a hiccup is better than losing the ability to
    /// respond to the user's current message at all, and the next call to `send(_:)` will
    /// simply try summarizing again.
    private func summarizeAndRestartSession() async {
        guard let session else { return }
        let (toSummarize, toKeep) = ConversationSummarizer.split(messages)
        guard !toSummarize.isEmpty else { return }

        do {
            let newSummary = try await ConversationSummarizer.summarize(toSummarize, priorSummary: conversationSummary, using: session)
            conversationSummary = newSummary
            messages = toKeep
            self.session = LanguageModelSession(
                tools: Self.tools(healthService: healthService, locationService: locationService),
                instructions: currentInstructions
            )
        } catch {
            // Leave the existing session and messages as-is; try again on the next send(_:).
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
