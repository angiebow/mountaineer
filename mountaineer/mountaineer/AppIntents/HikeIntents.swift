import AppIntents
import Foundation

struct ScheduleHikeIntent: AppIntent {
    static let title: LocalizedStringResource = "Schedule a Hike"
    static let description = IntentDescription("Create an upcoming hike plan in Mountaineer.")
    // Keep the whole exchange — including resolving the mountain name — inside Siri's own
    // voice UI. Forcing the app open while a parameter is still unresolved was pushing
    // mountain-name resolution into an in-app picker sheet (tap-only) instead of staying
    // in a spoken back-and-forth. The intent already reports success via spoken dialog,
    // so the app doesn't need to open for the interaction to complete.
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mountain")
    var mountain: MountainEntity

    @Parameter(title: "Date")
    var hikeDate: Date

    @Parameter(title: "Location")
    var location: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        let dateText = formatter.string(from: hikeDate)
        let resolvedLocation = location ?? mountain.region
        let destinationText = resolvedLocation.map { " in \($0)" } ?? ""
        let heightText = mountain.elevationMeters.map { " (\($0)m)" } ?? ""

        // Read back everything Siri resolved — mountain, height, and location — so the
        // user can catch a wrong match before it's saved. Trail length isn't something a
        // mountain database knows (it depends on the specific route), so it's left for
        // the user to fill in afterward in the Hikes tab.
        try await requestConfirmation(
            actionName: .custom(acceptLabel: "Schedule", acceptAlternatives: [], denyLabel: "Cancel", denyAlternatives: []),
            dialog: "Schedule \(mountain.name)\(heightText)\(destinationText) on \(dateText)?"
        )

        let plan = HikePlan(
            id: UUID(),
            name: mountain.name,
            location: resolvedLocation ?? "Location to be confirmed",
            date: hikeDate,
            difficulty: "To be assessed",
            elevationGain: 0,
            durationHours: 0,
            weather: "Forecast not loaded",
            summary: "Your hike plan was created with Siri.",
            checklist: [],
            heightMeters: mountain.elevationMeters ?? 0,
            lengthKilometers: 0,
            latitude: mountain.latitude,
            longitude: mountain.longitude,
            siriHeardText: mountain.heardAs
        )

        HikeStore.savePlan(plan)

        return .result(dialog: "Your hike to \(mountain.name) on \(plan.formattedDate) is scheduled and added to your Hikes tab.")
    }
}

struct PackingStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Check Hiking Packing"
    static let description = IntentDescription("Find out which items are still missing for the upcoming hike.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let plan = HikeStore.upcomingPlan() else {
            return .result(dialog: "You don't have an upcoming hike scheduled.")
        }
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
        guard let plan = HikeStore.upcomingPlan() else {
            return .result(dialog: "You don't have an upcoming hike scheduled.")
        }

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
                // Parameterized phrases listed first and outnumbering the bare ones: when the
                // user names a mountain in the same breath, that's the more specific match and
                // the one Siri should prefer — a bare phrase sharing the same leading words
                // ("Schedule a hike with Mountaineer...") is a valid prefix of these, and with
                // the bare form listed first (as it was before), a report of Siri always
                // falling back to a generic mountain list even with a name spoken is consistent
                // with it winning that prefix match instead. Embedding the parameter also lets
                // Siri's NL engine extract that span and pass it straight to
                // MountainEntityQuery.entities(matching:), instead of asking a separate
                // follow-up question that was falling back to a tap-only picker. The mountain
                // name is the LAST token in these phrases on purpose: a trailing slot with
                // nothing after it is far more reliable for Siri's phrase parser to bound than
                // one sandwiched between two required words (which is what "...to $mountain
                // with mountaineer" was, and it failed to extract unfamiliar/foreign mountain
                // names at all).
                "Schedule a hike with \(.applicationName) to \(\.$mountain)",
                "Plan a hike with \(.applicationName) up \(\.$mountain)",
                "Schedule a hike with \(.applicationName)",
                "Plan my next hike with \(.applicationName)"
                // A bare "\(.applicationName) \(\.$mountain)" phrase (no verb) was tested
                // twice live on-device and failed both times ("mountaineer hasn't added
                // support for that with Siri"), regardless of what Siri thought it heard.
                // It compiles and passes build-time validation but Apple's live intent
                // classifier doesn't treat it as a valid app-shortcut invocation — a real
                // verb in the phrase seems to be required. Don't re-add this form.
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
        // AskAssistantIntent (below) is deliberately NOT registered here as an
        // AppShortcut. Its `query` parameter is free-form `String`, and the build
        // fails hard with "Invalid parameter type. AppEntity and AppEnum are the only
        // allowed types for query" the moment a String is interpolated into a phrase —
        // App Shortcut phrases can only bind to a closed, enumerable domain (an
        // AppEntity's EntityQuery or an AppEnum's fixed cases), because Siri's
        // on-device phrase parser needs that to bound a speech span reliably. Open
        // dictation like "whatever the user asks" has no such closed set, so it can't
        // be a phrase slot — this is the same rigidity this file's other comments
        // already ran into, just hitting a hard compiler error instead of a silent
        // runtime failure this time.
        //
        // AskAssistantIntent still works without a custom phrase: any AppIntent is
        // automatically visible in the Shortcuts app and to Siri via its `title`, so
        // a user can say "Hey Siri, Ask the Assistant with Mountaineer" (Siri's
        // generic app+intent-name invocation) and Siri will prompt for `query` via
        // `requestValueDialog` since nothing bound it in the utterance. It just can't
        // get the more natural custom phrase the other intents above have.
    }
}
