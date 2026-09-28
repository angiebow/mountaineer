import Foundation

/// One row of what actually happened when a reviewed tool call went through
/// `ToolCallReviewer`: which tool, what arguments, which arm was active, and the verdict
/// and explanation the gate produced. Every `Reviewed*Tool` in `ReviewedTools.swift`
/// appends one of these each time it runs, so a gate's verdict is something an eval
/// harness (or a person) can review and export afterward, rather than only being visible
/// transiently inside the string the tool hands back to the model.
struct EvalResultRecord: Codable, Identifiable {
    let id: UUID
    let timestamp: Date
    let arm: EvalArm
    let toolName: String
    let argumentsJSON: [String: String]
    let verdict: ReviewVerdict
    let explanation: String

    init(arm: EvalArm, toolName: String, argumentsJSON: [String: String], verdict: ReviewVerdict, explanation: String) {
        self.id = UUID()
        self.timestamp = Date()
        self.arm = arm
        self.toolName = toolName
        self.argumentsJSON = argumentsJSON
        self.verdict = verdict
        self.explanation = explanation
    }
}

/// In-memory (plus on-disk export) log of every `EvalResultRecord` produced this run.
/// Deliberately just an array rather than a database — the evaluation's scale (a few
/// dozen scenarios, or one person's chat session) never approaches a volume where that
/// would matter, and a database would need its own justification piece 1 and 2 didn't
/// need to invent.
///
/// Not itself actor-isolated: every caller today (`ReviewedTools.swift`) already runs on
/// the main actor under this project's `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` build
/// setting, the same reason `GetHealthSummaryTool`/`GetRouteTool` don't need explicit
/// synchronization either.
enum EvalResultLog {
    private static var records: [EvalResultRecord] = []

    static func record(_ record: EvalResultRecord) {
        records.append(record)
    }

    static func allRecords() -> [EvalResultRecord] {
        records
    }

    static func clear() {
        records.removeAll()
    }

    /// JSON array of every record logged so far — what an eval harness run, or a manual
    /// review session, hands off for comparison against `ReviewEvalCorpus`'s ground truth,
    /// or against a separately exported baseline run.
    static func exportJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(records)
    }

    /// Writes `exportJSON()`'s output to disk and returns the file's URL — for pulling a
    /// run's results off the simulator/device (AirDrop, the Files app, Xcode's device
    /// container browser) to attach to the CFP writeup. Mirrors the on-disk export
    /// approach `HikeSnapshotStore`/`HikePhotoStore` already use elsewhere in the app.
    /// `directory` is injectable so tests never touch the real Application Support folder.
    static func exportToDisk(directory: URL? = nil) throws -> URL {
        let base = try directory ?? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("EvalResults", isDirectory: true)

        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withDashSeparatorInDate, .withColonSeparatorInTime]
        let filename = "results-\(formatter.string(from: Date()).replacingOccurrences(of: ":", with: "-")).json"
        let url = base.appendingPathComponent(filename)

        try exportJSON().write(to: url, options: .atomic)
        return url
    }
}
