import Testing
import Foundation
@testable import mountaineer

struct ClimateNormalsServiceTests {
    // MARK: - Which sampled days count as "around" the target date

    @Test func aNearbyDateIsWithinTheWindow() {
        #expect(ClimateNormalsService.isWithinWindow(month: 9, day: 27, targetMonth: 9, targetDay: 29))
        #expect(ClimateNormalsService.isWithinWindow(month: 10, day: 2, targetMonth: 9, targetDay: 29))
    }

    @Test func aDistantDateIsRejected() {
        #expect(!ClimateNormalsService.isWithinWindow(month: 9, day: 1, targetMonth: 9, targetDay: 29))
    }

    @Test func theWindowWrapsAroundNewYear() {
        // Dec 30 is 3 days from Jan 2, the same as any other pair 3 days apart — the calendar
        // year boundary shouldn't make them look far apart.
        #expect(ClimateNormalsService.isWithinWindow(month: 12, day: 30, targetMonth: 1, targetDay: 2))
        #expect(!ClimateNormalsService.isWithinWindow(month: 12, day: 20, targetMonth: 1, targetDay: 2))
    }

    // MARK: - Summarizing the archive response

    private func response(_ days: [(date: String, high: Double?, low: Double?, precipitation: Double?, wind: Double?)]) -> ClimateNormalsService.ArchiveResponse {
        ClimateNormalsService.ArchiveResponse(daily: .init(
            time: days.map(\.date),
            temperatureMax: days.map(\.high),
            temperatureMin: days.map(\.low),
            precipitationSum: days.map(\.precipitation),
            windSpeedMax: days.map(\.wind)
        ))
    }

    private var targetDate: Date {
        DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 9, day: 29).date!
    }

    @Test func averagesOnlyTheDaysWithinTheWindow() throws {
        let sample = response([
            (date: "2015-09-28", high: 20, low: 10, precipitation: 0, wind: 10),
            (date: "2016-09-29", high: 22, low: 12, precipitation: 5, wind: 14),
            (date: "2017-09-30", high: 24, low: 14, precipitation: 0, wind: 12),
            // Far outside the window — must not pull the average toward it.
            (date: "2018-01-15", high: -10, low: -20, precipitation: 50, wind: 60)
        ])

        let normal = try #require(ClimateNormalsService.summarize(sample, around: targetDate))
        #expect(normal.averageHighTemperature == 22) // (20+22+24)/3
        #expect(normal.averageLowTemperature == 12)  // (10+12+14)/3
        #expect(normal.averageWindSpeed == 12)        // (10+14+12)/3
    }

    @Test func rainyDayChanceIsTheFractionOfSampledDaysWithMeasurableRain() throws {
        let sample = response([
            (date: "2015-09-29", high: 20, low: 10, precipitation: 5.0, wind: 10),  // rainy
            (date: "2016-09-29", high: 20, low: 10, precipitation: 0.2, wind: 10),  // below threshold
            (date: "2017-09-29", high: 20, low: 10, precipitation: 0.0, wind: 10),
            (date: "2018-09-29", high: 20, low: 10, precipitation: 3.0, wind: 10)   // rainy
        ])

        let normal = try #require(ClimateNormalsService.summarize(sample, around: targetDate))
        #expect(normal.rainyDayChance == 50) // 2 of 4 days
    }

    @Test func noMatchingDaysGivesNoNormal() {
        let sample = response([(date: "2015-01-01", high: 5, low: -2, precipitation: 0, wind: 5)])
        #expect(ClimateNormalsService.summarize(sample, around: targetDate) == nil)
    }

    @Test func missingValuesAreSkippedNotCrashed() throws {
        // A gap in the archive (a null day) shouldn't take down the whole average.
        let sample = response([
            (date: "2015-09-29", high: 20, low: 10, precipitation: 0, wind: 10),
            (date: "2016-09-29", high: nil, low: nil, precipitation: nil, wind: nil)
        ])

        let normal = try #require(ClimateNormalsService.summarize(sample, around: targetDate))
        #expect(normal.averageHighTemperature == 20)
    }

    @Test func aMissingWindArrayStillGivesTemperatureAndRain() throws {
        let sample = ClimateNormalsService.ArchiveResponse(daily: .init(
            time: ["2015-09-29"],
            temperatureMax: [20],
            temperatureMin: [10],
            precipitationSum: [0],
            windSpeedMax: nil
        ))

        let normal = try #require(ClimateNormalsService.summarize(sample, around: targetDate))
        #expect(normal.averageHighTemperature == 20)
        #expect(normal.averageWindSpeed == 0)
    }
}
