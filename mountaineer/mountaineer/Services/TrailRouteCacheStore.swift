import Foundation

/// The routes found for a hike, kept on disk so the route chooser doesn't wait on Overpass
/// (which can take 30 s, or time out and need a retry) every time the app is relaunched.
///
/// Keyed to the summit coordinates the search used: if the hike's coordinates are edited the
/// stored routes belong to somewhere else and are ignored. File-based like `HikePhotoStore`
/// and `TrailFetchStore`, with an injectable directory for tests.
enum TrailRouteCacheStore {
    private struct Stored: Codable {
        let latitude: Double
        let longitude: Double
        let fetchedAt: Date
        let routes: [TrailRoute]
    }

    private static let directoryName = "TrailRoutes"
    /// OpenStreetMap routes change slowly; a month-old list is still right almost always.
    static let lifetime: TimeInterval = 30 * 86_400
    /// About 50 m: the same summit, allowing for a coordinate re-typed with fewer digits.
    private static let coordinateTolerance = 0.0005

    nonisolated static func defaultDirectory() -> URL? {
        guard let base = try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    nonisolated static func routes(
        for planID: UUID, nearLatitude latitude: Double, longitude: Double,
        now: Date = Date(), in directory: URL? = defaultDirectory()
    ) -> [TrailRoute]? {
        guard let url = file(planID, in: directory),
              let data = try? Data(contentsOf: url),
              let stored = try? JSONDecoder().decode(Stored.self, from: data),
              abs(stored.latitude - latitude) <= coordinateTolerance,
              abs(stored.longitude - longitude) <= coordinateTolerance,
              now.timeIntervalSince(stored.fetchedAt) < lifetime,
              !stored.routes.isEmpty else {
            return nil
        }
        return stored.routes
    }

    nonisolated static func save(
        _ routes: [TrailRoute], for planID: UUID, latitude: Double, longitude: Double,
        now: Date = Date(), in directory: URL? = defaultDirectory()
    ) {
        guard let url = file(planID, in: directory),
              let data = try? JSONEncoder().encode(Stored(latitude: latitude, longitude: longitude, fetchedAt: now, routes: routes)) else {
            return
        }
        try? data.write(to: url, options: .atomic)
    }

    private nonisolated static func file(_ planID: UUID, in directory: URL?) -> URL? {
        directory?.appendingPathComponent("\(planID.uuidString).json")
    }
}
