import Foundation
import UIKit

/// A photo the user took on the trail for a hike, saved locally so it's viewable with no signal
/// at all.
struct HikeSnapshot: Identifiable {
    let id: UUID
    let planID: UUID
    let capturedDate: Date
    let fileURL: URL
}

/// File-based, mirroring `HikeStore`/`PendingHikeStore`'s pattern — Application Support
/// storage rather than the App Group container, for the same reason `HikeStore`
/// documents: no separate extension process needs this data. No JSON index file here;
/// the directory listing itself (filtered by the `{planID}_` filename prefix) is the
/// index, since the payload is already a file, not `Codable` data.
enum HikeSnapshotStore {
    private static let directoryName = "HikeSnapshots"

    private static var directoryURL: URL? {
        guard let base = try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else {
            return nil
        }

        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    nonisolated static func snapshots(for planID: UUID) -> [HikeSnapshot] {
        guard let directoryURL,
              let fileURLs = try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: [.creationDateKey]) else {
            return []
        }

        let prefix = "\(planID.uuidString)_"

        return fileURLs
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
            .compactMap { url -> HikeSnapshot? in
                let idString = url.deletingPathExtension().lastPathComponent.dropFirst(prefix.count)
                guard let snapshotID = UUID(uuidString: String(idString)) else { return nil }

                let creationDate = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
                return HikeSnapshot(id: snapshotID, planID: planID, capturedDate: creationDate, fileURL: url)
            }
            .sorted { $0.capturedDate > $1.capturedDate }
    }

    /// Downscales and re-encodes as JPEG via `HikePhotoService.normalizedJPEG` — a full-resolution
    /// camera photo is unnecessarily large for a 90-point thumbnail and a full-screen viewer.
    @discardableResult
    nonisolated static func save(_ image: UIImage, for planID: UUID) -> HikeSnapshot? {
        guard let directoryURL, let data = HikePhotoService.normalizedJPEG(from: image) else { return nil }

        let snapshotID = UUID()
        let fileURL = directoryURL.appendingPathComponent("\(planID.uuidString)_\(snapshotID.uuidString).jpg")

        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            return nil
        }

        return HikeSnapshot(id: snapshotID, planID: planID, capturedDate: Date(), fileURL: fileURL)
    }

    nonisolated static func delete(_ snapshot: HikeSnapshot) {
        try? FileManager.default.removeItem(at: snapshot.fileURL)
    }
}
