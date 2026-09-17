import Foundation

enum ElevationError: Error {
    case requestFailed
}

/// Samples elevation along a set of route coordinates (typically the geometry
/// `TrailRouteService` already fetched) via Open-Topo-Data's free public SRTM
/// endpoint, and derives real elevation gain from it — closing the gap left when
/// trail geometry was added: Overpass returns lat/lon, never elevation.
enum ElevationService {
    private static let endpoint = URL(string: "https://api.opentopodata.org/v1/srtm90m")!
    /// Open-Topo-Data's free instance caps a request at 100 locations.
    private static let maxPointsPerRequest = 100
    /// SRTM's ~90m resolution carries real vertical noise — a raw sum of every
    /// consecutive-sample delta overstates gain on flat/gently-sloped ground.
    /// Only counting a step once it clears this floor keeps the result closer to
    /// true cumulative gain, the same net-not-raw treatment `ReadinessCalculator`
    /// already gives elevation gain.
    private static let noiseFloorMeters = 3.0

    static func fetchElevationGain(along coordinates: [RouteCoordinate]) async throws -> Int {
        let sampled = downsample(coordinates, to: maxPointsPerRequest)
        guard sampled.count >= 2 else { throw ElevationError.requestFailed }

        let locations = sampled.map { "\($0.latitude),\($0.longitude)" }.joined(separator: "|")
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "locations", value: locations)]

        guard let url = components?.url else { throw ElevationError.requestFailed }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(from: url)
        } catch {
            throw ElevationError.requestFailed
        }

        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw ElevationError.requestFailed
        }

        let decoded: OpenTopoDataResponse
        do {
            decoded = try JSONDecoder().decode(OpenTopoDataResponse.self, from: data)
        } catch {
            throw ElevationError.requestFailed
        }

        let elevations = decoded.results.map(\.elevation)
        guard elevations.count >= 2 else { throw ElevationError.requestFailed }

        var gain = 0.0
        for (previous, current) in zip(elevations, elevations.dropFirst()) {
            let delta = current - previous
            if delta > noiseFloorMeters {
                gain += delta
            }
        }

        return Int(gain.rounded())
    }

    /// Evenly spaced by index (not distance) — good enough for a first real-data
    /// pass, and keeps this to one HTTP request instead of paging through hundreds
    /// of raw OSM nodes against a rate-limited free API.
    private static func downsample(_ coordinates: [RouteCoordinate], to maxCount: Int) -> [RouteCoordinate] {
        guard coordinates.count > maxCount else { return coordinates }

        let stride = Double(coordinates.count - 1) / Double(maxCount - 1)
        return (0..<maxCount).map { index in
            coordinates[Int((Double(index) * stride).rounded())]
        }
    }

    private struct OpenTopoDataResponse: Decodable {
        let results: [Result]

        struct Result: Decodable {
            let elevation: Double
        }
    }
}
