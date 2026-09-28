import Foundation

/// A fact the model chose to persist across sessions via `RememberFactTool` — the
/// cross-session half of Selective Memory. Distinct from `HikeAssistantService`'s
/// `conversationSummary`, which is compressed automatically by token budget and lives only
/// as long as one `HikeAssistantService` instance does: a fact here is explicit, chosen by
/// the model itself as worth keeping past the current conversation entirely, and survives
/// app relaunches.
struct AgentMemoryFact: Codable, Identifiable, Equatable {
    let id: UUID
    let text: String
    let recordedAt: Date

    init(id: UUID = UUID(), text: String, recordedAt: Date = Date()) {
        self.id = id
        self.text = text
        self.recordedAt = recordedAt
    }
}

/// File-backed (like `PendingHikeStore`/`HikePhotoStore`) so a fact the model persists via
/// `RememberFactTool` is still there the next time the app launches — an in-memory-only
/// store would reset on every relaunch, defeating the entire point of a *cross-session*
/// memory mechanism. Follows `HikePhotoStore`'s injectable-`directory` parameter pattern
/// rather than a mutable static override, so tests never touch the real Application
/// Support location.
enum AgentMemoryStore {
    /// Capped so this store can never itself become a context-budget problem for future
    /// sessions — oldest facts are dropped first once the cap is hit.
    static let maxFacts = 20

    private static let fileName = "agentMemory.json"

    nonisolated static func defaultDirectory() -> URL? {
        try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    }

    private nonisolated static func fileURL(in directory: URL?) -> URL? {
        directory?.appendingPathComponent(fileName)
    }

    nonisolated static func all(in directory: URL? = defaultDirectory()) -> [AgentMemoryFact] {
        guard let url = fileURL(in: directory), let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([AgentMemoryFact].self, from: data)) ?? []
    }

    /// Adds a fact unless an existing one already says essentially the same thing
    /// (case-insensitive exact match) — a model that mentions the same preference across
    /// several conversations shouldn't fill this store with near-duplicates. Returns
    /// whether a new fact was actually recorded.
    @discardableResult
    nonisolated static func remember(_ text: String, in directory: URL? = defaultDirectory()) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var facts = all(in: directory)
        guard !facts.contains(where: { $0.text.caseInsensitiveCompare(trimmed) == .orderedSame }) else { return false }

        facts.append(AgentMemoryFact(text: trimmed))
        if facts.count > maxFacts {
            facts.removeFirst(facts.count - maxFacts)
        }

        save(facts, in: directory)
        return true
    }

    nonisolated static func forget(id: UUID, in directory: URL? = defaultDirectory()) {
        save(all(in: directory).filter { $0.id != id }, in: directory)
    }

    nonisolated static func clear(in directory: URL? = defaultDirectory()) {
        save([], in: directory)
    }

    private nonisolated static func save(_ facts: [AgentMemoryFact], in directory: URL?) {
        guard let url = fileURL(in: directory) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(facts) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
