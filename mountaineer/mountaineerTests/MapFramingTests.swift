import Testing
import MapKit
@testable import mountaineer

struct MapFramingTests {
    private let jakarta = CLLocationCoordinate2D(latitude: -6.2, longitude: 106.85)
    private let merbabu = CLLocationCoordinate2D(latitude: -7.454, longitude: 110.44)

    @Test func showsBothPointsWithRoomAround() {
        let rect = MapFraming.rect(containing: jakarta, merbabu)
        #expect(rect.contains(MKMapPoint(jakarta)))
        #expect(rect.contains(MKMapPoint(merbabu)))

        // Neither point sits on the edge.
        let inner = rect.insetBy(dx: rect.width * 0.05, dy: rect.height * 0.05)
        #expect(inner.contains(MKMapPoint(jakarta)))
        #expect(inner.contains(MKMapPoint(merbabu)))
    }

    @Test func orderOfThePointsDoesNotMatter() {
        #expect(MKMapRectEqualToRect(MapFraming.rect(containing: jakarta, merbabu), MapFraming.rect(containing: merbabu, jakarta)))
    }

    @Test func nearbyPointsDoNotZoomToStreetLevel() {
        let rect = MapFraming.rect(containing: merbabu, merbabu)
        let widthMeters = rect.width / MKMapPointsPerMeterAtLatitude(merbabu.latitude)
        #expect(widthMeters >= 2_000)
        #expect(rect.contains(MKMapPoint(merbabu)))
    }
}
