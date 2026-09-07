import Foundation

struct HikePlan: Identifiable, Codable {
    let id: UUID
    var name: String
    var location: String
    var date: Date
    var difficulty: String
    var elevationGain: Int
    var durationHours: Int
    var weather: String
    var summary: String
    var checklist: [ChecklistItem]

    nonisolated var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    nonisolated static let sample = HikePlan(
        id: UUID(),
        name: "Mount Rinjani Summit",
        location: "Lombok, Indonesia",
        date: Date(timeIntervalSinceNow: 12 * 24 * 60 * 60),
        difficulty: "Challenging",
        elevationGain: 1760,
        durationHours: 8,
        weather: "Cool mornings, light wind, possible rain on the ridgeline",
        summary: "A steep alpine hike with ridge exposure and a summit push above the tree line.",
        checklist: [
            ChecklistItem(title: "Hiking poles", isPacked: true),
            ChecklistItem(title: "Trail map download", isPacked: true),
            ChecklistItem(title: "Water bottles", isPacked: true),
            ChecklistItem(title: "Warm layers", isPacked: false),
            ChecklistItem(title: "First aid kit", isPacked: false),
            ChecklistItem(title: "Headlamp", isPacked: false)
        ]
    )

    nonisolated static let samples: [HikePlan] = [sample]
}

struct ChecklistItem: Identifiable, Codable {
    let id: UUID
    var title: String
    var isPacked: Bool

    init(title: String, isPacked: Bool) {
        self.id = UUID()
        self.title = title
        self.isPacked = isPacked
    }
}
