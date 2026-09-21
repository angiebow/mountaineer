import Foundation

/// What has already been tried when filling in a hike's trail length and elevation gain
/// automatically, so the app doesn't hit Overpass or Open-Topo-Data every time a screen is
/// shown. The tabs are rebuilt on every scene activation and plan change, so without this a
/// failing or empty lookup would repeat constantly.
struct TrailFetchRecord: Codable, Equatable {
    /// A lookup completed and no route reaches the summit.
    var routeNotFoundAt: Date?
    /// A lookup couldn't complete (offline, throttled).
    var routeFailedAt: Date?
    var elevationFailedAt: Date?
    var elevationResolved = false
}

/// File-based like `HikePhotoStore` (Application Support, injectable directory for tests).
enum TrailFetchStore {
    private static let directoryName = "TrailFetch"

    private static let routeNotFoundRetry: TimeInterval = 30 * 86_400
    private static let routeFailedRetry: TimeInterval = 10 * 60
    private static let elevationFailedRetry: TimeInterval = 60 * 60

    nonisolated static func defaultDirectory() -> URL? {
        guard let base = try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    nonisolated static func record(for planID: UUID, in directory: URL? = defaultDirectory()) -> TrailFetchRecord? {
        guard let url = file(planID, in: directory), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(TrailFetchRecord.self, from: data)
    }

    nonisolated static func save(_ record: TrailFetchRecord, for planID: UUID, in directory: URL? = defaultDirectory()) {
        guard let url = file(planID, in: directory), let data = try? JSONEncoder().encode(record) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// A completed "no route" answer is trusted for a month; a failure is retried after ten minutes.
    nonisolated static func shouldAttemptRoute(_ record: TrailFetchRecord?, now: Date = Date()) -> Bool {
        guard let record else { return true }
        if let date = record.routeNotFoundAt, now.timeIntervalSince(date) < routeNotFoundRetry { return false }
        if let date = record.routeFailedAt, now.timeIntervalSince(date) < routeFailedRetry { return false }
        return true
    }

    nonisolated static func shouldAttemptElevation(_ record: TrailFetchRecord?, now: Date = Date()) -> Bool {
        guard let record else { return true }
        if record.elevationResolved { return false }
        if let date = record.elevationFailedAt, now.timeIntervalSince(date) < elevationFailedRetry { return false }
        return true
    }

    private nonisolated static func file(_ planID: UUID, in directory: URL?) -> URL? {
        directory?.appendingPathComponent("\(planID.uuidString).json")
    }
}
