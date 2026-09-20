import Testing
import Foundation
@testable import mountaineer

/// A forecast day's date is midnight at the summit while the hike date is a calendar day
/// picked on the device, so matching is by nearest instant with a 12-hour tolerance — the
/// tolerance is what keeps a hike past the forecast window from being matched to the last
/// day WeatherKit returned.
struct WeatherDayMatchingTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ offset: Double) -> Date {
        base.addingTimeInterval(offset * 86_400)
    }

    @Test func anExactMidnightMatches() {
        #expect(WeatherService.nearestDayIndex(in: [day(0), day(1), day(2)], to: day(1)) == 1)
    }

    @Test func aTimezoneOffsetBetweenDeviceAndSummitStillMatches() {
        #expect(WeatherService.nearestDayIndex(in: [day(0), day(1), day(2)], to: day(1).addingTimeInterval(-3_600)) == 1)
    }

    @Test func theNearerOfTwoDaysWins() {
        #expect(WeatherService.nearestDayIndex(in: [day(0), day(1), day(2)], to: day(1).addingTimeInterval(13 * 3_600)) == 2)
    }

    @Test func aHikePastTheForecastWindowIsRejected() {
        #expect(WeatherService.nearestDayIndex(in: [day(0), day(1)], to: day(5)) == nil)
    }

    @Test func noForecastDaysGiveNoMatch() {
        #expect(WeatherService.nearestDayIndex(in: [], to: day(0)) == nil)
    }
}
