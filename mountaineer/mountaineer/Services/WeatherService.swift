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
    /// the exact cutoff is decided by what WeatherKit actually returns (see below).
    private static let maxDaysAheadToRequest = 10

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

    private static func isWorthRequesting(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: date)).day
        return days.map { (0...maxDaysAheadToRequest).contains($0) } ?? false
    }
}
