import Foundation
import Combine

@MainActor
final class ChecklistService: ObservableObject {
    @Published var items: [PackingItem] = []

    func generateChecklist(for hikePlan: HikePlan, weather: WeatherForecast? = nil) {
        items = hikePlan.generatePackingList(weather: weather)
    }

    func toggleItem(_ item: PackingItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isPacked.toggle()
        }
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
