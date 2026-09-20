import Testing
import Foundation
import CoreLocation
@testable import mountaineer

/// Regression tests for the bugs found by running `TrailRouteService` against live
/// Overpass data: reversed ways adding phantom "jump" distance (Semeru measured 42 km
/// against 21 km of trail), and a way listed twice being counted twice.
struct TrailRouteBuildingTests {
    /// 0.01 degrees of longitude on the equator, about 1.1 km.
    private let step = 0.01
    private let summit = CLLocationCoordinate2D(latitude: 0, longitude: 0.02)

    private func point(_ longitude: Double) -> RouteCoordinate {
        RouteCoordinate(latitude: 0, longitude: longitude)
    }

    private var oneStepMeters: Double {
        CLLocation(latitude: 0, longitude: 0).distance(from: CLLocation(latitude: 0, longitude: step))
    }

    private func build(_ ways: [(ref: Int, points: [RouteCoordinate])], summit: CLLocationCoordinate2D? = nil) -> TrailRoute? {
        TrailRouteService.buildRoute(id: 1, name: "Test", ways: ways, summit: summit ?? self.summit)
    }

    @Test func distanceIsTheSumOfTheWayLengths() throws {
        let route = try #require(build([
            (1, [point(0), point(step)]),
            (2, [point(step), point(2 * step)])
        ]))

        #expect(abs(route.distanceKilometers * 1000 - 2 * oneStepMeters) < 1)
    }

    @Test func aReversedWayAddsNoJumpDistance() throws {
        let route = try #require(build([
            (1, [point(0), point(step)]),
            (2, [point(2 * step), point(step)])
        ]))

        #expect(abs(route.distanceKilometers * 1000 - 2 * oneStepMeters) < 1)
        #expect(route.coordinates.map(\.longitude) == [0, step, step, 2 * step])
    }

    @Test func aReversedFirstWayIsFlippedToLeadIntoTheSecond() throws {
        let route = try #require(build([
            (1, [point(step), point(0)]),
            (2, [point(step), point(2 * step)])
        ]))

        #expect(route.coordinates.map(\.longitude) == [0, step, step, 2 * step])
    }

    @Test func aWayListedTwiceIsCountedOnce() throws {
        let route = try #require(build([
            (1, [point(0), point(step)]),
            (2, [point(step), point(2 * step)]),
            (1, [point(0), point(step)])
        ]))

        #expect(abs(route.distanceKilometers * 1000 - 2 * oneStepMeters) < 1)
        #expect(route.coordinates.count == 4)
    }

    @Test func aGapBetweenWaysIsNotCountedAsTrail() throws {
        let route = try #require(build([
            (1, [point(0), point(step)]),
            (2, [point(5 * step), point(6 * step)])
        ]))

        #expect(abs(route.distanceKilometers * 1000 - 2 * oneStepMeters) < 1)
    }

    @Test func closestApproachIsMeasuredFromTheSummit() throws {
        let reaches = try #require(build([(1, [point(0), point(2 * step)])]))
        #expect(reaches.distanceFromSummitMeters < 1)

        let farAway = try #require(build(
            [(1, [point(0), point(2 * step)])],
            summit: CLLocationCoordinate2D(latitude: 0.5, longitude: 0.5)
        ))
        #expect(farAway.distanceFromSummitMeters > 50_000)
    }

    @Test func noWaysProducesNoRoute() {
        #expect(build([]) == nil)
    }
}
