import Foundation
import Combine

@MainActor
final class ChecklistService: ObservableObject {
    @Published var items: [PackingItem] = []
    private var hikeID: UUID?

    func generateChecklist(for hikePlan: HikePlan, weather: WeatherForecast? = nil) {
        hikeID = hikePlan.id

        let freshItems = hikePlan.generatePackingList(weather: weather)
        let savedPackedByTitle = Dictionary(
            uniqueKeysWithValues: (ChecklistStore.loadChecklist(for: hikePlan.id) ?? []).map { ($0.title, $0.isPacked) }
        )

        items = freshItems.map { item in
            var item = item
            item.isPacked = savedPackedByTitle[item.title] ?? false
            return item
        }

        persist()
    }

    func toggleItem(_ item: PackingItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isPacked.toggle()
            persist()
        }
    }

    private func persist() {
        guard let hikeID else { return }
        ChecklistStore.saveChecklist(items, for: hikeID)
    }

    func missingItems() -> [PackingItem] {
        items.filter { !$0.isPacked }
    }

    func completionPercentage() -> Double {
        guard !items.isEmpty else { return 0 }
        let packedCount = items.filter { $0.isPacked }.count
        return Double(packedCount) / Double(items.count)
    }

    func itemsByCategory() -> [String: [PackingItem]] {
        Dictionary(grouping: items, by: { $0.category })
    }
}
