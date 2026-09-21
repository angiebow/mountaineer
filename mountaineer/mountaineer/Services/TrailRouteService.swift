import Foundation
import CoreLocation
import OSLog

/// A real hiking route near a summit, resolved from OpenStreetMap via the Overpass API.
struct TrailRoute: Identifiable, Codable, Equatable {
    /// The OSM relation id — unique, unlike `name` (two relations can share one).
    let id: Int
    let name: String
    let distanceKilometers: Double
    /// How close this route comes to the summit coordinate that was searched, in meters.
    /// The search covers routes within a radius, so it also returns neighboring peaks'
    /// routes; this is what tells them apart from routes that actually reach the summit.
    let distanceFromSummitMeters: Double
    let coordinates: [RouteCoordinate]
}

extension RouteCoordinate {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

enum TrailRouteError: Error, Equatable {
    /// Overpass couldn't be reached or answered badly.
    case requestFailed
    /// Overpass is throttling or overloaded (HTTP 429/502/503/504) and stayed that way after retries.
    case busy
    /// The device has no connection.
    case offline
    /// Overpass answered fine and has no hiking route near this summit.
    case noRouteFound
}

/// Fetches real hiking-trail geometry from OpenStreetMap's Overpass API, replacing
/// hand-typed trail length with a computed one and giving `HikeNavigationView` an
/// actual polyline to draw instead of two disconnected markers.
///
/// One query per call. A throttled or overloaded answer (the public instance does this to bursts of
/// requests) is retried twice after a pause; anything else fails at once. Callers decide about caching.
enum TrailRouteService {
    private static let endpoint = URL(string: "https://overpass-api.de/api/interpreter")!
    private static let logger = Logger(subsystem: "com.angiebow.tldw.mountaineer", category: "TrailRouteService")
    private static let searchRadiusMeters = 15_000

    /// Looks up named hiking routes (OSM `route=hiking` relations) with any part within
    /// `searchRadiusMeters` of `coordinate`, closest to the summit first. A summit often has
    /// several trailheads (e.g. Rinjani's Sembalun and Senaru routes), and the radius also
    /// catches neighboring peaks' routes — see `TrailRoute.distanceFromSummitMeters`.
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

        var lastFailure = TrailRouteError.requestFailed
        for (attempt, pause) in ([0] + retryPausesSeconds).enumerated() {
            if pause > 0 { try? await Task.sleep(nanoseconds: UInt64(pause) * 1_000_000_000) }

            do {
                logger.notice("Overpass query, attempt \(attempt + 1)")
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? -1

                if let problem = problem(forStatus: status) {
                    logger.error("Overpass answered HTTP \(status)")
                    lastFailure = problem
                    if problem == .busy { continue }
                    throw problem
                }
                return try routes(from: data, summit: coordinate)
            } catch let error as TrailRouteError {
                throw error
            } catch {
                // Every failure reaches the user as a short message, so record which one it was.
                logger.error("Overpass request failed: \(error.localizedDescription) (code \((error as NSError).code))")
                if isOffline(error) { throw TrailRouteError.offline }
                if (error as? URLError)?.code == .timedOut { lastFailure = .busy; continue }
                throw TrailRouteError.requestFailed
            }
        }
        throw lastFailure
    }

    /// Seconds to wait before each retry of a throttled or timed-out request.
    private static let retryPausesSeconds = [3, 8]

    /// nil for success; `.busy` for the statuses Overpass uses when it is throttling or overloaded.
    static func problem(forStatus status: Int) -> TrailRouteError? {
        switch status {
        case 200: return nil
        case 429, 502, 503, 504: return .busy
        default: return .requestFailed
        }
    }

