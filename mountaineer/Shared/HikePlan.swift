import Foundation

struct HikePlan: Identifiable, Codable {
    let id: UUID
    var name: String
    var location: String
    var date: Date
    var difficulty: String
    var elevationGain: Int
    var durationHours: Int
    var weather: String
    var summary: String
    var checklist: [ChecklistItem]
    /// The mountain's summit elevation above sea level, in meters. 0 means unknown.
    var heightMeters: Int
    /// The trail distance for this specific hike, in kilometers. 0 means not yet determined —
    /// a mountain database can tell us the summit's height, but not which route someone is
    /// taking up it, so this is left for the user to fill in and always stays editable.
    var lengthKilometers: Double
    /// The summit's coordinates, used for offline navigation instead of geocoding `location`
    /// at every launch. Nil for plans created before this existed, or when unknown.
    var latitude: Double?
    var longitude: Double?
    /// Real trail geometry fetched from OpenStreetMap via `TrailRouteService`, used to draw
    /// an actual path in `HikeNavigationView` instead of just start/end markers. Empty when
    /// no route has been fetched yet (the default for plans before this existed).
    var routeCoordinates: [RouteCoordinate]
    /// The name of the OpenStreetMap route `lengthKilometers` and `routeCoordinates` came from, so
    /// the Hikes tab can say which route the number describes. Nil when the length was typed in.
    var routeName: String?
    /// The raw text Siri resolved the mountain name from, when this plan was created by voice
    /// (`ScheduleHikeIntent`) — shown on the Hikes tab so the user can tell what was actually heard
    /// from what it got matched to. Nil for plans created any other way.
    var siriHeardText: String?

    init(
        id: UUID,
        name: String,
        location: String,
        date: Date,
        difficulty: String,
        elevationGain: Int,
        durationHours: Int,
        weather: String,
        summary: String,
        checklist: [ChecklistItem],
        heightMeters: Int = 0,
        lengthKilometers: Double = 0,
        latitude: Double? = nil,
        longitude: Double? = nil,
        routeCoordinates: [RouteCoordinate] = [],
        routeName: String? = nil,
        siriHeardText: String? = nil
    ) {
        self.id = id
        self.name = name
        self.location = location
        self.date = date
        self.difficulty = difficulty
        self.elevationGain = elevationGain
        self.durationHours = durationHours
        self.weather = weather
        self.summary = summary
        self.checklist = checklist
        self.heightMeters = heightMeters
        self.lengthKilometers = lengthKilometers
        self.latitude = latitude
        self.longitude = longitude
        self.routeCoordinates = routeCoordinates
        self.routeName = routeName
        self.siriHeardText = siriHeardText
    }

    // Custom decoding so hikes saved before heightMeters/lengthKilometers/latitude/longitude/
    // routeCoordinates existed still load instead of silently vanishing (HikeStore.loadPlans
    // treats any decode failure as "no plans").
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        location = try container.decode(String.self, forKey: .location)
        date = try container.decode(Date.self, forKey: .date)
        difficulty = try container.decode(String.self, forKey: .difficulty)
        elevationGain = try container.decode(Int.self, forKey: .elevationGain)
        durationHours = try container.decode(Int.self, forKey: .durationHours)
        weather = try container.decode(String.self, forKey: .weather)
        summary = try container.decode(String.self, forKey: .summary)
        checklist = try container.decode([ChecklistItem].self, forKey: .checklist)
        heightMeters = try container.decodeIfPresent(Int.self, forKey: .heightMeters) ?? 0
        lengthKilometers = try container.decodeIfPresent(Double.self, forKey: .lengthKilometers) ?? 0
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        routeCoordinates = try container.decodeIfPresent([RouteCoordinate].self, forKey: .routeCoordinates) ?? []
        routeName = try container.decodeIfPresent(String.self, forKey: .routeName)
        siriHeardText = try container.decodeIfPresent(String.self, forKey: .siriHeardText)
    }

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }

    var formattedHeight: String {
        heightMeters > 0 ? "\(heightMeters) m" : "Unknown"
    }

    var formattedLength: String {
        lengthKilometers > 0 ? String(format: "%.1f km", lengthKilometers) : "To be determined"
    }

    static let sample = HikePlan(
        id: UUID(),
        name: "Mount Rinjani Summit",
        location: "Lombok, Indonesia",
        date: Date(timeIntervalSinceNow: 12 * 24 * 60 * 60),
        difficulty: "Challenging",
        elevationGain: 1760,
        durationHours: 8,
        weather: "Cool mornings, light wind, possible rain on the ridgeline",
        summary: "A steep alpine hike with ridge exposure and a summit push above the tree line.",
        checklist: [
            ChecklistItem(title: "Hiking poles", isPacked: true),
            ChecklistItem(title: "Trail map download", isPacked: true),
            ChecklistItem(title: "Water bottles", isPacked: true),
            ChecklistItem(title: "Warm layers", isPacked: false),
            ChecklistItem(title: "First aid kit", isPacked: false),
            ChecklistItem(title: "Headlamp", isPacked: false)
        ],
        heightMeters: 3726,
        lengthKilometers: 11.5,
        latitude: -8.4114,
        longitude: 116.4573
    )

    static let samples: [HikePlan] = [sample]
}

/// `CLLocationCoordinate2D` isn't `Codable` — this is the storable form kept on `HikePlan`
/// so a fetched route survives app relaunches without re-querying Overpass. The
/// CoreLocation accessor lives in the app target (`TrailRouteService.swift`) so this file,
/// which the widget also compiles, doesn't need CoreLocation.
struct RouteCoordinate: Codable, Hashable {
    let latitude: Double
    let longitude: Double
}

struct ChecklistItem: Identifiable, Codable {
    let id: UUID
    var title: String
    var isPacked: Bool

    init(title: String, isPacked: Bool) {
        self.id = UUID()
        self.title = title
        self.isPacked = isPacked
    }
}
