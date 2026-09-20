import Foundation
import WidgetKit

enum HikeStore {
    nonisolated static let plansDidChangeNotification = Notification.Name("HikeStore.plansDidChange")
    nonisolated static let appGroupIdentifier = "group.com.angiebow.tldw.mountaineer"
    private static let plansFileName = "hikePlans.json"

    // Plans live in the App Group container so the widget extension — a separate process
    // with its own sandbox — can read them. Siri/Shortcuts (ScheduleHikeIntent) run inside
    // the app target and don't need it. If the group container isn't available (the App
    // Group not provisioned for this build), this falls back to the app's own Application
    // Support, where plans lived before the widget existed, so the app never loses or
    // fails to read its data; the widget then just has nothing to show.
    private static var plansFileURL: URL? {
        let legacyDirectory = try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let groupDirectory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
        return resolvedPlansFileURL(groupDirectory: groupDirectory, legacyDirectory: legacyDirectory)
    }

    /// Picks where `hikePlans.json` lives, migrating an existing legacy file into the group
    /// container the first time it's available. Copies rather than moves, never overwrites
    /// a file already in the group container, and if the copy fails keeps using the legacy
    /// file — in every case the plans the user already has stay readable.
    nonisolated static func resolvedPlansFileURL(groupDirectory: URL?, legacyDirectory: URL?, fileManager: FileManager = .default) -> URL? {
        let legacyURL = legacyDirectory?.appendingPathComponent(plansFileName)
        guard let groupURL = groupDirectory?.appendingPathComponent(plansFileName) else { return legacyURL }

        if !fileManager.fileExists(atPath: groupURL.path),
           let legacyURL,
           fileManager.fileExists(atPath: legacyURL.path) {
            do {
                try fileManager.copyItem(at: legacyURL, to: groupURL)
            } catch {
                return legacyURL
            }
        }
        return groupURL
    }

    nonisolated static func loadPlans() -> [HikePlan] {
        guard let url = plansFileURL,
              let data = try? Data(contentsOf: url),
              let plans = try? JSONDecoder().decode([HikePlan].self, from: data) else {
            return []
        }

        return plans.sorted { $0.date < $1.date }
    }

    nonisolated static func savePlan(_ plan: HikePlan) {
        var plans = loadPlans().filter { $0.id != plan.id }
        plans.append(plan)
        savePlans(plans)
        NotificationCenter.default.post(name: plansDidChangeNotification, object: nil)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The plan the tabs open on, or the sample plan when there are none at all.
    nonisolated static func nextPlan() -> HikePlan {
        primaryPlan(in: loadPlans()) ?? .sample
    }

    /// The soonest hike that hasn't already passed — a hike dated today still counts.
    nonisolated static func upcomingPlan(in plans: [HikePlan], now: Date = Date(), calendar: Calendar = .current) -> HikePlan? {
        let today = calendar.startOfDay(for: now)
        return plans
            .filter { calendar.startOfDay(for: $0.date) >= today }
            .min { $0.date < $1.date }
    }

    nonisolated static func upcomingPlan() -> HikePlan? {
        upcomingPlan(in: loadPlans())
    }

    /// The hike a screen should show as current: the soonest upcoming one, or — when every
    /// plan is in the past — the most recent, so a screen still has something real to show.
    /// Anything answering "what's my next hike?" (the assistant, Siri) should use
    /// `upcomingPlan` instead, which is nil rather than a finished hike.
    nonisolated static func primaryPlan(in plans: [HikePlan], now: Date = Date(), calendar: Calendar = .current) -> HikePlan? {
        upcomingPlan(in: plans, now: now, calendar: calendar) ?? plans.max { $0.date < $1.date }
    }

    /// Whole calendar days from `now` to `date`; 0 when it's today.
    nonisolated static func daysUntil(_ date: Date, from now: Date = Date(), calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    private nonisolated static func savePlans(_ plans: [HikePlan]) {
        guard let url = plansFileURL, let data = try? JSONEncoder().encode(plans) else {
            return
        }

        try? data.write(to: url, options: .atomic)
    }
}
