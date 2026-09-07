import Foundation
import Combine

@MainActor
final class WeatherService: ObservableObject {
    @Published private(set) var forecast: WeatherForecast? = nil

    func fetchForecast(for hikePlan: HikePlan) async {
        await fetchStubForecast(for: hikePlan)
    }

    private func fetchStubForecast(for hikePlan: HikePlan) async {
        let stubForecast = WeatherForecast(
            temperature: hikePlan.elevationGain >= 1500 ? 8 : 15,
            precipitationChance: hikePlan.weather.lowercased().contains("rain") ? 70 : 30,
            windSpeed: 15,
            conditions: hikePlan.weather
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            self?.forecast = stubForecast
        }
    }
}
