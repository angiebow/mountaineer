import Foundation

/// One of the user's own past hikes or climbing walks, read from Health.
struct PastHike: Equatable {
    let date: Date
    let durationHours: Double
    let distanceKilometers: Double
    /// Total ascent, as Apple Watch records it in the workout's metadata.
    let ascentMeters: Double
}

struct DurationEstimate: Equatable {
    let hours: Double
    /// True when the standard estimate was scaled by the user's own pace.
    let isPersonalized: Bool
    /// How many of the user's past hikes that pace came from (0 for the standard estimate).
    let basedOnHikes: Int
}

/// Estimates how long a whole hike takes, up and back.
///
/// The baseline is Naismith's Rule (the one `ReadinessCalculator` already uses) applied to the whole
/// day: `lengthKilometers` is the route one way and the elevation gain is climbed once, so the
/// distance walked is twice the length. Then the user's own data adjusts it: for each of their past
/// hikes, Naismith's Rule predicts a time from the distance and ascent Apple Watch recorded, and the
/// ratio of their actual time to that prediction says how much faster or slower than the rule they
/// really are. The median ratio scales the estimate.
///
/// Needs `minimumHikes` usable workouts. With fewer, or no Health access, it returns the standard
/// estimate and says so, rather than inventing a personal pace from too little data.
enum DurationEstimator {
    static let minimumHikes = 3

    private static let historyDays = 365
    /// Short or flat outings say little about how the user handles a mountain, and a workout
    /// without recorded ascent can't be compared with Naismith's Rule at all.
    private static let minimumDistanceKilometers = 3.0
    private static let minimumDurationHours = 0.75
    private static let minimumAscentMeters = 100.0
    /// A ratio outside this is a mislabelled or glitched workout, not a pace.
    private static let plausibleRatios = 0.4...3.0
    /// However the median comes out, never scale the standard estimate by more than this.
    private static let factorRange = 0.6...2.0

    static func standardHours(lengthKilometers: Double, elevationGainMeters: Int) -> Double? {
        ReadinessCalculator.naismithHours(distanceKilometers: 2 * lengthKilometers, elevationGainMeters: elevationGainMeters)
    }

    /// How long the hike took compared with what Naismith's Rule predicts for its distance and ascent.
    static func ratio(of hike: PastHike) -> Double? {
        guard let predicted = ReadinessCalculator.naismithHours(
            distanceKilometers: hike.distanceKilometers,
            elevationGainMeters: Int(hike.ascentMeters.rounded())
        ), predicted > 0 else {
            return nil
        }
        return hike.durationHours / predicted
    }

    static func usableRatios(from hikes: [PastHike], now: Date = Date()) -> [Double] {
        let cutoff = now.addingTimeInterval(-Double(historyDays) * 86_400)

        return hikes
            .filter {
                $0.date >= cutoff
                    && $0.distanceKilometers >= minimumDistanceKilometers
                    && $0.durationHours >= minimumDurationHours
                    && $0.ascentMeters >= minimumAscentMeters
            }
            .compactMap(ratio(of:))
            .filter { plausibleRatios.contains($0) }
    }

    /// The user's typical ratio to the standard rule, and how many hikes it came from.
    static func paceFactor(from hikes: [PastHike], now: Date = Date()) -> (factor: Double, count: Int)? {
        let ratios = usableRatios(from: hikes, now: now).sorted()
        guard ratios.count >= minimumHikes else { return nil }

        let middle = ratios.count / 2
        let median = ratios.count.isMultiple(of: 2) ? (ratios[middle - 1] + ratios[middle]) / 2 : ratios[middle]
        return (min(max(median, factorRange.lowerBound), factorRange.upperBound), ratios.count)
    }

    /// nil until the hike has both a length and an elevation gain.
    static func estimate(lengthKilometers: Double, elevationGainMeters: Int, pastHikes: [PastHike], now: Date = Date()) -> DurationEstimate? {
        guard let standard = standardHours(lengthKilometers: lengthKilometers, elevationGainMeters: elevationGainMeters) else {
            return nil
        }
        guard let pace = paceFactor(from: pastHikes, now: now) else {
            return DurationEstimate(hours: standard, isPersonalized: false, basedOnHikes: 0)
        }
        return DurationEstimate(hours: standard * pace.factor, isPersonalized: true, basedOnHikes: pace.count)
    }

    /// What the Duration tile says about where its number came from, for the tap-through.
    static func explanation(for estimate: DurationEstimate, healthConnected: Bool = true) -> String {
        let assumption = "Total time on the trail, up and back, from the trail length (walked twice) and elevation gain (climbed once) with Naismith's Rule."
        if estimate.isPersonalized {
            return "\(assumption)\n\nScaled to your pace, from \(estimate.basedOnHikes) of your hikes and walks in Health over the past year that recorded distance and ascent."
        }
        let scaling = "With at least \(minimumHikes) hikes or walks in Health that recorded distance and ascent (Apple Watch does), it is scaled to your own pace."
        return "\(assumption)\n\nThis is the standard pace. \(healthConnected ? "" : "Health isn't connected yet. ")\(scaling)"
    }

    /// The whole-hour figure stored on the plan (`HikePlan.durationHours`), which the packing list,
    /// training text, assistant and Siri read; never below one hour.
    static func storedHours(for estimate: DurationEstimate) -> Int {
        max(1, Int(estimate.hours.rounded()))
    }
}
