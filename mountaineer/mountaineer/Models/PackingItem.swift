import Foundation

struct PackingItem: Identifiable, Codable {
    let id: UUID
    var title: String
    var category: String
    var isPacked: Bool = false
    var isWeatherDependent: Bool = false
    var weatherCondition: String? = nil
    var suggestedSources: [ShoppingSource]

    init(title: String, category: String, isPacked: Bool = false, isWeatherDependent: Bool = false, weatherCondition: String? = nil, suggestedSources: [ShoppingSource] = []) {
        self.id = UUID()
        self.title = title
        self.category = category
        self.isPacked = isPacked
        self.isWeatherDependent = isWeatherDependent
        self.weatherCondition = weatherCondition
        self.suggestedSources = suggestedSources
    }
}

struct ShoppingSource: Codable {
    let name: String
    let urlPath: String
    let category: String
    /// An extra query parameter beyond the search text — currently only used to move Tokopedia
    /// off its default sort (see below). `nil` for every other source. Optional `String`s rather
    /// than a tuple so this stays `Codable` (`PackingItem` gets persisted to disk).
    var extraQueryItemName: String? = nil
    var extraQueryItemValue: String? = nil

    func buildURL(forItem item: String) -> URL? {
        var components = URLComponents(string: urlPath)
        var items = [URLQueryItem(name: "q", value: item)]
        if let extraQueryItemName, let extraQueryItemValue {
            items.append(URLQueryItem(name: extraQueryItemName, value: extraQueryItemValue))
        }
        components?.queryItems = items
        return components?.url
    }

    /// The general-purpose retailers every packing item falls back to when nothing more
    /// specific applies. Shared so `HikePlan.generatePackingList` and `FindProductTool`
    /// (which builds the same kind of search links for an arbitrary spoken/typed item
    /// name, not just ones already in a generated packing list) stay in sync.
    ///
    /// Tokopedia first: the app's hikes are all in Indonesia, so it's the most likely place a user
    /// actually buys gear from; the others are kept for items better sourced internationally.
    ///
    /// Tokopedia's link sorts by `ob=5` ("Ulasan" — most-reviewed) rather than leaving it on the
    /// default "Paling Sesuai". Confirmed live on tokopedia.com: the sort dropdown only offers
    /// Paling Sesuai (default), Ulasan, Terbaru, Harga Tertinggi and Harga Terendah — there's no
    /// "Terlaris" (best-selling) option to pick instead. "Teratas" (appearing at the top) isn't a
    /// filter either; it's what Tokopedia's own sellers call the effect of paid "TopAds" placement
    /// within the default sort, and there's no query parameter that turns that off — only sorting
    /// by something else instead, which Ulasan is the closest available proxy for.
    static let general: [ShoppingSource] = [
        ShoppingSource(name: "Tokopedia", urlPath: "https://www.tokopedia.com/search", category: "Indonesia", extraQueryItemName: "ob", extraQueryItemValue: "5"),
        ShoppingSource(name: "Amazon", urlPath: "https://www.amazon.com/s", category: "General"),
        ShoppingSource(name: "REI", urlPath: "https://www.rei.com/s", category: "Outdoor"),
        ShoppingSource(name: "Backcountry", urlPath: "https://www.backcountry.com/s", category: "Outdoor")
    ]
}

extension HikePlan {
    func generatePackingList(weather: WeatherForecast? = nil) -> [PackingItem] {
        var items: [PackingItem] = []

        items.append(contentsOf: navigationGear())
        items.append(contentsOf: safetyGear())
        items.append(contentsOf: clothing())
        items.append(contentsOf: foodAndWater())
        items.append(contentsOf: personalEssentials())
        items.append(contentsOf: emergencyItems())

        if let weather = weather, weather.precipitationChance > 60 {
            items.append(contentsOf: weatherSpecificItems(weather: weather))
        }

        return items.sorted { $0.category < $1.category }
    }

