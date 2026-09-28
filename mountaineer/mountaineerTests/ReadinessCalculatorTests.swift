import Testing
import Foundation
@testable import mountaineer

struct ReadinessCalculatorTests {
    // MARK: - Cardio recovery

    @Test func recoveryOverThirtyIsReady() {
        let result = ReadinessCalculator.heartRateRecovery(activeHeartRate: 150, oneMinuteRestHeartRate: 115)
        #expect(result.hrr == 35)
        #expect(result.verdict == .ready)
    }

    @Test func recoveryBetweenTwentyAndThirtyIsBorderline() {
        #expect(ReadinessCalculator.heartRateRecovery(activeHeartRate: 150, oneMinuteRestHeartRate: 125).verdict == .borderline)
        // The boundaries themselves are borderline: ready needs more than 30, not ready less than 20.
        #expect(ReadinessCalculator.heartRateRecovery(activeHeartRate: 150, oneMinuteRestHeartRate: 120).verdict == .borderline)
        #expect(ReadinessCalculator.heartRateRecovery(activeHeartRate: 150, oneMinuteRestHeartRate: 130).verdict == .borderline)
    }

    @Test func recoveryUnderTwentyIsNotReady() {
        #expect(ReadinessCalculator.heartRateRecovery(activeHeartRate: 150, oneMinuteRestHeartRate: 135).verdict == .notReady)
        #expect(ReadinessCalculator.heartRateRecovery(activeHeartRate: 150, oneMinuteRestHeartRate: 131).verdict == .notReady)
    }

    // `recoveryVerdict(forHRR:)` is the same bands read directly for a value Apple Watch already
    // computed (HealthService.latestHeartRateRecovery), rather than derived from an active/rest pair.
    @Test func recoveryVerdictForHRRMatchesTheSameBandsAsTheManualCalculation() {
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 35) == .ready)
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 31) == .ready)
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 30) == .borderline)
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 20) == .borderline)
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 25) == .borderline)
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 19) == .notReady)
        #expect(ReadinessCalculator.recoveryVerdict(forHRR: 5) == .notReady)
    }

    // MARK: - Trail difficulty

    @Test func difficultyNeedsBothDistanceAndElevationGain() {
        #expect(ReadinessCalculator.difficulty(distanceKilometers: 0, elevationGainMeters: 500) == nil)
        #expect(ReadinessCalculator.difficulty(distanceKilometers: 10, elevationGainMeters: 0) == nil)
    }

    @Test func difficultyMatchesTheSoCalHikerAndEnergyMilesFormulas() throws {
        let result = try #require(ReadinessCalculator.difficulty(distanceKilometers: 10, elevationGainMeters: 1000))

        // sqrt(2 x 6.21371 mi x 3280.84 ft) and 6.21371 + 3280.84 / 500
        #expect(abs(result.rating - 201.9) < 0.5)
        #expect(abs(result.energyMiles - 12.78) < 0.01)
        #expect(result.label == "Very Strenuous")
    }

    @Test func aShortEasyHikeIsLabelledEasiest() throws {
        let result = try #require(ReadinessCalculator.difficulty(distanceKilometers: 3, elevationGainMeters: 100))
        #expect(result.label == "Easiest")
    }

    // MARK: - Difficulty tile

    @Test func theTileShowsTheCalculatedLabelAndScore() {
        let summary = ReadinessCalculator.difficultySummary(distanceKilometers: 10, elevationGainMeters: 1000)

        #expect(summary.label == "Very Strenuous")
        #expect(summary.detail == "score 202")
    }

    @Test func theTileAndTheCardBelowItAlwaysAgree() throws {
        for (km, gain) in [(3.0, 100), (5.0, 600), (8.5, 1275), (20.8, 1999)] {
            let card = try #require(ReadinessCalculator.difficulty(distanceKilometers: km, elevationGainMeters: gain))
            let tile = ReadinessCalculator.difficultySummary(distanceKilometers: km, elevationGainMeters: gain)

            #expect(tile.label == card.label)
            #expect(tile.detail == "score \(String(format: "%.0f", card.rating))")
        }
    }

    @Test func theTileSaysWhatIsMissingInsteadOfGuessing() {
        #expect(ReadinessCalculator.difficultySummary(distanceKilometers: 0, elevationGainMeters: 0) == ("--", "add length & gain"))
        #expect(ReadinessCalculator.difficultySummary(distanceKilometers: 0, elevationGainMeters: 500) == ("--", "add trail length"))
        #expect(ReadinessCalculator.difficultySummary(distanceKilometers: 8, elevationGainMeters: 0) == ("--", "add elevation gain"))
    }

    // MARK: - Endurance

    @Test func naismithAllowsAnHourPerThreeMilesAndPerTwoThousandFeet() throws {
        let hours = try #require(ReadinessCalculator.naismithHours(distanceKilometers: 10, elevationGainMeters: 1000))
        #expect(abs(hours - 3.71) < 0.01)
    }

    @Test func naismithNeedsBothDistanceAndElevationGain() {
        #expect(ReadinessCalculator.naismithHours(distanceKilometers: 0, elevationGainMeters: 500) == nil)
    }
}
