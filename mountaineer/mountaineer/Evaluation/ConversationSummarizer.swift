import Foundation
import FoundationModels

/// Produces a compact recap of a conversation's older turns so a new `LanguageModelSession`
/// can be seeded with continuity instead of the raw transcript, once `SessionMemoryBudget`
/// says the running session is approaching Foundation Models' fixed context window. This is
/// the within-session half of "Selective Memory" — summarizing to fit inside one session, as
/// opposed to a cross-session persisted memory store (a later, separate piece) that carries
/// facts *between* sessions entirely.
///
/// The actual summarization call needs a live `LanguageModelSession` and so — like every
/// other piece of this app that talks to Foundation Models — cannot run in the Simulator or
/// in any test target at all (`SystemLanguageModel.default.availability` reports
/// unavailable there). Everything about *what* gets summarized and *how it's asked for* is
/// pulled out into `split(_:)` and `summarizationPrompt(for:)`, both pure and fully unit
/// tested; only `summarize(_:using:)` itself — the one line that actually calls
/// `session.respond(to:)` — is unverified here, the same honest limitation
/// `agentic_flow_diagram.md` already documents for the rest of the agent runtime.
enum ConversationSummarizer {
    /// How many of the most recent messages to keep verbatim after summarizing. Recent
    /// context tends to matter more than older context for continuing a conversation
    /// naturally (a direct follow-up almost always refers to the last exchange, not one
    /// from ten turns ago), so these are excluded from what gets compressed.
    static let recentTurnsKeptVerbatim = 4

    /// Splits history into what should be summarized vs. kept verbatim.
    static func split(_ messages: [AssistantMessage]) -> (toSummarize: [AssistantMessage], toKeep: [AssistantMessage]) {
        guard messages.count > recentTurnsKeptVerbatim else { return ([], messages) }
        let splitIndex = messages.count - recentTurnsKeptVerbatim
        return (Array(messages[..<splitIndex]), Array(messages[splitIndex...]))
    }

    /// Explicitly asks for the categories of fact `MemoryEvalCorpus`'s scenarios are built
    /// around (names, dates, numbers, decisions, unresolved items) rather than a generic
    /// "summarize this" — a generic prompt tends to compress toward the conversation's
    /// *topic* ("discussed a hike to Sumatra") and drop the specific values
    /// (which mountain, which date) a later turn actually needs to resolve a reference
    /// against.
    static func summarizationPrompt(for messages: [AssistantMessage], priorSummary: String?) -> String {
        let transcript = messages.map { "\($0.isFromUser ? "User" : "Assistant"): \($0.text)" }.joined(separator: "\n")
        let priorSummaryBlock = priorSummary.map { "Summary of the conversation so far:\n\($0)\n\n" } ?? ""

        return """
            \(priorSummaryBlock)Summarize the key facts from this next part of the \
            conversation in 2-4 short sentences: any mountain names, dates, or numbers \
            mentioned, what was decided, corrected, or confirmed, and anything explicitly \
            declined or still unresolved. If something stated earlier was later corrected, \
            keep only the corrected value. Do not include pleasantries or restate things \
            that didn't change.

            \(transcript)
            """
    }

    /// Converts a `MemoryEvalScenario`'s lightweight `ConversationTurn`s into the real
    /// `AssistantMessage` type this summarizer (and `HikeAssistantService`) actually uses —
    /// what an eval harness needs to run a corpus scenario through the live summarizer.
    static func asAssistantMessages(_ turns: [ConversationTurn]) -> [AssistantMessage] {
        turns.map { AssistantMessage(isFromUser: $0.isFromUser, text: $0.text) }
    }

    /// Calls the live model to produce the summary text for the older half of the
    /// conversation, folding in any summary from a previous round so repeated
    /// summarization passes compound instead of only ever covering the most recent chunk.
    static func summarize(_ messages: [AssistantMessage], priorSummary: String?, using session: LanguageModelSession) async throws -> String {
        let response = try await session.respond(to: summarizationPrompt(for: messages, priorSummary: priorSummary))
        return response.content
    }
}
