import Foundation
import MapKit

enum MapFraming {
    /// A map rect showing both points with some room around them, so the user's position and the
    /// summit are on screen together. Never tighter than `minimumMeters` across, so two nearby
    /// points (or the same one) don't zoom to street level.
    static func rect(
        containing first: CLLocationCoordinate2D,
        _ second: CLLocationCoordinate2D,
        padding: Double = 0.35,
        minimumMeters: Double = 2_000
    ) -> MKMapRect {
        let a = MKMapPoint(first)
        let b = MKMapPoint(second)
        let box = MKMapRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))

        let pointsPerMeter = MKMapPointsPerMeterAtLatitude((first.latitude + second.latitude) / 2)
        let minimum = minimumMeters * pointsPerMeter
        let width = max(box.width * (1 + 2 * padding), minimum)
        let height = max(box.height * (1 + 2 * padding), minimum)

        return MKMapRect(x: box.midX - width / 2, y: box.midY - height / 2, width: width, height: height)
    }
}
