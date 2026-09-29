import AppIntents
import Foundation

/// A saved hike the user can pin a widget to. Lives in `Shared` because the widget extension
/// resolves it while the user is editing the widget, and the app target compiles it too.
struct HikeEntity: AppEntity, Identifiable {
    let id: UUID
    let name: String
    let date: Date

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Hike"

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(date.formatted(date: .abbreviated, time: .omitted))"
        )
    }

    static let defaultQuery = HikeEntityQuery()

    init(_ plan: HikePlan) {
        self.id = plan.id
        self.name = plan.name
        self.date = plan.date
    }
}

struct HikeEntityQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [HikeEntity] {
        HikeStore.loadPlans()
            .filter { identifiers.contains($0.id) }
            .map(HikeEntity.init)
    }

    /// Upcoming hikes first (soonest first), then past ones (most recent first).
    func suggestedEntities() async throws -> [HikeEntity] {
        let plans = HikeStore.loadPlans()
        let today = Calendar.current.startOfDay(for: Date())
        let upcoming = plans.filter { $0.date >= today }
        let past = plans.filter { $0.date < today }.reversed()
        return (upcoming + past).map(HikeEntity.init)
    }
}

enum HikeWidgetStyle: String, AppEnum {
    case countdown
    case trailStats
    case packing

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"

    static let caseDisplayRepresentations: [HikeWidgetStyle: DisplayRepresentation] = [
        .countdown: "Countdown",
        .trailStats: "Trail stats",
        .packing: "Packing progress"
    ]
}

struct HikeWidgetConfigurationIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Hike"
    static let description = IntentDescription("Choose which hike to show and how it looks.")

    @Parameter(title: "Hike", description: "Leave empty to always show your next upcoming hike.")
    var hike: HikeEntity?

    @Parameter(title: "Style", default: .countdown)
    var style: HikeWidgetStyle
}
