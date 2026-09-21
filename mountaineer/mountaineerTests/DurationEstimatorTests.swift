import Testing
import Foundation
@testable import mountaineer

struct DurationEstimatorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// A past hike that took exactly `ratio` times what Naismith's Rule predicts for its distance and ascent.
    private func hike(ratio: Double, distanceKm: Double = 10, ascent: Double = 600, daysAgo: Double = 30) -> PastHike {
        let predicted = ReadinessCalculator.naismithHours(distanceKilometers: distanceKm, elevationGainMeters: Int(ascent))!
        return PastHike(
            date: now.addingTimeInterval(-daysAgo * 86_400),
            durationHours: predicted * ratio,
            distanceKilometers: distanceKm,
            ascentMeters: ascent
        )
    }

    private func estimate(_ hikes: [PastHike]) -> DurationEstimate? {
        DurationEstimator.estimate(lengthKilometers: 10, elevationGainMeters: 1000, pastHikes: hikes, now: now)
    }

    // 10 km each way is 20 km walked: 20 km = 12.43 mi -> 4.14 h, plus 1000 m = 3281 ft -> 1.64 h.
    private let standard = 5.7829

    // MARK: - Standard estimate

    @Test func standardEstimateWalksTheLengthTwiceAndClimbsOnce() throws {
        let hours = try #require(DurationEstimator.standardHours(lengthKilometers: 10, elevationGainMeters: 1000))
        #expect(abs(hours - standard) < 0.01)
    }

    @Test func noEstimateWithoutLengthAndGain() {
        #expect(DurationEstimator.estimate(lengthKilometers: 0, elevationGainMeters: 1000, pastHikes: [], now: now) == nil)
        #expect(DurationEstimator.estimate(lengthKilometers: 10, elevationGainMeters: 0, pastHikes: [], now: now) == nil)
    }

    // MARK: - Personalizing

    @Test func noHistoryGivesTheStandardEstimate() throws {
        let result = try #require(estimate([]))
        #expect(!result.isPersonalized)
        #expect(result.basedOnHikes == 0)
        #expect(abs(result.hours - standard) < 0.01)
    }

    @Test func twoHikesAreNotEnoughToPersonalize() throws {
        let result = try #require(estimate([hike(ratio: 1.5), hike(ratio: 1.5)]))
        #expect(!result.isPersonalized)
        #expect(abs(result.hours - standard) < 0.01)
    }

    @Test func slowerThanTheRuleLengthensTheEstimate() throws {
        let result = try #require(estimate([hike(ratio: 1.2), hike(ratio: 1.3), hike(ratio: 1.5)]))
        #expect(result.isPersonalized)
        #expect(result.basedOnHikes == 3)
        #expect(abs(result.hours - standard * 1.3) < 0.01)
    }

    @Test func fasterThanTheRuleShortensTheEstimate() throws {
        let result = try #require(estimate([hike(ratio: 0.8), hike(ratio: 0.9), hike(ratio: 0.85)]))
        #expect(abs(result.hours - standard * 0.85) < 0.01)
    }

    @Test func evenCountUsesTheMiddlePairsAverage() throws {
        let result = try #require(estimate([hike(ratio: 1.0), hike(ratio: 1.2), hike(ratio: 1.4), hike(ratio: 1.6)]))
        #expect(abs(result.hours - standard * 1.3) < 0.01)
    }

    @Test func oneOutlierDoesNotMoveTheMedian() throws {
        let result = try #require(estimate([hike(ratio: 1.1), hike(ratio: 1.1), hike(ratio: 1.1), hike(ratio: 2.9)]))
        #expect(abs(result.hours - standard * 1.1) < 0.01)
    }

    // MARK: - Which workouts count

    @Test func unusableWorkoutsAreIgnored() throws {
        let unusable = [
            hike(ratio: 1.5, distanceKm: 2, ascent: 300),                    // too short
            hike(ratio: 1.5, distanceKm: 4, ascent: 60),                     // too flat
            PastHike(date: now.addingTimeInterval(-86_400), durationHours: 0.5, distanceKilometers: 3, ascentMeters: 150), // under 45 minutes
            hike(ratio: 1.5, daysAgo: 400),                                  // older than a year
            hike(ratio: 3.5),                                                // glitched: implausibly slow
            hike(ratio: 0.2)                                                 // glitched: implausibly fast
        ]
        // Two good ones plus all of the above is still only two.
        let result = try #require(estimate(unusable + [hike(ratio: 1.5), hike(ratio: 1.5)]))
        #expect(!result.isPersonalized)

        let withThird = try #require(estimate(unusable + [hike(ratio: 1.5), hike(ratio: 1.5), hike(ratio: 1.5)]))
        #expect(withThird.isPersonalized)
        #expect(withThird.basedOnHikes == 3)
    }

    @Test func theFactorIsCapped() throws {
        let slow = try #require(estimate([hike(ratio: 2.8), hike(ratio: 2.8), hike(ratio: 2.8)]))
        #expect(abs(slow.hours - standard * 2.0) < 0.01)

        let fast = try #require(estimate([hike(ratio: 0.45), hike(ratio: 0.45), hike(ratio: 0.45)]))
        #expect(abs(fast.hours - standard * 0.6) < 0.01)
    }

    // MARK: - What is stored

    @Test func storedHoursRoundToWholeHoursAndNeverDropBelowOne() {
        func stored(_ hours: Double) -> Int {
            DurationEstimator.storedHours(for: DurationEstimate(hours: hours, isPersonalized: false, basedOnHikes: 0))
        }
        #expect(stored(4.4) == 4)
        #expect(stored(4.6) == 5)
        #expect(stored(0.3) == 1)
    }

    @Test func explanationSaysWhichPaceItUsed() {
        let personal = DurationEstimator.explanation(for: DurationEstimate(hours: 5, isPersonalized: true, basedOnHikes: 7))
        #expect(personal.contains("7 of your hikes"))

        let standardText = DurationEstimator.explanation(for: DurationEstimate(hours: 5, isPersonalized: false, basedOnHikes: 0))
        #expect(standardText.contains("standard pace"))
    }
}
