import Testing
import Foundation
import CoreLocation
@testable import mountaineer

/// Automatic trail data must pick the right route, never overwrite what the user typed, and not
/// hammer OpenStreetMap: the tabs are rebuilt on every scene activation, so every rule here is
/// what stops a rebuild from repeating a lookup or undoing the user's own number.
struct TrailRouteSelectionTests {
    private func route(_ id: Int, _ name: String, km: Double, fromSummit meters: Double) -> TrailRoute {
        TrailRoute(id: id, name: name, distanceKilometers: km, distanceFromSummitMeters: meters,
                   coordinates: [RouteCoordinate(latitude: 0, longitude: 0), RouteCoordinate(latitude: 0, longitude: 0.01)])
    }

    // Merbabu's real search results (lengths from the live check) plus a neighbouring peak's route.
    private var merbabu: [TrailRoute] {
        [
            route(1, "Gunung Merbabu (Selo BC)", km: 8.5, fromSummit: 47),
            route(2, "Gunung Merbabu (Grenden BC)", km: 5.8, fromSummit: 94),
            route(3, "Gunung Merbabu (Thekelan BC)", km: 6.1, fromSummit: 124),
            route(4, "Gunung Andong", km: 3.2, fromSummit: 9_837)
        ]
    }

    @Test func theShortestRouteThatReachesTheSummitIsChosen() {
        #expect(TrailDataService.automaticChoice(from: merbabu)?.name == "Gunung Merbabu (Grenden BC)")
    }

    @Test func aShorterRouteToAnotherMountainIsNeverChosen() {
        // Andong's 3.2 km route is shorter than every Merbabu route but is 9.8 km from Merbabu's summit.
        #expect(TrailDataService.automaticChoice(from: merbabu)?.name != "Gunung Andong")
    }

    @Test func nothingIsChosenWhenNoRouteReachesTheSummit() {
        let farAway = [route(1, "Gunung Timanuk", km: 11.8, fromSummit: 6_788)]
        #expect(TrailDataService.automaticChoice(from: farAway) == nil)
    }

    @Test func theChooserListsRoutesReachingTheSummitShortestFirst() {
        #expect(TrailDataService.choosable(from: merbabu).map(\.name) == [
            "Gunung Merbabu (Grenden BC)", "Gunung Merbabu (Thekelan BC)", "Gunung Merbabu (Selo BC)"
        ])
    }

    @Test func whenNoneReachTheSummitTheChooserStillOffersThemNearestFirst() {
        let far = [route(1, "B", km: 5, fromSummit: 9_000), route(2, "A", km: 9, fromSummit: 6_000)]
        #expect(TrailDataService.choosable(from: far).map(\.name) == ["A", "B"])
    }

    @Test func aRoutesDistinguishingNameIsExtractedForTheTileCaption() {
        #expect(TrailDataService.shortName(forRouteNamed: "Gunung Merbabu (Selo BC)") == "Selo BC")
        #expect(TrailDataService.shortName(forRouteNamed: "Mount Rinjani via Senaru") == "Senaru")
        #expect(TrailDataService.shortName(forRouteNamed: "Gunung Andong (Loop)") == "Loop")
        #expect(TrailDataService.shortName(forRouteNamed: "Gunung Semeru") == nil)
        #expect(TrailDataService.shortName(forRouteNamed: "Unnamed trail") == nil)
    }
}

struct TrailDataApplyTests {
    private let route = TrailRoute(id: 1, name: "Gunung Merbabu (Grenden BC)", distanceKilometers: 5.849,
                                   distanceFromSummitMeters: 94,
                                   coordinates: [RouteCoordinate(latitude: 1, longitude: 2), RouteCoordinate(latitude: 3, longitude: 4)])

    private func plan(length: Double = 0, gain: Int = 0) -> HikePlan {
        HikePlan(id: UUID(), name: "Mount Merbabu", location: "", date: Date(), difficulty: "", elevationGain: gain,
                 durationHours: 0, weather: "", summary: "", checklist: [], lengthKilometers: length)
    }

    @Test func anEmptyLengthIsFilledInRoundedToOneDecimalWithTheRouteAndItsName() throws {
        let result = try #require(TrailDataService.updated(plan(), with: route, elevationGain: 1200, replacingLength: false))

        #expect(result.lengthKilometers == 5.8)
        #expect(result.elevationGain == 1200)
        #expect(result.routeName == "Gunung Merbabu (Grenden BC)")
        #expect(result.routeCoordinates.count == 2)
    }

    @Test func aLengthTheUserTypedIsNeverOverwrittenAutomatically() {
        #expect(TrailDataService.updated(plan(length: 7.5), with: route, elevationGain: 1200, replacingLength: false) == nil)
    }

