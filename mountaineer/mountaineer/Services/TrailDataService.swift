import Foundation
import CoreLocation

/// Fills in a hike's trail length and elevation gain automatically: the shortest OpenStreetMap
/// route that actually reaches the summit, then the elevation gain along it. The other routes
/// stay available through `RouteChooserView`.
///
/// "Shortest" is only meaningful among routes that reach the summit. The route search covers a
/// radius, so it also returns neighbouring peaks' routes (Merbabu's search returns Andong's 3.2 km
/// route, 9.8 km from Merbabu's summit), which would otherwise win.
///
/// Like `HikePhotoService`, the lookup runs as its own task that later callers join, because
/// `ContentView` rebuilds the whole tab view on every scene activation and every plan change,
/// which cancels anything tied to the view that started it. Attempts are remembered in
/// `TrailFetchStore` so a failing or empty lookup isn't repeated on every rebuild, and a length
/// the user typed is never overwritten.
enum TrailDataService {
    /// A route counts as reaching the summit when it passes this close to the summit coordinate.
    static let reachesSummitMeters = 1_000.0

    private static var inFlight: [UUID: Task<Void, Never>] = [:]
    private static var routeSearches: [UUID: Task<[TrailRoute], Error>] = [:]
    private static var routeCache: [UUID: (routes: [TrailRoute], fetchedAt: Date)] = [:]
    private static let routeCacheLifetime: TimeInterval = 30 * 60

    // MARK: - Finding routes

    /// The routes near a hike's summit, shared by the automatic fetch and the route chooser.
    ///
    /// The search runs as its own task that later callers join, and a recent result is reused.
    /// Tied to the chooser's own task it was cancelled a moment after it started: `ContentView`
    /// rebuilds the tab view on every scene activation and plan change, and a request cancelled
    /// that way surfaced as "Couldn't reach OpenStreetMap". Sharing it also means the chooser
    /// never fires a second Overpass request while the automatic fetch's is still running, and
    /// opens instantly once that has finished.
    static func routeCandidates(for plan: HikePlan) async throws -> [TrailRoute] {
        guard let latitude = plan.latitude, let longitude = plan.longitude else {
            throw TrailRouteError.requestFailed
        }

        if let cached = routeCache[plan.id], Date().timeIntervalSince(cached.fetchedAt) < routeCacheLifetime {
            return cached.routes
        }
        // Route lists rarely change and Overpass can take 30 s (its own timeout, then a retry), so the
        // last good answer is kept on disk: reopening the chooser after a relaunch is instant and
        // works offline.
        if let stored = TrailRouteCacheStore.routes(for: plan.id, nearLatitude: latitude, longitude: longitude) {
            routeCache[plan.id] = (stored, Date())
            return stored
        }
        if let running = routeSearches[plan.id] {
            return try await running.value
        }

        let planID = plan.id
        let search = Task { try await TrailRouteService.fetchRoutes(near: CLLocationCoordinate2D(latitude: latitude, longitude: longitude)) }
        routeSearches[planID] = search
        defer { routeSearches[planID] = nil }

        let routes = try await search.value
        routeCache[planID] = (routes, Date())
        TrailRouteCacheStore.save(routes, for: planID, latitude: latitude, longitude: longitude)
        return routes
    }

    // MARK: - Choosing a route (pure, tested)

    /// Routes that reach the summit, shortest first.
    static func reachingRoutes(_ routes: [TrailRoute]) -> [TrailRoute] {
        routes
            .filter { $0.distanceFromSummitMeters <= reachesSummitMeters }
            .sorted { $0.distanceKilometers < $1.distanceKilometers }
    }

    /// What gets filled in without asking: the shortest route that reaches the summit. Nil when
    /// none does, rather than guessing at a route to some other mountain.
    static func automaticChoice(from routes: [TrailRoute]) -> TrailRoute? {
        reachingRoutes(routes).first
    }

    /// What the route chooser lists: routes reaching the summit (shortest first), or, when none
    /// do, everything found nearest-first so the user can still pick one knowingly.
    static func choosable(from routes: [TrailRoute]) -> [TrailRoute] {
        let reaching = reachingRoutes(routes)
        return reaching.isEmpty ? routes.sorted { $0.distanceFromSummitMeters < $1.distanceFromSummitMeters } : reaching
    }

