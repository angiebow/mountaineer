import Foundation
import FoundationModels
import CoreLocation

/// Wraps `MountainDatabase.rankedMatches` — lets the model resolve a mountain name from
/// free text (possibly misheard/misspelled) before scheduling or asking about it.
struct FindMountainTool: Tool {
    let name = "findMountain"
    let description = "Looks up a mountain by name, tolerating misheard or misspelled input. Returns the best match with its elevation, region, and coordinates."

    @Generable
    struct Arguments {
        @Guide(description: "The mountain name as heard or typed, possibly misspelled or a rough phonetic guess")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        let matches = MountainDatabase.rankedMatches(for: arguments.query, limit: 3)
        guard let best = matches.first else {
            return "No known mountain matches \"\(arguments.query)\". Ask the user to clarify or spell it out."
        }

        let elevationText = best.mountain.elevationMeters.map { "\($0)m" } ?? "unknown elevation"
        var result = "Best match: \(best.mountain.name) (\(elevationText)) in \(best.mountain.region), confidence \(String(format: "%.2f", best.confidence))."

        let alternatives = matches.dropFirst()
        if !alternatives.isEmpty {
            let names = alternatives.map(\.mountain.name).joined(separator: ", ")
            result += " Other possible matches: \(names)."
        }

        return result
    }
}

/// Stages a hike via `PendingHikeStore` — it never calls `HikeStore.savePlan` directly.
/// Re-resolves the mountain internally rather than trusting the model to carry
/// elevation/coordinates forward accurately from a prior `findMountain` call — safer
/// than relying on the model to propagate structured data between tool calls exactly.
///
/// This is the hard confirmation gate called for in
/// agentic_workflow_foundation_models.md §7: the session instructions still tell the
/// model to confirm the mountain and date with the user before calling this tool, but
/// that's just good conversational behavior now, not the actual safety mechanism —
/// even if the model calls this tool eagerly or is tricked into it, nothing is
/// persisted to the Hikes tab until the user taps Confirm on the native card in
/// `HikesView`, which the model has no way to trigger itself. That's the same
/// UI-level guarantee `ScheduleHikeIntent.perform()`'s `requestConfirmation` gives the
/// declarative Siri path, reproduced for the free-form assistant path.
struct ScheduleHikeTool: Tool {
    let name = "scheduleHike"
    let description = "Stages a hike to a mountain on a given date for the user to confirm. This does not save it yet — the user must confirm it inside the app before it's added to the Hikes tab. Only call this after the user has confirmed the mountain and date out loud."

    @Generable
    struct Arguments {
        @Guide(description: "The mountain name, exactly as previously resolved by findMountain")
        var mountainName: String
        @Guide(description: "The hike date in YYYY-MM-DD format")
        var date: String
    }

    func call(arguments: Arguments) async throws -> String {
        guard let match = MountainDatabase.rankedMatches(for: arguments.mountainName, limit: 1).first else {
            return "Could not resolve \"\(arguments.mountainName)\" to a known mountain. Call findMountain first."
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: arguments.date) else {
            return "Could not parse date \"\(arguments.date)\". Expected YYYY-MM-DD."
        }

        let mountain = match.mountain
        let pending = PendingHike(
            mountainName: mountain.name,
            region: mountain.region,
            elevationMeters: mountain.elevationMeters,
            latitude: mountain.latitude,
            longitude: mountain.longitude,
            date: date
        )

        PendingHikeStore.stage(pending)

        return "Staged \(mountain.name) in \(mountain.region) on \(pending.formattedDate) — open Mountaineer and tap Confirm on the Hikes tab to save it."
    }
}

/// Wraps `HikeStore.upcomingPlan()` — mirrors `HikeProgressIntent`.
struct GetHikingProgressTool: Tool {
    let name = "getHikingProgress"
    let description = "Gets the user's next scheduled hike: mountain, date, elevation gain, and planned duration."

    @Generable
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        guard let plan = HikeStore.upcomingPlan() else {
            return "The user has no upcoming hikes scheduled."
        }

        return "Next hike: \(plan.name) in \(plan.location) on \(plan.formattedDate). " +
            "Height \(plan.formattedHeight), length \(plan.formattedLength), " +
            "elevation gain \(plan.elevationGain)m, planned duration \(plan.durationHours)h."
    }
}

/// Wraps `ReadinessCalculator` against the user's next scheduled hike — mirrors the
/// Readiness tab's difficulty, endurance, and cardio-recovery cards. The cardio check
/// needs a live manual heart-rate-test reading — `TrainingView`'s own
/// `activeHeartRateText`/`recoveryHeartRateText` are ephemeral `@State`, never
/// persisted — so rather than a fourth data store, the model asks the user for those
/// two numbers in conversation (same spirit as the step test itself: a live reading
/// taken when asked, not a stored fact) and passes them through as optional arguments.
struct CheckReadinessTool: Tool {
    let name = "checkReadiness"
    let description = "Checks whether the user's training so far is sufficient for their next scheduled hike, using trail difficulty, endurance, and (if the user provides a recent cardio step-test reading) heart-rate recovery."

