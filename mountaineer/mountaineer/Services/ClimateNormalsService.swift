import Foundation

/// What's typical for a place on a given day of the year, from actual past weather — not a
/// forecast, and never presented as one. `HikesView`'s weather card falls back to this once a hike
/// is further out than WeatherKit's ~10-day window, where no service can give a real forecast.
struct ClimateNormal: Equatable {
    let averageHighTemperature: Int
    let averageLowTemperature: Int
    /// Percentage of sampled days that had measurable rain — a historical frequency, not a
    /// forecast probability, but shown the same way (`WeatherCard` labels the whole block as
    /// "typical", so the distinction is on the card, not smuggled into this one number).
    let rainyDayChance: Int
    let averageWindSpeed: Int
    /// How many years of history this was averaged from, shown so the number can be judged, not
    /// just trusted.
    let yearsOfData: Int
}

/// Computes `ClimateNormal`s from Open-Meteo's free historical archive (ERA5 reanalysis, no key,
/// no capability to enable) — chosen over WeatherKit's own iOS 18+ climatology corner because that
/// API is thin on documentation and untested against real data, where Open-Meteo's archive is
/// well-documented and this app already has precedent using it.
///
/// `nonisolated`: the project defaults every type to `@MainActor`, but `summarize` below does real
/// work — thousands of `Calendar` computations over 15 years of daily data — and running that on
/// the main actor after the network `await` returned was freezing the UI for however long it took,
/// blocking every other button and tab until it finished. Nothing here touches UI state, so there's
/// no reason it needs the main actor at all; `nonisolated` runs the whole thing on a background
/// thread instead, `await`ed from `HikesView` like any other async call.
nonisolated enum ClimateNormalsService {
    private static let archiveEndpoint = URL(string: "https://archive-api.open-meteo.com/v1/archive")!
    /// Full calendar years of history to average over. Ending last year, not this one, so the
    /// window is stable regardless of when it's queried, and safely clear of ERA5's few-day
    /// publication delay.
    private static let yearsOfHistory = 15
    /// How many days either side of the target date count as "around" it — wide enough to give a
    /// meaningful sample (single-day weather is too noisy to average meaningfully on its own),
    /// narrow enough to still mean "this time of year" rather than "this season".
    private static let dayWindow = 3
    /// Above this many millimeters in a day, it counts as a "rainy day" for `rainyDayChance`.
    private static let rainyDayThresholdMillimeters = 1.0

    /// A fresh instance per call, not a shared one: `DateFormatter` isn't documented as safe for
    /// concurrent use from multiple threads, and now that this service runs off the main actor,
    /// two hikes' fetches really could overlap on different threads.
    private static func makeDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "UTC")
        return formatter
    }

    static func fetchTypicalConditions(latitude: Double, longitude: Double, date: Date, now: Date = Date()) async -> ClimateNormal? {
        let calendar = Calendar(identifier: .gregorian)
        let endYear = calendar.component(.year, from: now) - 1
        let startYear = endYear - yearsOfHistory + 1
        guard let startDate = calendar.date(from: DateComponents(year: startYear, month: 1, day: 1)),
              let endDate = calendar.date(from: DateComponents(year: endYear, month: 12, day: 31)),
              let url = requestURL(latitude: latitude, longitude: longitude, startDate: startDate, endDate: endDate) else {
            return nil
        }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let response = try JSONDecoder().decode(ArchiveResponse.self, from: data)
            return summarize(response, around: date)
        } catch {
            return nil
        }
    }

    private static func requestURL(latitude: Double, longitude: Double, startDate: Date, endDate: Date) -> URL? {
        let dateFormatter = makeDateFormatter()
        var components = URLComponents(url: archiveEndpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "start_date", value: dateFormatter.string(from: startDate)),
            URLQueryItem(name: "end_date", value: dateFormatter.string(from: endDate)),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_sum,wind_speed_10m_max"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        return components?.url
    }

    /// The pure, testable part: averages whichever of the archive's days fall within `dayWindow`
    /// of `date`'s month and day, regardless of which year they're actually from.
    static func summarize(_ response: ArchiveResponse, around date: Date, calendar: Calendar = Calendar(identifier: .gregorian)) -> ClimateNormal? {
        let dateFormatter = makeDateFormatter()
        let target = calendar.dateComponents([.month, .day], from: date)
        guard let targetMonth = target.month, let targetDay = target.day else { return nil }

        let indices = response.daily.time.indices.filter { index in
            guard let sampleDate = dateFormatter.date(from: response.daily.time[index]) else { return false }
            let sample = calendar.dateComponents([.month, .day], from: sampleDate)
            guard let month = sample.month, let day = sample.day else { return false }
            return isWithinWindow(month: month, day: day, targetMonth: targetMonth, targetDay: targetDay, calendar: calendar)
        }

        let highs = indices.compactMap { response.daily.temperatureMax[safe: $0] ?? nil }
        let lows = indices.compactMap { response.daily.temperatureMin[safe: $0] ?? nil }
        let precipitation = indices.compactMap { response.daily.precipitationSum[safe: $0] ?? nil }
        let wind = indices.compactMap { response.daily.windSpeedMax?[safe: $0] ?? nil }
        guard !highs.isEmpty, !lows.isEmpty else { return nil }

        let rainyDays = precipitation.filter { $0 > rainyDayThresholdMillimeters }.count

        return ClimateNormal(
            averageHighTemperature: Int(average(highs).rounded()),
            averageLowTemperature: Int(average(lows).rounded()),
            rainyDayChance: precipitation.isEmpty ? 0 : Int((Double(rainyDays) / Double(precipitation.count) * 100).rounded()),
            averageWindSpeed: wind.isEmpty ? 0 : Int(average(wind).rounded()),
            yearsOfData: yearsOfHistory
        )
    }

    private static func average(_ values: [Double]) -> Double {
        values.reduce(0, +) / Double(values.count)
    }

    /// Whether `(month, day)` falls within `dayWindow` days of `(targetMonth, targetDay)`, measured
    /// as a day-of-year distance that wraps around the New Year (late December is "close to" early
    /// January) rather than comparing month/day as if they were a straight number line.
    ///
    /// `calendar` is reused from the caller rather than constructed fresh here: `summarize` calls
    /// this once per sampled day — up to several thousand times per fetch — and constructing a new
    /// `Calendar` that many times added up to real, measurable time on top of the date math itself.
    static func isWithinWindow(month: Int, day: Int, targetMonth: Int, targetDay: Int, calendar: Calendar = Calendar(identifier: .gregorian)) -> Bool {
        guard let sample = dayOfYear(month: month, day: day, calendar: calendar),
              let target = dayOfYear(month: targetMonth, day: targetDay, calendar: calendar) else {
            return false
        }
        let diff = abs(sample - target)
        return min(diff, 365 - diff) <= dayWindow
    }

    /// Day-of-year for a month/day pair, using a fixed non-leap reference year so Feb 29 (from a
    /// `date` in a leap year) resolves to a nearby, valid day instead of failing to parse.
    private static func dayOfYear(month: Int, day: Int, calendar: Calendar) -> Int? {
        let resolvedDay = (month == 2 && day == 29) ? 28 : day
        guard let date = calendar.date(from: DateComponents(year: 2001, month: month, day: resolvedDay)) else { return nil }
        return calendar.ordinality(of: .day, in: .year, for: date)
    }

    // MARK: - Open-Meteo archive response shape

    struct ArchiveResponse: Decodable {
        let daily: Daily

        struct Daily: Decodable {
            let time: [String]
            let temperatureMax: [Double?]
            let temperatureMin: [Double?]
            let precipitationSum: [Double?]
            let windSpeedMax: [Double?]?

            enum CodingKeys: String, CodingKey {
                case time
                case temperatureMax = "temperature_2m_max"
                case temperatureMin = "temperature_2m_min"
                case precipitationSum = "precipitation_sum"
                case windSpeedMax = "wind_speed_10m_max"
            }
        }
    }
}

private extension Array {
    /// Bounds-checked subscript: the archive's parallel arrays are trusted to be the same length
    /// as `time`, but never assumed to be — a malformed response degrades to "skip that day" rather
    /// than a crash.
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