    /// The part of a route's name that tells it apart from its siblings, for the tile's subtitle:
    /// "Gunung Merbabu (Selo BC)" is "Selo BC", "Mount Rinjani via Senaru" is "Senaru". Nil when
    /// the name has nothing more specific than the mountain.
    static func shortName(forRouteNamed name: String) -> String? {
        if let open = name.lastIndex(of: "("), let close = name.lastIndex(of: ")"), open < close {
            let inner = name[name.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
            if !inner.isEmpty { return inner }
        }
        if let range = name.range(of: " via ", options: .caseInsensitive) {
            let rest = name[range.upperBound...].trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        return nil
    }

    /// `plan` with `route` applied, or nil when that would overwrite a length the user already has
    /// (unless the user is explicitly choosing this route).
    static func updated(_ plan: HikePlan, with route: TrailRoute, elevationGain: Int?, replacingLength: Bool) -> HikePlan? {
        if !replacingLength && plan.lengthKilometers > 0 { return nil }

        var result = plan
        result.lengthKilometers = (route.distanceKilometers * 10).rounded() / 10
        result.routeCoordinates = route.coordinates
        result.routeName = route.name
        if let elevationGain, replacingLength || plan.elevationGain == 0 {
            result.elevationGain = elevationGain
        }
        return result
    }

    /// `plan` with an automatically fetched elevation gain, or nil when it already has one.
    static func updated(_ plan: HikePlan, elevationGain: Int) -> HikePlan? {
        guard plan.elevationGain == 0 else { return nil }
        var result = plan
        result.elevationGain = elevationGain
        return result
    }

    // MARK: - Automatic fetch

    /// Whether `ensureTrailData` would do anything, so a screen can show "finding trail…" only
    /// when a lookup is really about to run.
    static func hasWork(for planID: UUID) -> Bool {
        if inFlight[planID] != nil { return true }
        guard let plan = currentPlan(planID), plan.latitude != nil, plan.longitude != nil else { return false }

        let record = TrailFetchStore.record(for: planID)
        let needsRoute = plan.lengthKilometers == 0 && TrailFetchStore.shouldAttemptRoute(record)
        let needsElevation = plan.elevationGain == 0 && !plan.routeCoordinates.isEmpty && TrailFetchStore.shouldAttemptElevation(record)
        return needsRoute || needsElevation
    }

    /// Safe to call every time the plan is shown. Does nothing when the hike already has its
    /// numbers, has no summit coordinates, or a recent attempt failed.
    static func ensureTrailData(for planID: UUID) async {
        if let running = inFlight[planID] {
            await running.value
            return
        }
        guard hasWork(for: planID) else { return }

        let lookup = Task { await fetchAndStore(planID: planID) }
        inFlight[planID] = lookup
        await lookup.value
        inFlight[planID] = nil
    }

    private static func fetchAndStore(planID: UUID) async {
        var record = TrailFetchStore.record(for: planID) ?? TrailFetchRecord()

        if let plan = currentPlan(planID), plan.lengthKilometers == 0, TrailFetchStore.shouldAttemptRoute(record),
           plan.latitude != nil, plan.longitude != nil {
            do {
                let routes = try await routeCandidates(for: plan)
                if let route = automaticChoice(from: routes) {
                    // Re-read the plan: the user may have typed a length while the lookup ran.
                    if let latest = currentPlan(planID), let updated = updated(latest, with: route, elevationGain: nil, replacingLength: false) {
                        HikeStore.savePlan(updated)
                    }
                } else {
                    record.routeNotFoundAt = Date()
                }
            } catch TrailRouteError.noRouteFound {
                record.routeNotFoundAt = Date()
            } catch {
                record.routeFailedAt = Date()
            }
            TrailFetchStore.save(record, for: planID)
        }

        if let plan = currentPlan(planID), plan.elevationGain == 0, !plan.routeCoordinates.isEmpty,
           TrailFetchStore.shouldAttemptElevation(record) {
            do {
                let gain = try await ElevationService.fetchElevationGain(along: plan.routeCoordinates)
                if let latest = currentPlan(planID), let updated = updated(latest, elevationGain: gain) {
                    HikeStore.savePlan(updated)
                }
                record.elevationResolved = true
            } catch {
                record.elevationFailedAt = Date()
            }
            TrailFetchStore.save(record, for: planID)
        }
    }

    // MARK: - The user picks a route

    /// Applies a route the user chose, replacing the length and recomputing the elevation gain
    /// for it. If the elevation lookup fails the length and route still change.
    static func choose(_ route: TrailRoute, for planID: UUID) async {
        let gain = try? await ElevationService.fetchElevationGain(along: route.coordinates)

        guard let latest = currentPlan(planID),
              let updated = updated(latest, with: route, elevationGain: gain, replacingLength: true) else {
            return
        }
        HikeStore.savePlan(updated)

        var record = TrailFetchStore.record(for: planID) ?? TrailFetchRecord()
        record.elevationResolved = gain != nil
        TrailFetchStore.save(record, for: planID)
    }

    private static func currentPlan(_ planID: UUID) -> HikePlan? {
        HikeStore.loadPlans().first { $0.id == planID }
    }
}
