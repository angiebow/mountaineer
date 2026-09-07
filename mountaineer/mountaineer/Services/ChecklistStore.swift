import Foundation

enum ChecklistStore {
    private static let key = "hikeChecklists"
    private static let sharedDefaults = UserDefaults(suiteName: "group.com.angiebow.tldw.mountaineer") ?? .standard

    nonisolated static func loadChecklist(for hikeID: UUID) -> [PackingItem]? {
        loadAll()[hikeID]
    }

    nonisolated static func saveChecklist(_ items: [PackingItem], for hikeID: UUID) {
        var all = loadAll()
        all[hikeID] = items
        guard let data = try? JSONEncoder().encode(all) else { return }
        sharedDefaults.set(data, forKey: key)
    }

    private nonisolated static func loadAll() -> [UUID: [PackingItem]] {
        guard let data = sharedDefaults.data(forKey: key),
              let all = try? JSONDecoder().decode([UUID: [PackingItem]].self, from: data) else {
            return [:]
        }
        return all
    }
}
