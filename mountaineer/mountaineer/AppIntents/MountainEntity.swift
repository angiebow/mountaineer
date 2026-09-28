import AppIntents
import Foundation

/// Represents a mountain/trail that can be resolved by Siri.
///
/// Wrapping the intent parameter in an `AppEntity` (instead of a bare `String`)
/// lets Siri resolve against a known set of names — including fuzzy matches for
/// mis-transcribed dictation — rather than trusting raw speech-to-text verbatim.
struct MountainEntity: AppEntity, Identifiable {
    let id: String
    let name: String
    let region: String?
    let elevationMeters: Int?
    let latitude: Double?
    let longitude: Double?
    /// The raw text Siri actually resolved this against — nil when there wasn't any (re-resolving
    /// by id, or a `suggestedEntities()` quick pick). `ScheduleHikeIntent` carries this onto the
    /// saved `HikePlan` so the user can see what was heard, not just what it was matched to —
    /// useful for telling a recognition miss from a genuinely wrong-sounding name.
    let heardAs: String?

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mountain"

    var displayRepresentation: DisplayRepresentation {
        if let region {
            return DisplayRepresentation(title: "\(name)", subtitle: "\(region)")
        }
        return DisplayRepresentation(title: "\(name)")
    }

    static let defaultQuery = MountainEntityQuery()

    init(
        id: String,
        name: String,
        region: String?,
        elevationMeters: Int? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        heardAs: String? = nil
    ) {
        self.id = id
        self.name = name
        self.region = region
        self.elevationMeters = elevationMeters
        self.latitude = latitude
        self.longitude = longitude
        self.heardAs = heardAs
    }

    init(_ mountain: KnownMountain, heardAs: String? = nil) {
        self.id = mountain.name
        self.name = mountain.name
        self.region = mountain.region
        self.elevationMeters = mountain.elevationMeters
        self.latitude = mountain.latitude
        self.longitude = mountain.longitude
        self.heardAs = heardAs
    }
}

struct MountainEntityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [MountainEntity] {
        identifiers.map { identifier in
            if let known = MountainDatabase.mountain(named: identifier) {
                return MountainEntity(known)
            }
            return MountainEntity(id: identifier, name: identifier, region: nil)
        }
    }

    /// Called as Siri resolves the spoken/typed name. Matches against the curated list of ~60
    /// well-known peaks worldwide plus a ~13.8k-entry Indonesia-wide gazetteer (tolerating garbled
    /// dictation), then against the user's own past hikes, and only falls back to the raw string
    /// verbatim so a genuinely new or obscure trail never gets blocked.
    ///
    /// With a database this large, returning every plausible candidate would make Siri
    /// ask the user to disambiguate constantly. Instead: when one match is a clear
    /// standout, return just that one — the user still confirms it by name in the
    /// intent's own confirmation dialog before anything is saved. Disambiguation is only
    /// surfaced for genuine near-ties.
    func entities(matching string: String) async throws -> [MountainEntity] {
        var seenNames = Set<String>()
        var results: [MountainEntity] = []

        let ranked = MountainDatabase.rankedMatches(for: string, limit: 5)
        if let best = ranked.first {
            let runnerUpConfidence = ranked.dropFirst().first?.confidence ?? 0
            let isClearWinner = best.confidence >= 0.85 && (best.confidence - runnerUpConfidence) >= 0.15

            let candidates = isClearWinner ? [best] : ranked
            for scored in candidates where seenNames.insert(scored.mountain.name).inserted {
                results.append(MountainEntity(scored.mountain, heardAs: string))
            }
        }

        let pastPlans = HikeStore.loadPlans().filter { !$0.name.isEmpty }
        for pastPlan in pastPlans where MountainDatabase.isCloseMatch(pastPlan.name, to: string) {
            if seenNames.insert(pastPlan.name).inserted {
                // Carry forward the height/coordinates already saved on that past hike, so
                // rescheduling a known mountain doesn't lose the details it had before.
                results.append(MountainEntity(
                    id: pastPlan.name,
                    name: pastPlan.name,
                    region: "From your hikes",
                    elevationMeters: pastPlan.heightMeters > 0 ? pastPlan.heightMeters : nil,
                    latitude: pastPlan.latitude,
                    longitude: pastPlan.longitude,
                    heardAs: string
                ))
            }
        }

        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if results.isEmpty, !trimmed.isEmpty {
            results.append(MountainEntity(id: trimmed, name: trimmed, region: nil, heardAs: string))
        }

        return results
    }

    func suggestedEntities() async throws -> [MountainEntity] {
        MountainDatabase.popular.map { MountainEntity($0) }
    }
}
