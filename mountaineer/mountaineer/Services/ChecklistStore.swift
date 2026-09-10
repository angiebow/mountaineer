import Foundation

enum ChecklistStore {
    private static let fileName = "hikeChecklists.json"

    // Same fix as HikeStore: the shared App Group container fails to resolve on this
    // device/account (see HikeStore.swift for the cfprefsd error details), so this
    // uses plain per-app storage instead.
    private static var fileURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(fileName)
    }

    nonisolated static func loadChecklist(for hikeID: UUID) -> [PackingItem]? {
        loadAll()[hikeID]
    }

    nonisolated static func saveChecklist(_ items: [PackingItem], for hikeID: UUID) {
        var all = loadAll()
        all[hikeID] = items
        guard let url = fileURL, let data = try? JSONEncoder().encode(all) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private nonisolated static func loadAll() -> [UUID: [PackingItem]] {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let all = try? JSONDecoder().decode([UUID: [PackingItem]].self, from: data) else {
            return [:]
        }
        return all
    }
}
