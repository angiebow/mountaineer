import Testing
import Foundation
@testable import mountaineer

/// Plans move into the App Group container so the widget can read them. The one thing
/// that must never happen is a user losing or being unable to read their existing hikes,
/// so these pin down the migration and every fallback.
struct HikeStoreStorageTests {
    private let fileName = "hikePlans.json"

    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func write(_ text: String, to directory: URL) throws {
        try Data(text.utf8).write(to: directory.appendingPathComponent(fileName))
    }

    private func read(from directory: URL) -> String? {
        (try? Data(contentsOf: directory.appendingPathComponent(fileName))).flatMap { String(data: $0, encoding: .utf8) }
    }

    @Test func withoutAGroupContainerItKeepsUsingTheLegacyFile() throws {
        let legacy = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: legacy) }
        try write("legacy", to: legacy)

        let url = HikeStore.resolvedPlansFileURL(groupDirectory: nil, legacyDirectory: legacy)

        #expect(url == legacy.appendingPathComponent(fileName))
        #expect(read(from: legacy) == "legacy")
    }

    @Test func theLegacyFileIsCopiedIntoTheGroupContainerAndLeftInPlace() throws {
        let legacy = try makeDirectory(), group = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: legacy); try? FileManager.default.removeItem(at: group) }
        try write("legacy", to: legacy)

        let url = HikeStore.resolvedPlansFileURL(groupDirectory: group, legacyDirectory: legacy)

        #expect(url == group.appendingPathComponent(fileName))
        #expect(read(from: group) == "legacy")
        #expect(read(from: legacy) == "legacy")
    }

    @Test func anExistingGroupFileIsNeverOverwritten() throws {
        let legacy = try makeDirectory(), group = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: legacy); try? FileManager.default.removeItem(at: group) }
        try write("old legacy", to: legacy)
        try write("newer group", to: group)

        let url = HikeStore.resolvedPlansFileURL(groupDirectory: group, legacyDirectory: legacy)

        #expect(url == group.appendingPathComponent(fileName))
        #expect(read(from: group) == "newer group")
    }

    @Test func aGroupContainerWithNothingToMigrateIsUsedWithoutCreatingAFile() throws {
        let legacy = try makeDirectory(), group = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: legacy); try? FileManager.default.removeItem(at: group) }

        let url = HikeStore.resolvedPlansFileURL(groupDirectory: group, legacyDirectory: legacy)

        #expect(url == group.appendingPathComponent(fileName))
        #expect(read(from: group) == nil)
    }

    @Test func aFailedCopyFallsBackToTheLegacyFileSoNothingIsLost() throws {
        let legacy = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: legacy) }
        try write("legacy", to: legacy)
        let unwritableGroup = legacy.appendingPathComponent("does/not/exist", isDirectory: true)

        let url = HikeStore.resolvedPlansFileURL(groupDirectory: unwritableGroup, legacyDirectory: legacy)

        #expect(url == legacy.appendingPathComponent(fileName))
        #expect(read(from: legacy) == "legacy")
    }
}

struct UpcomingHikeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func plan(_ name: String, on date: Date) -> HikePlan {
        HikePlan(id: UUID(), name: name, location: "", date: date, difficulty: "", elevationGain: 0,
                 durationHours: 0, weather: "", summary: "", checklist: [])
    }

    @Test func pastHikesAreSkipped() {
        let today = date(2026, 9, 20, hour: 15)
        let plans = [plan("past", on: date(2026, 9, 10)), plan("soon", on: date(2026, 9, 25)), plan("later", on: date(2026, 10, 1))]

        #expect(HikeStore.upcomingPlan(in: plans, now: today, calendar: calendar)?.name == "soon")
    }

    @Test func aHikeLaterTodayStillCounts() {
        let lateInTheDay = date(2026, 9, 20, hour: 22)
        let plans = [plan("this morning", on: date(2026, 9, 20, hour: 6)), plan("next week", on: date(2026, 9, 27))]

        #expect(HikeStore.upcomingPlan(in: plans, now: lateInTheDay, calendar: calendar)?.name == "this morning")
    }

    @Test func nothingUpcomingGivesNil() {
        let today = date(2026, 9, 20)
        #expect(HikeStore.upcomingPlan(in: [], now: today, calendar: calendar) == nil)
        #expect(HikeStore.upcomingPlan(in: [plan("past", on: date(2026, 9, 1))], now: today, calendar: calendar) == nil)
    }

    @Test func theOrderPlansAreListedInDoesNotMatter() {
        let today = date(2026, 9, 20)
        let plans = [plan("later", on: date(2026, 10, 1)), plan("soon", on: date(2026, 9, 25))]

        #expect(HikeStore.upcomingPlan(in: plans, now: today, calendar: calendar)?.name == "soon")
    }

    @Test func theScreensShowTheSoonestUpcomingHikeNotTheEarliestPlan() {
        let today = date(2026, 9, 20)
        let plans = [plan("finished", on: date(2026, 9, 1)), plan("soon", on: date(2026, 9, 25)), plan("later", on: date(2026, 10, 1))]

        #expect(HikeStore.primaryPlan(in: plans, now: today, calendar: calendar)?.name == "soon")
    }

    @Test func withEveryHikeInThePastTheScreensShowTheMostRecentOne() {
        let today = date(2026, 9, 20)
        let plans = [plan("oldest", on: date(2026, 8, 1)), plan("latest", on: date(2026, 9, 10)), plan("older", on: date(2026, 8, 20))]

        #expect(HikeStore.primaryPlan(in: plans, now: today, calendar: calendar)?.name == "latest")
        // ...while anything answering "what's my next hike?" gets nothing rather than a finished hike.
        #expect(HikeStore.upcomingPlan(in: plans, now: today, calendar: calendar) == nil)
    }

    @Test func noPlansMeansNoPrimaryPlan() {
        #expect(HikeStore.primaryPlan(in: [], now: date(2026, 9, 20), calendar: calendar) == nil)
    }

    @Test func daysUntilCountsWholeCalendarDays() {
        let evening = date(2026, 9, 20, hour: 23)

        #expect(HikeStore.daysUntil(date(2026, 9, 20, hour: 6), from: evening, calendar: calendar) == 0)
        #expect(HikeStore.daysUntil(date(2026, 9, 21, hour: 6), from: evening, calendar: calendar) == 1)
        #expect(HikeStore.daysUntil(date(2026, 9, 25), from: evening, calendar: calendar) == 5)
        #expect(HikeStore.daysUntil(date(2026, 9, 17), from: evening, calendar: calendar) == -3)
    }
}
