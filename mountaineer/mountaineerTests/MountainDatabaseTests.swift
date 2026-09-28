import Testing
@testable import mountaineer

struct MountainDatabaseTests {
    // MARK: - Connector words Siri's phrase slots can hand back attached to the name

    @Test func aLeadingToConnectorStillResolvesAsAnExactMatch() throws {
        // "...to \(\.$mountain)" is one of the app's own Siri phrases; if Siri hands the
        // parameter back as "to Semeru" rather than cleanly isolating "Semeru", this must still
        // score as the exact match it really is, not a fuzzy substring match that falls under
        // the confidence bar MountainEntityQuery uses to resolve without asking the user to pick.
        let match = try #require(MountainDatabase.bestMatch(for: "to Semeru"))
        #expect(match.mountain.name == "Mount Semeru")
        #expect(match.confidence == 1.0)
    }

    @Test func aLeadingUpConnectorStillResolvesAsAnExactMatch() throws {
        // "...up \(\.$mountain)" is the app's other Siri phrase with a trailing parameter.
        let match = try #require(MountainDatabase.bestMatch(for: "up Rinjani"))
        #expect(match.mountain.name == "Mount Rinjani")
        #expect(match.confidence == 1.0)
    }

    @Test func aConnectorWordAloneIsNotConfusedWithAMountainNamedToOrUp() {
        // Stripping a leading connector shouldn't make an unrelated short query match anything.
        #expect(MountainDatabase.bestMatch(for: "to") == nil)
    }

    @Test func matchingStillWorksWithoutAConnector() throws {
        let match = try #require(MountainDatabase.bestMatch(for: "Semeru"))
        #expect(match.mountain.name == "Mount Semeru")
        #expect(match.confidence == 1.0)
    }

    // MARK: - The no-speech-yet fallback list

    @Test func popularIsNotJustTheFirstCuratedEntries() {
        // Regression check for the actual report: every quick-pick used to be Central Java,
        // because that's where the curated list's first 8 entries happen to cluster — reading
        // as a far narrower database than the one actually behind it.
        let regions = Set(MountainDatabase.popular.map(\.region))
        #expect(regions.count > 1)
    }

    @Test func popularNamesAllResolve() {
        // Every hand-picked name must actually exist in the curated list, or it silently drops
        // out of `popular` — this catches that at the name-list level instead.
        #expect(MountainDatabase.popular.count == MountainDatabase.popularNames.count)
    }

    // MARK: - Deterministic tie-breaking

    @Test func aCuratedEntryWinsATieOverANoisyGazetteerAlias() throws {
        // The real bug behind the "Semeru" flakiness above: "Gunung Semen" (an unrelated 2945m
        // peak) lists "Gunung Semeru" as one of its own gazetteer-sourced aliases, so it scores
        // an exact 1.0 for "semeru" too — tied with the real, curated Mount Semeru. Before the
        // explicit tiebreak, which one won depended on `Dictionary`'s per-process hash-seed
        // iteration order, so this couldn't be made to fail reliably within a single test run —
        // only intermittently, across separate `xcodebuild test` invocations.
        let match = try #require(MountainDatabase.bestMatch(for: "Semeru"))
        #expect(match.mountain.name == "Mount Semeru")
        #expect(match.mountain.elevationMeters == 3676) // not "Gunung Semen"'s 2945
    }
}

struct MountainEntityQueryTests {
    @Test func matchingCarriesTheRawQueryAsHeardAs() async throws {
        // What ScheduleHikeIntent puts on the saved HikePlan so the user can see what Siri
        // actually heard, not just what it matched that to.
        let results = try await MountainEntityQuery().entities(matching: "to Semeru")
        let semeru = try #require(results.first { $0.name == "Mount Semeru" })
        #expect(semeru.heardAs == "to Semeru")
    }

    @Test func suggestedEntitiesCarryNoHeardAs() async throws {
        // Nothing was said yet for these — there's no "what the user said" to report.
        let results = try await MountainEntityQuery().suggestedEntities()
        #expect(results.allSatisfy { $0.heardAs == nil })
    }
}
