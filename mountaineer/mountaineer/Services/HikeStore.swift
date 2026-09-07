import Foundation

enum HikeStore {
    nonisolated static let plansDidChangeNotification = Notification.Name("HikeStore.plansDidChange")
    private static let currentPlanKey = "currentHikePlan"
    private static let plansKey = "hikePlans"
    private static let sharedDefaults = UserDefaults(suiteName: "group.com.angiebow.tldw.mountaineer") ?? .standard

    nonisolated static func loadPlans() -> [HikePlan] {
        guard let data = sharedDefaults.data(forKey: plansKey),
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
        guard let data = try? JSONEncoder().encode(plans) else {
            return
        }

        sharedDefaults.set(data, forKey: plansKey)
    }

    nonisolated static func loadCurrentPlan() -> HikePlan? {
        guard let data = sharedDefaults.data(forKey: currentPlanKey) else {
            return nil
        }

        return try? JSONDecoder().decode(HikePlan.self, from: data)
    }

    nonisolated static func saveCurrentPlan(_ plan: HikePlan) {
        savePlan(plan)

        guard let data = try? JSONEncoder().encode(plan) else {
            return
        }

        sharedDefaults.set(data, forKey: currentPlanKey)
    }
}