    @Test func choosingARouteExplicitlyReplacesTheLengthAndRecomputesTheGain() throws {
        let result = try #require(TrailDataService.updated(plan(length: 7.5, gain: 900), with: route, elevationGain: 1200, replacingLength: true))

        #expect(result.lengthKilometers == 5.8)
        #expect(result.elevationGain == 1200)
    }

    @Test func anElevationGainTheUserTypedSurvivesAnAutomaticRouteFill() throws {
        let result = try #require(TrailDataService.updated(plan(gain: 900), with: route, elevationGain: 1200, replacingLength: false))
        #expect(result.elevationGain == 900)
    }

    @Test func aLaterElevationLookupOnlyFillsAnEmptyGain() throws {
        #expect(TrailDataService.updated(plan(gain: 900), elevationGain: 1200) == nil)
        #expect(try #require(TrailDataService.updated(plan(), elevationGain: 1200)).elevationGain == 1200)
    }

    @Test func plansSavedBeforeRouteNamesExistedStillLoad() throws {
        let json = #"{"id":"\#(UUID().uuidString)","name":"x","location":"y","date":0,"difficulty":"d","elevationGain":0,"durationHours":0,"weather":"w","summary":"s","checklist":[]}"#
        let decoded = try JSONDecoder().decode(HikePlan.self, from: Data(json.utf8))

        #expect(decoded.routeName == nil)
        #expect(decoded.routeCoordinates.isEmpty)
    }
}

struct TrailFetchGatingTests {
    private let now = Date()

    @Test func aFreshHikeIsLookedUp() {
        #expect(TrailFetchStore.shouldAttemptRoute(nil, now: now))
        #expect(TrailFetchStore.shouldAttemptElevation(nil, now: now))
    }

    @Test func aCompletedNoRouteAnswerIsTrustedForAMonth() {
        var record = TrailFetchRecord(); record.routeNotFoundAt = now.addingTimeInterval(-29 * 86_400)
        #expect(!TrailFetchStore.shouldAttemptRoute(record, now: now))

        record.routeNotFoundAt = now.addingTimeInterval(-31 * 86_400)
        #expect(TrailFetchStore.shouldAttemptRoute(record, now: now))
    }

    @Test func aFailedLookupWaitsTenMinutesSoARebuildDoesNotRepeatIt() {
        var record = TrailFetchRecord(); record.routeFailedAt = now.addingTimeInterval(-60)
        #expect(!TrailFetchStore.shouldAttemptRoute(record, now: now))

        record.routeFailedAt = now.addingTimeInterval(-11 * 60)
        #expect(TrailFetchStore.shouldAttemptRoute(record, now: now))
    }

    @Test func aResolvedElevationIsNeverLookedUpAgainButAFailedOneRetriesAfterAnHour() {
        var record = TrailFetchRecord(); record.elevationResolved = true
        #expect(!TrailFetchStore.shouldAttemptElevation(record, now: now))

        record = TrailFetchRecord(); record.elevationFailedAt = now.addingTimeInterval(-600)
        #expect(!TrailFetchStore.shouldAttemptElevation(record, now: now))

        record.elevationFailedAt = now.addingTimeInterval(-3_700)
        #expect(TrailFetchStore.shouldAttemptElevation(record, now: now))
    }

    @Test func aRecordSurvivesBeingSavedAndReloaded() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let id = UUID()
        var record = TrailFetchRecord(); record.routeFailedAt = now; record.elevationResolved = true
        TrailFetchStore.save(record, for: id, in: dir)

        #expect(TrailFetchStore.record(for: id, in: dir) == record)
        #expect(TrailFetchStore.record(for: UUID(), in: dir) == nil)
    }
}

/// The Overpass call retries only what is transient, and its response parsing had no test.
struct OverpassResponseTests {
    private let summit = CLLocationCoordinate2D(latitude: 0, longitude: 0.02)

    private func json(_ body: String) -> Data { Data(body.utf8) }

    @Test func aRelationBecomesARouteWithItsNameLengthAndDistanceFromTheSummit() throws {
        let response = json("""
        {"elements":[{"type":"relation","id":42,"tags":{"name":"Gunung X (Selo BC)"},"members":[
          {"type":"way","ref":1,"role":"","geometry":[{"lat":0,"lon":0},{"lat":0,"lon":0.01}]},
          {"type":"way","ref":2,"role":"","geometry":[{"lat":0,"lon":0.02},{"lat":0,"lon":0.01}]}
        ]}]}
        """)

        let route = try #require(try TrailRouteService.routes(from: response, summit: summit).first)

        #expect(route.id == 42)
        #expect(route.name == "Gunung X (Selo BC)")
        // Two ways of 0.01 degrees each, the second stored reversed: about 2.2 km, not 3.3.
        #expect(abs(route.distanceKilometers - 2.22) < 0.05)
        #expect(route.distanceFromSummitMeters < 1)
    }

