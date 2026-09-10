import Foundation
import Combine

@MainActor
final class ChecklistService: ObservableObject {
    @Published var items: [PackingItem] = []
    private var hikeID: UUID?

    /// Builds this plan's checklist by merging the generated template with whatever was
    /// already saved for it — so items the user added themselves, and packed/unpacked
    /// state, both survive being regenerated (e.g. when the weather forecast changes).
    func generateChecklist(for hikePlan: HikePlan, weather: WeatherForecast? = nil) {
        hikeID = hikePlan.id

        let templateItems = hikePlan.generatePackingList(weather: weather)
        let saved = ChecklistStore.loadChecklist(for: hikePlan.id)

        if let saved, !saved.isEmpty {
            let savedTitles = Set(saved.map(\.title))
            let newFromTemplate = templateItems.filter { !savedTitles.contains($0.title) }
            items = (saved + newFromTemplate).sorted { $0.category < $1.category }
        } else {
            items = templateItems
        }

        persist()
    }

    func toggleItem(_ item: PackingItem) {
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            items[index].isPacked.toggle()
            persist()
        }
    }

    func addCustomItem(title: String, category: String) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        let trimmedCategory = category.trimmingCharacters(in: .whitespaces)
        guard !trimmedTitle.isEmpty else { return }

        items.append(PackingItem(
            title: trimmedTitle,
            category: trimmedCategory.isEmpty ? "Custom" : trimmedCategory,
            suggestedSources: []
        ))
        persist()
    }

    func removeItem(_ item: PackingItem) {
        items.removeAll { $0.id == item.id }
        persist()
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