    private func navigationGear() -> [PackingItem] {
        [
            PackingItem(title: "Trail map", category: "Navigation", suggestedSources: defaultSources),
            PackingItem(title: "Compass", category: "Navigation", suggestedSources: defaultSources),
            PackingItem(title: "GPS device or phone", category: "Navigation", suggestedSources: defaultSources)
        ]
    }

    private func safetyGear() -> [PackingItem] {
        [
            PackingItem(title: "First aid kit", category: "Safety", suggestedSources: defaultSources),
            PackingItem(title: "Whistle", category: "Safety", suggestedSources: defaultSources),
            PackingItem(title: "Sunscreen", category: "Safety", suggestedSources: defaultSources),
            PackingItem(title: "Insect repellent", category: "Safety", suggestedSources: defaultSources)
        ]
    }

    private func clothing() -> [PackingItem] {
        var baseClothing: [PackingItem] = [
            PackingItem(title: "Hiking boots", category: "Clothing", suggestedSources: defaultSources),
            PackingItem(title: "Moisture-wicking shirt", category: "Clothing", suggestedSources: defaultSources),
            PackingItem(title: "Hiking pants or shorts", category: "Clothing", suggestedSources: defaultSources),
            PackingItem(title: "Socks (multiple pairs)", category: "Clothing", suggestedSources: defaultSources)
        ]

        if elevationGain >= 1500 || durationHours > 6 {
            baseClothing.append(PackingItem(title: "Warm layers (fleece/wool)", category: "Clothing", suggestedSources: defaultSources))
            baseClothing.append(PackingItem(title: "Hat and gloves", category: "Clothing", suggestedSources: defaultSources))
        }

        return baseClothing
    }

    private func foodAndWater() -> [PackingItem] {
        [
            PackingItem(title: "Water bottles or hydration pack", category: "Food & Water", suggestedSources: defaultSources),
            PackingItem(title: "Energy bars or snacks", category: "Food & Water", suggestedSources: defaultSources),
            PackingItem(title: "Lunch or trail mix", category: "Food & Water", suggestedSources: defaultSources),
            PackingItem(title: "Electrolyte replacement", category: "Food & Water", suggestedSources: defaultSources)
        ]
    }

    private func personalEssentials() -> [PackingItem] {
        [
            PackingItem(title: "Backpack (30L+)", category: "Personal", suggestedSources: defaultSources),
            PackingItem(title: "Headlamp or flashlight", category: "Personal", suggestedSources: defaultSources),
            PackingItem(title: "Toilet paper and trowel", category: "Personal", suggestedSources: defaultSources),
            PackingItem(title: "Medications and allergies", category: "Personal", suggestedSources: defaultSources),
            PackingItem(title: "ID and emergency contact", category: "Personal", suggestedSources: defaultSources)
        ]
    }

    private func emergencyItems() -> [PackingItem] {
        [
            PackingItem(title: "Emergency shelter or bivy", category: "Emergency", suggestedSources: defaultSources),
            PackingItem(title: "Fire starter or lighter", category: "Emergency", suggestedSources: defaultSources),
            PackingItem(title: "Emergency communication device", category: "Emergency", suggestedSources: defaultSources)
        ]
    }

    private func weatherSpecificItems(weather: WeatherForecast) -> [PackingItem] {
        var items: [PackingItem] = []

        if weather.precipitationChance > 60 {
            items.append(PackingItem(title: "Rain jacket", category: "Weather", isWeatherDependent: true, weatherCondition: "rain", suggestedSources: defaultSources))
            items.append(PackingItem(title: "Rain pants or cover", category: "Weather", isWeatherDependent: true, weatherCondition: "rain", suggestedSources: defaultSources))
        }

        if weather.temperature < 10 {
            items.append(PackingItem(title: "Insulated jacket", category: "Weather", isWeatherDependent: true, weatherCondition: "cold", suggestedSources: defaultSources))
        }

        return items
    }

    private var defaultSources: [ShoppingSource] {
        ShoppingSource.general
    }
}

struct WeatherForecast: Codable {
    let temperature: Int
    let precipitationChance: Int
    let windSpeed: Int
    let conditions: String
}
