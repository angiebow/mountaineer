import Foundation

/// Who to credit for a downloaded photo, and where to read its licence.
struct HikePhotoCredit: Codable, Equatable {
    let text: String
    let url: URL?
}

/// Remembers that a photo was fetched automatically for a hike, and where it came from.
struct AutoPhotoRecord: Codable, Equatable {
    enum Kind: String, Codable {
        case wikipedia
        case satellite
    }

    let kind: Kind
    let credit: HikePhotoCredit?
    let attemptedAt: Date
}

/// What the Hikes header shows for a plan.
struct HikeHeroPhoto: Equatable {
    let imageData: Data
    /// nil for the user's own photo: no credit is owed on it.
    let credit: HikePhotoCredit?
    let isUserPhoto: Bool
}

/// Photos for hikes, kept on disk beside (not inside) `HikePlan`. Photo state deliberately
/// isn't a field on the plan: a background photo fetch and `EditHikePlanView`'s whole-plan Save
/// would overwrite each other (the edit sheet holds an older copy of the plan), and the widget
/// compiles `HikePlan`. Same file-based pattern as `HikeSnapshotStore`, with an injectable
/// directory so it can be tested.
///
/// Per plan id: `{id}-user.jpg` (the user's own photo, wins over everything),
/// `{id}-auto.jpg` (a fetched Wikipedia photo or satellite image) and `{id}-auto.json`.
enum HikePhotoStore {
    private static let directoryName = "HikePhotos"
    /// A satellite image is only a stand-in; try again this often for a real Wikipedia photo.
    private static let satelliteRetryDays = 14

    nonisolated static func defaultDirectory() -> URL? {
        guard let base = try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    // MARK: - The user's own photo

    nonisolated static func userPhotoData(for planID: UUID, in directory: URL? = defaultDirectory()) -> Data? {
        file(planID, "user.jpg", in: directory).flatMap { try? Data(contentsOf: $0) }
    }

    nonisolated static func saveUserPhoto(_ data: Data, for planID: UUID, in directory: URL? = defaultDirectory()) {
        guard let url = file(planID, "user.jpg", in: directory) else { return }
        try? data.write(to: url, options: .atomic)
    }

    nonisolated static func removeUserPhoto(for planID: UUID, in directory: URL? = defaultDirectory()) {
        guard let url = file(planID, "user.jpg", in: directory) else { return }
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Automatically fetched photo

    /// nil when nothing was fetched, or when the record survives but its image file doesn't,
    /// so a lost file heals itself by being fetched again instead of leaving a blank header.
    nonisolated static func autoRecord(for planID: UUID, in directory: URL? = defaultDirectory()) -> AutoPhotoRecord? {
        guard let recordURL = file(planID, "auto.json", in: directory),
              let data = try? Data(contentsOf: recordURL),
              let record = try? JSONDecoder().decode(AutoPhotoRecord.self, from: data),
              let imageURL = file(planID, "auto.jpg", in: directory),
              FileManager.default.fileExists(atPath: imageURL.path) else {
            return nil
        }
        return record
    }

    nonisolated static func autoPhotoData(for planID: UUID, in directory: URL? = defaultDirectory()) -> Data? {
        file(planID, "auto.jpg", in: directory).flatMap { try? Data(contentsOf: $0) }
    }

    nonisolated static func saveAutoPhoto(_ data: Data, record: AutoPhotoRecord, for planID: UUID, in directory: URL? = defaultDirectory()) {
        guard let imageURL = file(planID, "auto.jpg", in: directory),
              let recordURL = file(planID, "auto.json", in: directory),
              let recordData = try? JSONEncoder().encode(record) else {
            return
        }
        // Image first: a record without its image is treated as missing.
        try? data.write(to: imageURL, options: .atomic)
        try? recordData.write(to: recordURL, options: .atomic)
    }

    /// Whether to look for an automatic photo now. A Wikipedia photo is final; a satellite
    /// stand-in is retried after `satelliteRetryDays`, since a Wikipedia photo may appear.
    nonisolated static func shouldAttemptAutoPhoto(record: AutoPhotoRecord?, now: Date = Date()) -> Bool {
        guard let record else { return true }
        switch record.kind {
        case .wikipedia:
            return false
        case .satellite:
            return now.timeIntervalSince(record.attemptedAt) >= Double(satelliteRetryDays) * 86_400
        }
    }

    // MARK: - What to show

    /// The user's own photo if there is one, otherwise the fetched one.
    nonisolated static func heroPhoto(for planID: UUID, in directory: URL? = defaultDirectory()) -> HikeHeroPhoto? {
        if let data = userPhotoData(for: planID, in: directory) {
            return HikeHeroPhoto(imageData: data, credit: nil, isUserPhoto: true)
        }
        if let record = autoRecord(for: planID, in: directory), let data = autoPhotoData(for: planID, in: directory) {
            return HikeHeroPhoto(imageData: data, credit: record.credit, isUserPhoto: false)
        }
        return nil
    }

    private nonisolated static func file(_ planID: UUID, _ suffix: String, in directory: URL?) -> URL? {
        directory?.appendingPathComponent("\(planID.uuidString)-\(suffix)")
    }
}
