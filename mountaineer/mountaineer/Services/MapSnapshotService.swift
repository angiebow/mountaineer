import Foundation
import MapKit
import UIKit

enum MapSnapshotError: Error {
    case renderingFailed
}

/// Renders a `HikeNavigationView` map region into a flat offline `UIImage` — the
/// summit marker and trail route are drawn on top of the raw map tiles with
/// `UIGraphicsImageRenderer`, reproducing what's already visible in the live `Map`,
/// so a saved snapshot still shows the destination and route even with no signal to
/// re-fetch tiles or re-run `TrailRouteService` later.
enum MapSnapshotService {
    private static let outputSize = CGSize(width: 640, height: 480)

    @MainActor
    static func renderSnapshot(
        region: MKCoordinateRegion,
        destinationCoordinate: CLLocationCoordinate2D?,
        routeCoordinates: [RouteCoordinate],
        routeColor: UIColor
    ) async throws -> UIImage {
        let options = MKMapSnapshotter.Options()
        options.region = region
        options.size = outputSize
        options.mapType = .standard
        options.showsBuildings = true

        let snapshotter = MKMapSnapshotter(options: options)

        let snapshot: MKMapSnapshotter.Snapshot
        do {
            snapshot = try await snapshotter.start()
        } catch {
            throw MapSnapshotError.renderingFailed
        }

        let renderer = UIGraphicsImageRenderer(size: outputSize)
        return renderer.image { context in
            snapshot.image.draw(at: .zero)

            let cgContext = context.cgContext

            if routeCoordinates.count >= 2 {
                let path = UIBezierPath()
                let points = routeCoordinates.map { snapshot.point(for: $0.coordinate) }
                path.move(to: points[0])
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }

                cgContext.setStrokeColor(routeColor.cgColor)
                cgContext.setLineWidth(3)
                cgContext.setLineJoin(.round)
                cgContext.setLineCap(.round)
                path.stroke()
            }

            if let destinationCoordinate {
                let center = snapshot.point(for: destinationCoordinate)
                let radius: CGFloat = 8
                let markerRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

                cgContext.setFillColor(routeColor.cgColor)
                cgContext.setStrokeColor(UIColor.white.cgColor)
                cgContext.setLineWidth(2)
                cgContext.fillEllipse(in: markerRect)
                cgContext.strokeEllipse(in: markerRect)
            }
        }
    }
}
