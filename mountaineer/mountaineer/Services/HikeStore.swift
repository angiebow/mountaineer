import Foundation

enum HikeStore {
    nonisolated static let plansDidChangeNotification = Notification.Name("HikeStore.plansDidChange")
    private static let plansFileName = "hikePlans.json"

    // Siri/Shortcuts (ScheduleHikeIntent) run inside this same app target — there's no
    // separate App Intents extension — so plain per-app storage is all that's needed
    // here; it doesn't require the App Group entitlement at all. That's important on
    // this device: the App Group container was failing to resolve at the OS level
    // ("Using kCFPreferencesAnyUser with a container is only allowed for System
    // Containers, detaching from cfprefsd"), a known rough edge with personal/free
    // Apple Developer accounts, which silently broke every UserDefaults(suiteName:)
    // read and write. If the widget extension later needs this data, it will need the
    // App Group problem solved separately (e.g. a paid developer account) since a
    // widget is a genuinely separate process/sandbox and can't use this file.
    private static var plansFileURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(plansFileName)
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
    }

    nonisolated static func nextPlan() -> HikePlan {
        loadPlans().first ?? .sample
    }

    private nonisolated static func savePlans(_ plans: [HikePlan]) {
        guard let url = plansFileURL, let data = try? JSONEncoder().encode(plans) else {
            return
        }

        try? data.write(to: url, options: .atomic)
    }
}