    @Generable
    struct Arguments {
        @Guide(description: "Heart rate in bpm measured immediately after a 15-minute step test, if the user has just done one or reports a recent result. Omit if not provided.")
        var activeHeartRate: Double?
        @Guide(description: "Heart rate in bpm measured exactly 1 minute after stopping the step test. Omit if not provided.")
        var oneMinuteRestHeartRate: Double?
    }

    func call(arguments: Arguments) async throws -> String {
        guard let plan = HikeStore.upcomingPlan() else {
            return "The user has no upcoming hike, so there's nothing to check readiness against."
        }

        var parts: [String] = []

        if let difficulty = ReadinessCalculator.difficulty(distanceKilometers: plan.lengthKilometers, elevationGainMeters: plan.elevationGain) {
            parts.append("Trail difficulty: \(difficulty.label) (score \(String(format: "%.0f", difficulty.rating)), \(String(format: "%.1f", difficulty.energyMiles)) energy miles).")
        } else {
            parts.append("Trail difficulty can't be estimated yet — the plan is missing trail length and/or elevation gain.")
        }

        if let neededHours = ReadinessCalculator.naismithHours(distanceKilometers: plan.lengthKilometers, elevationGainMeters: plan.elevationGain) {
            parts.append("Naismith's Rule estimates about \(String(format: "%.1f", neededHours)) hours of continuous effort needed.")
        }

        if let activeHeartRate = arguments.activeHeartRate, let oneMinuteRestHeartRate = arguments.oneMinuteRestHeartRate {
            let result = ReadinessCalculator.heartRateRecovery(activeHeartRate: activeHeartRate, oneMinuteRestHeartRate: oneMinuteRestHeartRate)
            parts.append("Cardio recovery: \(String(format: "%.0f", result.hrr)) bpm recovered in 1 minute — \(result.verdict.rawValue).")
        } else {
            parts.append("For a cardio recovery check, ask the user to do a 15-minute step test and report their active and 1-minute-recovery heart rate.")
        }

        return parts.joined(separator: " ")
    }
}

/// Wraps `HikePlan.generatePackingList` against the user's next scheduled hike — mirrors
/// `PackingStatusIntent`, but returns the full categorized list rather than just what's
/// missing.
struct GeneratePackingListTool: Tool {
    let name = "generatePackingList"
    let description = "Generates the recommended packing checklist for the user's next scheduled hike, grouped by category."

    @Generable
    struct Arguments {}

    func call(arguments: Arguments) async throws -> String {
        guard let plan = HikeStore.upcomingPlan() else {
            return "The user has no upcoming hike, so there's no packing list to generate."
        }

        let items = plan.generatePackingList()
        let byCategory = Dictionary(grouping: items, by: \.category)

        return byCategory
            .sorted { $0.key < $1.key }
            .map { category, items in "\(category): \(items.map(\.title).joined(separator: ", "))" }
            .joined(separator: "\n")
    }
}

/// Wraps `HealthService` — reads whatever HealthKit data is already authorized and
/// cached. Does not itself request authorization or perform a fresh fetch, since Tool
/// calls should stay fast and side-effect-light; the assistant surface fetches once on
/// appear (see HikeAssistantService).
struct GetHealthSummaryTool: Tool {
    let name = "getHealthSummary"
    let description = "Gets the user's recent activity from Apple Health: workouts, steps, active energy, distance, and resting heart rate over the last 7 days."

    @Generable
    struct Arguments {}

    private let healthService: HealthService

    init(healthService: HealthService) {
        self.healthService = healthService
    }

    @MainActor
    func call(arguments: Arguments) async throws -> String {
        guard healthService.authorizationState == .authorized else {
            return "Health access isn't enabled, so no activity data is available."
        }

        guard let activity = healthService.recentActivity else {
            return "No health data has been loaded yet."
        }

        var parts = ["\(activity.workoutCount) workout(s) totaling \(activity.totalMinutes) minutes in the last 7 days."]

        if let summary = healthService.activitySummary {
            if let steps = summary.stepCount { parts.append("\(Int(steps)) steps.") }
            if let energy = summary.activeEnergyBurned { parts.append("\(Int(energy)) kcal active energy.") }
            if let distance = summary.distanceKilometers { parts.append(String(format: "%.1f km covered.", distance)) }
            if let restingHR = summary.restingHeartRate { parts.append("\(Int(restingHR)) bpm resting heart rate.") }
        }

        if let longestWalk = healthService.longestWalkDuration {
            parts.append(String(format: "Longest walk in the last 90 days: %.1f hours.", longestWalk / 3600))
        }

        return parts.joined(separator: " ")
    }
}

/// Answers route questions for the next upcoming hike ("how long is it?", "how far is the
/// summit from here?") from what the plan actually stores: the summit coordinates, the trail
/// length and elevation gain (fetched from OpenStreetMap or typed in), and a Naismith's Rule
/// time for that trail. Reads whatever location fix is already available rather than requesting
/// authorization or forcing a fresh update, for the same reason `GetHealthSummaryTool` doesn't
/// perform a fresh HealthKit fetch: tool calls should stay fast and side-effect-light.
///
/// The distance from the user's current location is deliberately given as a bare straight-line
/// figure with no time attached: hiking pace applies to the trail, not to getting to the
/// trailhead, and dividing that distance by a walking speed produced answers like "140 hours"
/// for someone in another city.
struct GetRouteTool: Tool {
    let name = "getRoute"
    let description = "Gets the route for the user's next upcoming hike: the summit coordinates, the planned trail length, elevation gain and estimated hiking time when known, and the straight-line distance from the user's current location if location access is available."

