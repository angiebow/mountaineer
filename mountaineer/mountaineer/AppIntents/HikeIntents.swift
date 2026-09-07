import AppIntents
import Foundation

struct ScheduleHikeIntent: AppIntent {
    static let title: LocalizedStringResource = "Schedule a Hike"
    static let description = IntentDescription("Create an upcoming hike plan in Mountaineer.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Trail name")
    var trailName: String

    @Parameter(title: "Date")
    var hikeDate: Date

    @Parameter(title: "Location")
    var location: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let dateText = formatter.string(from: hikeDate)
        let destinationText = location.map { " to \($0)" } ?? ""

        try await requestConfirmation(
            actionName: .custom(acceptLabel: "Schedule", acceptAlternatives: [], denyLabel: "Cancel", denyAlternatives: []),
            dialog: "Schedule \(trailName)\(destinationText) on \(dateText)?"
        )

        let plan = HikePlan(
            id: UUID(),
            name: trailName,
            location: location ?? "Location to be confirmed",
            date: hikeDate,
            difficulty: "To be assessed",
            elevationGain: 0,
            durationHours: 0,
            weather: "Forecast not loaded",
            summary: "Your hike plan was created with Siri.",
            checklist: []
        )

        HikeStore.savePlan(plan)

        return .result(dialog: "Your hike to \(trailName) on \(plan.formattedDate) is scheduled and added to your Hikes tab.")
    }
}

struct PackingStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Hiking Packing"
    static let description = IntentDescription("Find out which items are still missing for the upcoming hike.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let plan = HikeStore.nextPlan()
        let missingItems = plan.checklist.filter { !$0.isPacked }.map(\.title)

        guard !missingItems.isEmpty else {
            return .result(dialog: "Everything on your packing checklist is ready.")
        }

        return .result(dialog: "You still need: \(missingItems.joined(separator: ", ")).")
    }
}

struct HikeProgressIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Hike Progress"
    static let description = IntentDescription("Hear the current progress for your active hike.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let plan = HikeStore.nextPlan()

        guard plan.durationHours > 0 else {
            return .result(dialog: "Your hike is scheduled, but progress tracking has not started yet.")
        }

        return .result(dialog: "Your hike to \(plan.name) is planned for approximately \(plan.durationHours) hours with \(plan.elevationGain) meters of elevation gain. Live progress will be available when navigation starts.")
    }
}

struct MountaineerShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ScheduleHikeIntent(),
            phrases: [
                "Schedule a hike with \(.applicationName)",
                "Plan my next hike with \(.applicationName)"
            ],
            shortTitle: "Schedule a Hike",
            systemImageName: "calendar.badge.plus"
        )
        AppShortcut(
            intent: PackingStatusIntent(),
            phrases: [
                "What do I need to bring with \(.applicationName)",
                "Check my hiking packing with \(.applicationName)"
            ],
            shortTitle: "Check Packing",
            systemImageName: "backpack.fill"
        )
        AppShortcut(
            intent: HikeProgressIntent(),
            phrases: [
                "How is my hike going with \(.applicationName)",
                "Check my hike progress with \(.applicationName)"
            ],
            shortTitle: "Check Progress",
            systemImageName: "figure.hiking"
        )
    }
}
