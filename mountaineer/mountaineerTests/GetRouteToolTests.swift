import Testing
import Foundation
@testable import mountaineer

/// `getRoute` used to divide the straight-line distance from the user's current location by a
/// walking speed, telling someone in another city their hike would take "roughly 140 hours".
struct GetRouteToolTests {
    private func plan(length: Double = 0, gain: Int = 0, latitude: Double? = -7.4548, longitude: Double? = 110.4404) -> HikePlan {
        HikePlan(id: UUID(), name: "Mount Merbabu", location: "Central Java", date: Date(), difficulty: "",
                 elevationGain: gain, durationHours: 0, weather: "", summary: "", checklist: [],
                 lengthKilometers: length, latitude: latitude, longitude: longitude)
    }

    @Test func aFullPlanReportsTrailLengthGainAndANaismithTime() {
        let text = GetRouteTool.summary(for: plan(length: 10, gain: 1000), straightLineKilometers: nil)

        #expect(text.contains("Summit of Mount Merbabu is at -7.4548, 110.4404."))
        #expect(text.contains("10.0 km with 1000 m of elevation gain"))
        #expect(text.contains("about 3.7 hours by Naismith's Rule"))
    }

    @Test func aLengthWithoutElevationGainSaysTheTimeCantBeEstimated() {
        let text = GetRouteTool.summary(for: plan(length: 8.5), straightLineKilometers: nil)

        #expect(text.contains("8.5 km"))
        #expect(text.contains("a hiking time can't be estimated"))
        #expect(!text.contains("Naismith"))
    }

    @Test func aPlanWithNoTrailDataSaysSo() {
        #expect(GetRouteTool.summary(for: plan(), straightLineKilometers: nil).contains("no trail length or elevation gain yet"))
    }

    @Test func missingSummitCoordinatesAreReportedWithoutInventingADistance() {
        let text = GetRouteTool.summary(for: plan(length: 10, gain: 1000, latitude: nil, longitude: nil), straightLineKilometers: nil)

        #expect(text.contains("summit coordinates aren't known yet"))
        #expect(!text.contains("current location"))
    }

    @Test func theDistanceFromTheUserIsStraightLineOnlyWithNoHikingTimeAttached() {
        let text = GetRouteTool.summary(for: plan(length: 10, gain: 1000), straightLineKilometers: 500)

        #expect(text.contains("500.0 km in a straight line"))
        #expect(text.contains("not the trail distance or a hiking time"))
        #expect(!text.contains("hours of hiking"))
        #expect(!text.contains("roughly"))
    }

    @Test func anUnavailableLocationIsSaidPlainly() {
        #expect(GetRouteTool.summary(for: plan(length: 10, gain: 1000), straightLineKilometers: nil).contains("current location isn't available"))
    }
}
