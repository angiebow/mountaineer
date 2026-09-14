import Foundation

/// A hike the assistant has resolved and wants to schedule, awaiting an explicit
/// in-app confirmation before it becomes a real `HikePlan`.
struct PendingHike: Codable, Identifiable {
    let id: UUID
    let mountainName: String
    let region: String
    let elevationMeters: Int?
    let latitude: Double?
    let longitude: Double?
    let date: Date

    init(
        id: UUID = UUID(),
        mountainName: String,
        region: String,
        elevationMeters: Int?,
        latitude: Double?,
        longitude: Double?,
        date: Date
    ) {
        self.id = id
        self.mountainName = mountainName
        self.region = region
        self.elevationMeters = elevationMeters
        self.latitude = latitude
        self.longitude = longitude
        self.date = date
    }

    var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: date)
    }
}

/// The hard confirmation gate for assistant-initiated scheduling.
///
/// `ScheduleHikeTool` (called by the on-device Foundation Model, whether from the
/// in-app chat or the `AskAssistantIntent` Siri path) can only *stage* a hike here —
/// it never touches `HikeStore` directly. The actual save only happens when the user
/// taps Confirm on a native SwiftUI control (see `HikesView.pendingHikeCard`), which
/// the model cannot trigger on its own. This mirrors what `requestConfirmation` gives
/// the declarative `ScheduleHikeIntent` for free: a system/UI-level gate instead of a
/// prompted instruction the model merely tends to follow.
///
/// File-backed (like `HikeStore`) rather than in-memory, so a hike staged via Siri
/// while the app isn't in the foreground still shows up as a confirmation card the
/// next time `HikesView` appears.
enum PendingHikeStore {
    nonisolated static let didChangeNotification = Notification.Name("PendingHikeStore.didChange")
    private static let fileName = "pendingHike.json"

    private static var fileURL: URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(fileName)
    }

    nonisolated static func load() -> PendingHike? {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let hike = try? JSONDecoder().decode(PendingHike.self, from: data) else {
            return nil
        }
        return hike
    }

    nonisolated static func stage(_ hike: PendingHike) {
        guard let url = fileURL, let data = try? JSONEncoder().encode(hike) else { return }
        try? data.write(to: url, options: .atomic)
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }

    nonisolated static func clear() {
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        NotificationCenter.default.post(name: didChangeNotification, object: nil)
    }
}
