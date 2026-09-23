import Foundation
import CoreLocation
import OSLog
import WeatherKit

/// Fetches a real daily forecast for a hike's summit and date from Apple WeatherKit.
///
/// Apple's own type is also called `WeatherService`; inside this file the unqualified
/// name refers to this enum (module scope wins over imports), so Apple's is always
/// written `WeatherKit.WeatherService`.
///
/// Returns the forecast instead of publishing it: `InventoryView` can have two
/// overlapping loads when the user switches plans quickly, and a shared `forecast`
/// property read after an `await` could hand one plan the other's weather.
///
/// Returns nil whenever there's no trustworthy forecast — no summit coordinates, a hike
/// date outside WeatherKit's daily window (about 10 days), or a failed request — so the
/// packing list simply gets no weather-dependent items rather than invented ones.
enum WeatherService {
    private static let logger = Logger(subsystem: "com.angiebow.tldw.mountaineer", category: "WeatherService")

    /// A cheap client-side cut to skip requests that can't possibly return the hike's day;
    /// the exact cutoff is decided by what WeatherKit actually returns (see below). Not private:
    /// the Hikes tab's weather card reads it too, to explain why a forecast isn't showing yet.
    static let maxDaysAheadToRequest = 10

    static func fetchForecast(for hikePlan: HikePlan) async -> WeatherForecast? {
        guard let latitude = hikePlan.latitude,
              let longitude = hikePlan.longitude,
              isWorthRequesting(hikePlan.date) else {
            return nil
        }

        let hikeDayStart = Calendar.current.startOfDay(for: hikePlan.date)
        let location = CLLocation(latitude: latitude, longitude: longitude)

        let days: [DayWeather]
        do {
            let forecast = try await WeatherKit.WeatherService.shared.weather(
                for: location,
                including: .daily(startDate: hikeDayStart.addingTimeInterval(-86_400), endDate: hikeDayStart.addingTimeInterval(2 * 86_400))
            )
            days = Array(forecast)
        } catch {
            // A missing WeatherKit capability or an App ID that hasn't propagated yet
            // fails here — log it, since returning nil alone would look identical to
            // "date out of range".
            logger.error("WeatherKit request failed: \(error.localizedDescription)")
            return nil
        }

        guard let index = nearestDayIndex(in: days.map(\.date), to: hikeDayStart) else {
            return nil
        }
        let day = days[index]

        // The daily low, not the high: the packing list uses temperature to decide whether
        // insulation is needed, and the cold end of the day (pre-dawn summit pushes, camp
        // overnight) is what a hiker actually has to be prepared for.
        return WeatherForecast(
            temperature: Int(day.lowTemperature.converted(to: .celsius).value.rounded()),
            precipitationChance: Int((day.precipitationChance * 100).rounded()),
            windSpeed: Int(day.wind.speed.converted(to: .kilometersPerHour).value.rounded()),
            conditions: day.condition.description
        )
    }

    /// Index of the date nearest `target`, or nil if none is within 12 hours of it. A day's
    /// `date` is midnight *at the summit*, while the hike date is a calendar day chosen on
    /// the device — so match by nearest instant, not by equality. The tolerance is what
    /// stops a hike beyond the forecast window from being silently matched to the last day
    /// WeatherKit did return.
    static func nearestDayIndex(in dates: [Date], to target: Date) -> Int? {
        guard let index = dates.indices.min(by: { abs(dates[$0].timeIntervalSince(target)) < abs(dates[$1].timeIntervalSince(target)) }),
              abs(dates[index].timeIntervalSince(target)) <= 12 * 3600 else {
            return nil
        }
        return index
    }

    /// Whole calendar days between `now` and `date` (negative if `date` has passed). Shared by
    /// `isWorthRequesting`/`unavailableReason` and the Hikes tab's decision to fall back to
    /// `ClimateNormalsService` once a hike is further out than WeatherKit's window.
    static func daysAhead(of date: Date, now: Date = Date()) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    private static func isWorthRequesting(_ date: Date) -> Bool {
        (0...maxDaysAheadToRequest).contains(daysAhead(of: date))
    }

    /// Why `fetchForecast` would return nil for a hike with this date and coordinates — the Hikes
    /// tab's weather card shows this instead of leaving a blank space. Checked in the same order
    /// `fetchForecast` itself would rule it out, so it never contradicts a forecast that shows up a
    /// moment later. `hasCoordinates` rather than the coordinates themselves: nothing here needs
    /// their value, just whether they're set.
    static func unavailableReason(forDate date: Date, hasCoordinates: Bool, now: Date = Date()) -> String {
        guard hasCoordinates else {
            return "Add summit coordinates in Edit Hike to see a forecast."
        }
        let days = daysAhead(of: date, now: now)
        if days < 0 { return "This hike's date has passed." }
        if days > maxDaysAheadToRequest { return "Forecasts open up about \(maxDaysAheadToRequest) days before the hike." }
        return "Forecast unavailable right now."
    }
}
