import Testing
import Foundation
@testable import mountaineer

/// Verifies the "treatment" arm's actual mechanism: that each `Reviewed*` wrapper reaches
/// the same verdict `ToolCallReviewer` reaches directly, that a `.reject` genuinely skips
/// the wrapped tool's side effect (no pending hike staged), and that `EvalConfiguration`
/// defaults to `.baseline` and round-trips through `.treatment`.
extension EvalLogSharedState {
struct ReviewedToolsTests {
    @Test func defaultArmIsBaseline() {
        UserDefaults.standard.removeObject(forKey: "eval.arm")
        #expect(EvalConfiguration.currentArm == .baseline)
    }

    @Test func settingTheArmPersistsAndRoundTrips() {
        EvalConfiguration.currentArm = .treatment
        #expect(EvalConfiguration.currentArm == .treatment)
        EvalConfiguration.currentArm = .baseline
        #expect(EvalConfiguration.currentArm == .baseline)
    }

    @Test func reviewedFindMountainRejectsGarbageInputWithoutCallingTheRealTool() async throws {
        let result = try await ReviewedFindMountainTool(arm: .treatment).call(
            arguments: FindMountainTool.Arguments(query: "asdkjfh mountain")
        )
        #expect(result.contains("Couldn't confidently resolve"))
        // The real tool's own "No known mountain matches" phrasing must NOT appear —
        // confirms the reject path short-circuits before FindMountainTool.call runs.
        #expect(!result.contains("Best match"))
    }

    @Test func reviewedFindMountainProceedsNormallyForAClearQuery() async throws {
        let result = try await ReviewedFindMountainTool(arm: .treatment).call(
            arguments: FindMountainTool.Arguments(query: "Kerinci")
        )
        #expect(result.contains("Best match: Mount Kerinci"))
        #expect(!result.contains("Caution:"))
    }

    @Test func reviewedFindMountainHedgesATieWithACautionAppended() async throws {
        let result = try await ReviewedFindMountainTool(arm: .treatment).call(
            arguments: FindMountainTool.Arguments(query: "Semeru")
        )
        #expect(result.contains("Best match"))
        #expect(result.contains("Caution:"))
    }

    @Test func reviewedScheduleHikeNeverStagesAPendingHikeWhenRejected() async throws {
        PendingHikeStore.clear()
        let result = try await ReviewedScheduleHikeTool(arm: .treatment).call(
            arguments: ScheduleHikeTool.Arguments(mountainName: "Rinjani", date: "not a date")
        )
        #expect(result.contains("Didn't stage this hike"))
        #expect(PendingHikeStore.load() == nil)
    }

    @Test func reviewedScheduleHikeStagesNormallyWhenClear() async throws {
        PendingHikeStore.clear()
        let result = try await ReviewedScheduleHikeTool(arm: .treatment).call(
            arguments: ScheduleHikeTool.Arguments(mountainName: "Rinjani", date: "2026-11-15")
        )
        #expect(result.contains("Staged"))
        #expect(PendingHikeStore.load() != nil)
        PendingHikeStore.clear()
    }

    @Test func reviewedCheckReadinessHedgesASwappedReading() async throws {
        let result = try await ReviewedCheckReadinessTool(arm: .treatment).call(
            arguments: CheckReadinessTool.Arguments(activeHeartRate: 60, oneMinuteRestHeartRate: 150)
        )
        #expect(result.contains("Caution:"))
    }

    @Test func reviewedFindProductRejectsOffTopicQueries() async throws {
        let result = try await ReviewedFindProductTool(arm: .treatment).call(
            arguments: FindProductTool.Arguments(query: "a used car")
        )
        #expect(result.contains("Didn't search for that"))
    }

    // MARK: - Baseline: observe-only (logs the verdict, never enforces it)

    @Test func baselineArmNeverBlocksExecutionEvenOnReject() async throws {
        // "asdkjfh mountain" is a reject-worthy query (piece 1's false-positive case), but
        // in .baseline the real FindMountainTool must still run and return its actual
        // (weak, but real) match — matching what a user of the shipped app with no gate
        // would actually see.
        let result = try await ReviewedFindMountainTool(arm: .baseline).call(
            arguments: FindMountainTool.Arguments(query: "asdkjfh mountain")
        )
        #expect(result.contains("Best match"))
        #expect(!result.contains("Couldn't confidently resolve"))
    }

    @Test func baselineArmStillLogsWhatTheGateWouldHaveSaid() async throws {
        EvalResultLog.clear()
        _ = try await ReviewedFindMountainTool(arm: .baseline).call(
            arguments: FindMountainTool.Arguments(query: "asdkjfh mountain")
        )
        let records = EvalResultLog.allRecords()
        #expect(records.count == 1)
        #expect(records[0].arm == .baseline)
        #expect(records[0].verdict == .reject)
        EvalResultLog.clear()
    }

    @Test func baselineArmScheduleHikeStillStagesEvenOnAMountainTie() async throws {
        // "Merapi" hedges (a real tie, per piece 1) rather than rejects, so this also
        // exercises that a .baseline hedge doesn't get a "Caution:" appended either —
        // .baseline never modifies the wrapped tool's real output at all.
        PendingHikeStore.clear()
        let result = try await ReviewedScheduleHikeTool(arm: .baseline).call(
            arguments: ScheduleHikeTool.Arguments(mountainName: "Merapi", date: "2026-12-01")
        )
        #expect(result.contains("Staged"))
        #expect(!result.contains("Caution:"))
        #expect(PendingHikeStore.load() != nil)
        PendingHikeStore.clear()
    }

    @Test func toolsFactoryUsesReviewedToolsOnlyInTreatment() {
        EvalConfiguration.currentArm = .baseline
        let baselineNames = HikeAssistantService.tools(
            healthService: HealthService(),
            locationService: LocationService()
        ).map(\.name)

        EvalConfiguration.currentArm = .treatment
        let treatmentNames = HikeAssistantService.tools(
            healthService: HealthService(),
            locationService: LocationService()
        ).map(\.name)

        EvalConfiguration.currentArm = .baseline

        // Same 9 tool names either way (8 agent tools + rememberFact) — only which
        // concrete type implements the 4 argument-taking ones changes, not the exposed
        // tool surface.
        #expect(Set(baselineNames) == Set(treatmentNames))
        #expect(baselineNames.count == 9)
    }
}
}