    @Test func anUnnamedRelationFallsBackToItsRefOrAGenericName() throws {
        let response = json("""
        {"elements":[
          {"type":"relation","id":1,"tags":{"ref":"12"},"members":[{"type":"way","ref":1,"role":"","geometry":[{"lat":0,"lon":0},{"lat":0,"lon":0.01}]}]},
          {"type":"relation","id":2,"members":[{"type":"way","ref":2,"role":"","geometry":[{"lat":0,"lon":0.02},{"lat":0,"lon":0.03}]}]}
        ]}
        """)

        let names = Set(try TrailRouteService.routes(from: response, summit: summit).map(\.name))
        #expect(names == ["Route 12", "Unnamed trail"])
    }

    @Test func aResponseWithNoUsableRouteIsNoRouteFoundNotAFailure() {
        #expect(throws: TrailRouteError.noRouteFound) {
            try TrailRouteService.routes(from: json(#"{"elements":[]}"#), summit: summit)
        }
        // A relation whose members carry no geometry (nodes only) yields nothing to draw.
        #expect(throws: TrailRouteError.noRouteFound) {
            try TrailRouteService.routes(from: json(#"{"elements":[{"type":"relation","id":1,"members":[{"type":"node","ref":9,"role":""}]}]}"#), summit: summit)
        }
    }

    @Test func aBodyThatIsNotOverpassJSONIsAFailure() {
        #expect(throws: TrailRouteError.requestFailed) {
            try TrailRouteService.routes(from: json("<html>429 Too Many Requests</html>"), summit: summit)
        }
    }

    @Test func onlyThrottlingAndOverloadStatusesAreRetried() {
        #expect(TrailRouteService.problem(forStatus: 200) == nil)
        for busy in [429, 502, 503, 504] { #expect(TrailRouteService.problem(forStatus: busy) == .busy) }
        for broken in [400, 403, 404, 406, 500] { #expect(TrailRouteService.problem(forStatus: broken) == .requestFailed) }
    }
}

/// The route list is kept on disk so the chooser doesn't wait on Overpass after every relaunch, but
/// it must never be shown for a different summit or once it has gone stale.
struct TrailRouteCacheTests {
    private let route = TrailRoute(id: 7, name: "Gunung Merbabu (Selo BC)", distanceKilometers: 8.5, distanceFromSummitMeters: 47,
                                   coordinates: [RouteCoordinate(latitude: -7.45, longitude: 110.44), RouteCoordinate(latitude: -7.46, longitude: 110.45)])
    private let now = Date()

    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func savedRoutesComeBackIntactForTheSameSummit() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        TrailRouteCacheStore.save([route], for: id, latitude: -7.4548, longitude: 110.4404, now: now, in: dir)

        #expect(TrailRouteCacheStore.routes(for: id, nearLatitude: -7.4548, longitude: 110.4404, now: now, in: dir) == [route])
    }

    @Test func aRetypedCoordinateWithinFiftyMetresStillMatches() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        TrailRouteCacheStore.save([route], for: id, latitude: -7.4548, longitude: 110.4404, now: now, in: dir)

        #expect(TrailRouteCacheStore.routes(for: id, nearLatitude: -7.4550, longitude: 110.4402, now: now, in: dir) != nil)
    }

    @Test func routesForADifferentSummitAreNeverReturned() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        TrailRouteCacheStore.save([route], for: id, latitude: -7.4548, longitude: 110.4404, now: now, in: dir)

        // The hike's coordinates were edited to another mountain (Andong, ~9 km away).
        #expect(TrailRouteCacheStore.routes(for: id, nearLatitude: -7.3887, longitude: 110.3716, now: now, in: dir) == nil)
    }

    @Test func aMonthOldListIsIgnored() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        TrailRouteCacheStore.save([route], for: id, latitude: -7.4548, longitude: 110.4404, now: now, in: dir)

        #expect(TrailRouteCacheStore.routes(for: id, nearLatitude: -7.4548, longitude: 110.4404, now: now.addingTimeInterval(29 * 86_400), in: dir) != nil)
        #expect(TrailRouteCacheStore.routes(for: id, nearLatitude: -7.4548, longitude: 110.4404, now: now.addingTimeInterval(31 * 86_400), in: dir) == nil)
    }

    @Test func nothingIsReturnedForAHikeThatWasNeverSearched() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(TrailRouteCacheStore.routes(for: UUID(), nearLatitude: 0, longitude: 0, in: dir) == nil)
    }
}