    @Generable
    struct Arguments {}

    private let locationService: LocationService

    init(locationService: LocationService) {
        self.locationService = locationService
    }

    @MainActor
    func call(arguments: Arguments) async throws -> String {
        guard let plan = HikeStore.upcomingPlan() else {
            return "The user has no upcoming hike, so there's no route to check."
        }

        var straightLineKilometers: Double?
        let isAuthorized = locationService.authorizationStatus == .authorizedWhenInUse || locationService.authorizationStatus == .authorizedAlways
        if isAuthorized, let current = locationService.currentLocation, let latitude = plan.latitude, let longitude = plan.longitude {
            straightLineKilometers = current.distance(from: CLLocation(latitude: latitude, longitude: longitude)) / 1000
        }

        return Self.summary(for: plan, straightLineKilometers: straightLineKilometers)
    }

    static func summary(for plan: HikePlan, straightLineKilometers: Double?) -> String {
        var parts: [String] = []

        if let latitude = plan.latitude, let longitude = plan.longitude {
            parts.append("Summit of \(plan.name) is at \(String(format: "%.4f", latitude)), \(String(format: "%.4f", longitude)).")
        } else {
            parts.append("\(plan.name)'s summit coordinates aren't known yet.")
        }

        if let hours = ReadinessCalculator.naismithHours(distanceKilometers: plan.lengthKilometers, elevationGainMeters: plan.elevationGain) {
            parts.append("The planned trail is \(String(format: "%.1f", plan.lengthKilometers)) km with \(plan.elevationGain) m of elevation gain, about \(String(format: "%.1f", hours)) hours by Naismith's Rule.")
        } else if plan.lengthKilometers > 0 {
            parts.append("The planned trail is \(String(format: "%.1f", plan.lengthKilometers)) km; its elevation gain isn't known yet, so a hiking time can't be estimated.")
        } else {
            parts.append("The plan has no trail length or elevation gain yet.")
        }

        if let straightLineKilometers {
            parts.append(String(format: "The summit is %.1f km in a straight line from the user's current location — that is not the trail distance or a hiking time.", straightLineKilometers))
        } else if plan.latitude != nil {
            parts.append("The user's current location isn't available, so their distance from the summit can't be computed.")
        }

        return parts.joined(separator: " ")
    }
}

/// Wraps `ShoppingSource.general`/`buildURL` — the same search-link logic
/// `EcommerceNavigationView` uses for packing-list items — as a tool so the model can
/// answer "where can I buy X?" for any gear the user names, not just items already on
/// a generated packing list. Builds search-URL links rather than calling a real product
/// API: no product/price data, but no API credentials to manage either.
struct FindProductTool: Tool {
    let name = "findProduct"
    let description = "Finds shopping links to buy or research a piece of hiking gear."

    @Generable
    struct Arguments {
        @Guide(description: "The gear item to search for, e.g. \"hiking boots\" or \"trekking poles\"")
        var query: String
    }

    func call(arguments: Arguments) async throws -> String {
        let links = ShoppingSource.general.compactMap { source -> String? in
            guard let url = source.buildURL(forItem: arguments.query) else { return nil }
            return "\(source.name): \(url.absoluteString)"
        }

        guard !links.isEmpty else {
            return "Couldn't build shopping links for \"\(arguments.query)\"."
        }

        return "Shopping links for \"\(arguments.query)\":\n" + links.joined(separator: "\n")
    }
}

/// Wraps `AgentMemoryStore` — the cross-session half of Selective Memory. Unlike
/// `HikeAssistantService`'s `conversationSummary` (compressed automatically by token
/// budget, and gone once the app relaunches), a fact recorded here is an explicit choice by
/// the model that something is worth keeping past the current conversation entirely, and
/// persists to disk so a brand-new session on a different day still knows it.
struct RememberFactTool: Tool {
    let name = "rememberFact"
    let description = "Persists a short fact about the user's gear, preferences, or recurring constraints so it's remembered in future conversations, not just this one. Only call this for something genuinely worth recalling later (e.g. gear the user already owns, a recurring physical constraint, a standing preference) — not a one-off detail about the current hike already covered by findMountain, scheduleHike, or checkReadiness."

    @Generable
    struct Arguments {
        @Guide(description: "A short, self-contained fact worth remembering across future conversations, e.g. \"Already owns trekking poles\" or \"Prefers to avoid rain on summit day\"")
        var fact: String
    }

    func call(arguments: Arguments) async throws -> String {
        let wasNew = AgentMemoryStore.remember(arguments.fact)
        return wasNew ? "Noted for future conversations: \(arguments.fact)" : "Already remembered — no change."
    }
}
