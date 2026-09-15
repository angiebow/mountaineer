import Foundation
import CoreLocation

/// A real hiking route near a summit, resolved from OpenStreetMap via the Overpass API.
struct TrailRoute: Identifiable {
    var id: String { name }
    let name: String
    let distanceKilometers: Double
    let coordinates: [RouteCoordinate]
}

/// `CLLocationCoordinate2D` isn't `Codable` — this is the storable form kept on `HikePlan`
/// so a fetched route survives app relaunches without re-querying Overpass.
struct RouteCoordinate: Codable, Hashable {
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

enum TrailRouteError: Error {
    case requestFailed
    case noRouteFound
}

/// Fetches real hiking-trail geometry from OpenStreetMap's Overpass API, replacing
/// hand-typed trail length with a computed one and giving `HikeNavigationView` an
/// actual polyline to draw instead of two disconnected markers.
///
/// This is the app's first outbound network call — everything else (`WeatherService`,
/// the mountain gazetteer) is stubbed or bundled offline. Kept deliberately simple:
/// one query, no retries or caching beyond what the caller persists onto `HikePlan`.
enum TrailRouteService {
    private static let endpoint = URL(string: "https://overpass-api.de/api/interpreter")!
    private static let searchRadiusMeters = 15_000

    /// Looks up named hiking routes (OSM `route=hiking` relations) within
    /// `searchRadiusMeters` of `coordinate`. A summit often has several trailheads
    /// (e.g. Rinjani's Sembalun and Senaru routes), so this can return more than one.
    static func fetchRoutes(near coordinate: CLLocationCoordinate2D) async throws -> [TrailRoute] {
        let query = """
        [out:json][timeout:25];
        relation["route"="hiking"](around:\(searchRadiusMeters),\(coordinate.latitude),\(coordinate.longitude));
        out geom;
        """

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw TrailRouteError.requestFailed
        }
        request.httpBody = "data=\(encodedQuery)".data(using: .utf8)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw TrailRouteError.requestFailed
        }

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw TrailRouteError.requestFailed
        }

        let decoded: OverpassResponse
        do {
            decoded = try JSONDecoder().decode(OverpassResponse.self, from: data)
        } catch {
            throw TrailRouteError.requestFailed
        }

        let routes = decoded.elements.compactMap(routeFromRelation)
        guard !routes.isEmpty else { throw TrailRouteError.noRouteFound }
        return routes
    }

    /// Concatenates a relation's member-way geometries in member order. This doesn't
    /// re-stitch shared endpoints or fix direction mismatches between ways — a real
    /// route-relation stitcher is out of scope for this pass — but member order in a
    /// well-formed OSM hiking route relation is already head-to-tail, so summing
    /// consecutive-point distances across the concatenation gives a good real-data
    /// approximation of trail length.
    private static func routeFromRelation(_ element: OverpassElement) -> TrailRoute? {
        guard element.type == "relation" else { return nil }

        let coordinates = (element.members ?? [])
            .filter { $0.type == "way" }
            .flatMap { $0.geometry ?? [] }
            .map { RouteCoordinate(latitude: $0.lat, longitude: $0.lon) }

        guard coordinates.count >= 2 else { return nil }

        var distanceMeters = 0.0
        for (previous, current) in zip(coordinates, coordinates.dropFirst()) {
            let from = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
            let to = CLLocation(latitude: current.latitude, longitude: current.longitude)
            distanceMeters += from.distance(from: to)
        }

        let name = element.tags?["name"] ?? element.tags?["ref"].map { "Route \($0)" } ?? "Unnamed trail"

        return TrailRoute(name: name, distanceKilometers: distanceMeters / 1000, coordinates: coordinates)
    }

    // MARK: - Overpass JSON response shape

    private struct OverpassResponse: Decodable {
        let elements: [OverpassElement]
    }

    private struct OverpassElement: Decodable {
        let type: String
        let tags: [String: String]?
        let members: [OverpassMember]?
    }

    private struct OverpassMember: Decodable {
        let type: String
        let geometry: [OverpassGeometryPoint]?
    }

    private struct OverpassGeometryPoint: Decodable {
        let lat: Double
        let lon: Double
    }
}
