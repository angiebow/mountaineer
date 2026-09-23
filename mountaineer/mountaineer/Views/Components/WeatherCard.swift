import SwiftUI

/// A real forecast, a "typical for this time of year" climate average, or a plain-language reason
/// there's neither yet. `HikesView` fetches the forecast with `WeatherService` (nil for anything
/// untrustworthy: no summit coordinates, a date outside WeatherKit's ~10-day window, or a failed
/// request) and, only once that's ruled out for being too far out, a `ClimateNormal` with
/// `ClimateNormalsService` — so this never shows an invented number, and never lets a historical
/// average pass for a forecast.
struct WeatherCard: View {
    let forecast: WeatherForecast?
    let isLoadingForecast: Bool
    let climateNormal: ClimateNormal?
    let isLoadingClimateNormal: Bool
    /// Shown only once nothing above applies — neither a forecast nor a climate average, and
    /// neither is still loading.
    let unavailableReason: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Weather")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "cloud.sun.fill")
                    .foregroundStyle(Theme.textSecondary)
            }

            if isLoadingForecast {
                loadingRow("Loading forecast…")
            } else if let forecast {
                forecastRow(
                    high: forecast.temperature,
                    low: nil,
                    caption: forecast.conditions,
                    rainChance: forecast.precipitationChance,
                    windSpeed: forecast.windSpeed
                )
            } else if isLoadingClimateNormal {
                loadingRow("Loading typical conditions…")
            } else if let climateNormal {
                VStack(alignment: .leading, spacing: 6) {
                    forecastRow(
                        high: climateNormal.averageHighTemperature,
                        low: climateNormal.averageLowTemperature,
                        caption: "Typical for this time of year",
                        rainChance: climateNormal.rainyDayChance,
                        windSpeed: climateNormal.averageWindSpeed
                    )
                    // Never lets the number above be mistaken for a forecast: says plainly it's an
                    // average, and how much history backs it.
                    Text("Average of the last \(climateNormal.yearsOfData) years on this date — not a forecast.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                Text(unavailableReason)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .darkCardStyle()
    }

    private func loadingRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView()
            Text(text)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func forecastRow(high: Int, low: Int?, caption: String, rainChance: Int, windSpeed: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(low.map { "\(high)°/\($0)°" } ?? "\(high)°")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                detail(icon: "umbrella.fill", text: "\(rainChance)% rain")
                detail(icon: "wind", text: "\(windSpeed) km/h")
            }
        }
    }

    private func detail(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(Theme.textSecondary)
    }
}

#Preview {
    VStack(spacing: 16) {
        WeatherCard(
            forecast: WeatherForecast(temperature: 8, precipitationChance: 40, windSpeed: 22, conditions: "Partly Cloudy"),
            isLoadingForecast: false,
            climateNormal: nil,
            isLoadingClimateNormal: false,
            unavailableReason: ""
        )
        WeatherCard(
            forecast: nil,
            isLoadingForecast: false,
            climateNormal: ClimateNormal(averageHighTemperature: 22, averageLowTemperature: 11, rainyDayChance: 35, averageWindSpeed: 14, yearsOfData: 15),
            isLoadingClimateNormal: false,
            unavailableReason: ""
        )
        WeatherCard(forecast: nil, isLoadingForecast: true, climateNormal: nil, isLoadingClimateNormal: false, unavailableReason: "")
        WeatherCard(
            forecast: nil,
            isLoadingForecast: false,
            climateNormal: nil,
            isLoadingClimateNormal: false,
            unavailableReason: "Add summit coordinates in Edit Hike to see a forecast."
        )
    }
    .padding()
    .background(Theme.background)
    .preferredColorScheme(.dark)
}
