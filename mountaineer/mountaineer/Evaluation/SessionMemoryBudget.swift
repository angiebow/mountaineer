import Foundation

/// Tracks how much of Foundation Models' fixed context window a running conversation has
/// used, so `HikeAssistantService` knows when to summarize older turns rather than risk
/// exceeding the model's hard limit.
///
/// Apple's on-device model has a **fixed 4,096-token context window per session** — both
/// the running conversation and the model's own instructions count against it — per Apple
/// Developer Documentation Technote TN3193 (verified via web search while drafting the CFP
/// abstract this evaluation framework supports; Private Cloud Compute offers 32,000 tokens
/// with reasoning instead, not used by this on-device-only app).
///
/// There is no API exposed to app code for the real on-device tokenizer, so
/// `estimatedTokens` uses a fast, deliberately conservative proxy (roughly 4 characters per
/// token, a common rule of thumb for English text) rather than an exact count. Erring
/// toward overestimating is the safe direction here: summarizing a little earlier than
/// strictly necessary just produces a shorter recap; summarizing too late risks a hard
/// runtime failure when a session's transcript actually exceeds its window.
enum SessionMemoryBudget {
    static let maxContextTokens = 4096

    /// Summarize once estimated usage crosses this fraction of the budget — leaving
    /// headroom for the summary text itself, the next few turns, and the model's own
    /// instructions, rather than waiting until the budget is nearly exhausted.
    static let summarizationTriggerFraction = 0.7

    static func estimatedTokens(for text: String) -> Int {
        (text.count + 3) / 4
    }

    static func estimatedTokens(for messages: [AssistantMessage], instructions: String) -> Int {
        estimatedTokens(for: instructions) + messages.reduce(0) { $0 + estimatedTokens(for: $1.text) }
    }

    static func shouldSummarize(messages: [AssistantMessage], instructions: String) -> Bool {
        Double(estimatedTokens(for: messages, instructions: instructions)) >= Double(maxContextTokens) * summarizationTriggerFraction
    }
}
