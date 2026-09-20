import Testing
import Foundation
@testable import mountaineer

/// Elevation gain must not depend on which end of the route's chain happens to come first,
/// and must count a there-and-back climb once (the original version summed rises in
/// whatever direction the chain ran: Semeru 3,334 m against roughly 1,600 m of climb).
struct ElevationGainTests {
    @Test func aStraightClimbCountsInFull() {
        #expect(ElevationService.climbGain(along: [0, 100, 200, 300]) == 300)
    }

    @Test func theDirectionTheChainRunsDoesNotChangeTheResult() {
        #expect(ElevationService.climbGain(along: [300, 200, 100, 0]) == 300)
    }

    @Test func aThereAndBackRouteCountsTheClimbOnce() {
        #expect(ElevationService.climbGain(along: [0, 100, 200, 100, 0]) == 200)
    }

    @Test func dipsOnTheWayUpAreNotSubtracted() {
        #expect(ElevationService.climbGain(along: [0, 100, 50, 150]) == 200)
    }

    @Test func wigglesBelowTheNoiseFloorAreIgnored() {
        #expect(ElevationService.climbGain(along: [0, 2, 1, 3, 2, 4]) == 0)
    }

    @Test func tooFewSamplesGiveNoResult() {
        #expect(ElevationService.climbGain(along: []) == nil)
        #expect(ElevationService.climbGain(along: [5]) == nil)
    }

    private func route(count: Int) -> [RouteCoordinate] {
        (0..<count).map { RouteCoordinate(latitude: 0, longitude: Double($0)) }
    }

    @Test func aShortRouteIsNotDownsampled() {
        #expect(ElevationService.downsample(route(count: 40), to: 100).count == 40)
    }

    @Test func aLongRouteIsDownsampledKeepingBothEndsInOrder() {
        let sampled = ElevationService.downsample(route(count: 250), to: 100)
        let longitudes = sampled.map(\.longitude)

        #expect(sampled.count == 100)
        #expect(longitudes.first == 0)
        #expect(longitudes.last == 249)
        #expect(longitudes == longitudes.sorted())
    }
}
