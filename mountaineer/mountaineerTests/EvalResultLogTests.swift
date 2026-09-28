import Testing
import Foundation
@testable import mountaineer

struct EvalResultLogTests {
    @Test func recordingAppendsAndClearRemovesEverything() {
        EvalResultLog.clear()
        #expect(EvalResultLog.allRecords().isEmpty)

        EvalResultLog.record(EvalResultRecord(arm: .treatment, toolName: "findMountain", argumentsJSON: ["query": "Rinjani"], verdict: .proceed, explanation: "test"))
        #expect(EvalResultLog.allRecords().count == 1)

        EvalResultLog.clear()
        #expect(EvalResultLog.allRecords().isEmpty)
    }

    @Test func exportedJSONRoundTripsEveryField() throws {
        EvalResultLog.clear()
        let original = EvalResultRecord(arm: .treatment, toolName: "checkReadiness", argumentsJSON: ["activeHeartRate": "60", "oneMinuteRestHeartRate": "150"], verdict: .hedge, explanation: "swapped readings")
        EvalResultLog.record(original)

        let data = try EvalResultLog.exportJSON()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([EvalResultRecord].self, from: data)

        #expect(decoded.count == 1)
        #expect(decoded[0].toolName == original.toolName)
        #expect(decoded[0].argumentsJSON == original.argumentsJSON)
        #expect(decoded[0].verdict == original.verdict)
        #expect(decoded[0].explanation == original.explanation)
        #expect(decoded[0].arm == .treatment)

        EvalResultLog.clear()
    }

    @Test func exportToDiskWritesAReadableFileInAnInjectedDirectory() throws {
        EvalResultLog.clear()
        EvalResultLog.record(EvalResultRecord(arm: .baseline, toolName: "findProduct", argumentsJSON: ["query": "hiking boots"], verdict: .proceed, explanation: "test"))

        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDirectory) }

        let fileURL = try EvalResultLog.exportToDisk(directory: tempDirectory)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([EvalResultRecord].self, from: data)
        #expect(decoded.count == 1)

        EvalResultLog.clear()
    }

    @Test func reviewedToolsAppendARecordEachTimeTheyRun() async throws {
        EvalResultLog.clear()

        _ = try await ReviewedFindMountainTool(arm: .treatment).call(arguments: FindMountainTool.Arguments(query: "Kerinci"))
        _ = try await ReviewedFindProductTool(arm: .treatment).call(arguments: FindProductTool.Arguments(query: "a used car"))

        let records = EvalResultLog.allRecords()
        #expect(records.count == 2)
        #expect(records.contains { $0.toolName == "findMountain" && $0.verdict == .proceed })
        #expect(records.contains { $0.toolName == "findProduct" && $0.verdict == .reject })

        EvalResultLog.clear()
    }
}