    private static func isOffline(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff].contains(code)
    }

    /// Turns an Overpass response body into routes, closest to the summit first.
    static func routes(from data: Data, summit: CLLocationCoordinate2D) throws -> [TrailRoute] {
        let decoded: OverpassResponse
        do {
            decoded = try JSONDecoder().decode(OverpassResponse.self, from: data)
        } catch {
            logger.error("Overpass response could not be decoded: \(error.localizedDescription)")
            throw TrailRouteError.requestFailed
        }

        let routes = decoded.elements
            .compactMap { route(from: $0, summit: summit) }
            .sorted { $0.distanceFromSummitMeters < $1.distanceFromSummitMeters }
        guard !routes.isEmpty else { throw TrailRouteError.noRouteFound }
        return routes
    }

    private static func route(from element: OverpassElement, summit: CLLocationCoordinate2D) -> TrailRoute? {
        guard element.type == "relation" else { return nil }

        let ways: [(ref: Int, points: [RouteCoordinate])] = (element.members ?? [])
            .filter { $0.type == "way" }
            .compactMap { member in
                guard let geometry = member.geometry, geometry.count >= 2 else { return nil }
                return (member.ref, geometry.map { RouteCoordinate(latitude: $0.lat, longitude: $0.lon) })
            }

        let name = element.tags?["name"] ?? element.tags?["ref"].map { "Route \($0)" } ?? "Unnamed trail"
        return buildRoute(id: element.id, name: name, ways: ways, summit: summit)
    }

    /// The pure part of turning a relation's member ways into a `TrailRoute` — separate
    /// from the Overpass decoding so it can be tested without the network.
    static func buildRoute(id: Int, name: String, ways: [(ref: Int, points: [RouteCoordinate])], summit: CLLocationCoordinate2D) -> TrailRoute? {
        // A relation can list the same way more than once; count each only once.
        var seenWays = Set<Int>()
        let uniqueWays = ways.filter { seenWays.insert($0.ref).inserted }.map(\.points)
        guard !uniqueWays.isEmpty else { return nil }

        // Length is each way's own length, summed. It is deliberately not the length of the
        // concatenated path: ways are stored in arbitrary direction, so joining one way's last
        // point to the next way's first adds a straight "jump" as long as the whole next way
        // whenever it happens to be reversed — that made Semeru 42 km against 21 km of trail.
        let distanceMeters = uniqueWays.reduce(0) { $0 + pathLength($1) }
        let coordinates = chained(uniqueWays)

        let summitLocation = CLLocation(latitude: summit.latitude, longitude: summit.longitude)
        let closestApproach = coordinates
            .map { CLLocation(latitude: $0.latitude, longitude: $0.longitude).distance(from: summitLocation) }
            .min() ?? .infinity

        return TrailRoute(
            id: id,
            name: name,
            distanceKilometers: distanceMeters / 1000,
            distanceFromSummitMeters: closestApproach,
            coordinates: coordinates
        )
    }

    /// Joins ways head to tail by flipping each one to start nearest where the path so far
    /// ends, so the polyline follows the trail instead of jumping back along reversed ways.
    /// Ways that genuinely don't touch (branches) still leave a straight connector.
    private static func chained(_ ways: [[RouteCoordinate]]) -> [RouteCoordinate] {
        guard var path = ways.first else { return [] }

        // Nothing precedes the first way, so orient it by which end sits nearer the second.
        if let second = ways.dropFirst().first,
           let start = path.first, let end = path.last, let secondStart = second.first, let secondEnd = second.last {
            let nearest: (RouteCoordinate) -> Double = { min(meters($0, secondStart), meters($0, secondEnd)) }
            if nearest(start) < nearest(end) { path.reverse() }
        }

        for way in ways.dropFirst() {
            guard let end = path.last, let wayStart = way.first, let wayEnd = way.last else { continue }
            path.append(contentsOf: meters(end, wayStart) <= meters(end, wayEnd) ? way : way.reversed())
        }
        return path
    }

    private static func pathLength(_ path: [RouteCoordinate]) -> Double {
        zip(path, path.dropFirst()).reduce(0) { $0 + meters($1.0, $1.1) }
    }

    private static func meters(_ a: RouteCoordinate, _ b: RouteCoordinate) -> Double {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }

    // MARK: - Overpass JSON response shape

    private struct OverpassResponse: Decodable {
        let elements: [OverpassElement]
    }

    private struct OverpassElement: Decodable {
        let type: String
        let id: Int
        let tags: [String: String]?
        let members: [OverpassMember]?
    }

    private struct OverpassMember: Decodable {
        let type: String
        let ref: Int
        let geometry: [OverpassGeometryPoint]?
    }

    private struct OverpassGeometryPoint: Decodable {
        let lat: Double
        let lon: Double
    }
}
