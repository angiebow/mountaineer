import Foundation

struct KnownMountain {
    let name: String
    let region: String
    let aliases: [String]
    /// Summit elevation above sea level, in meters, when known.
    let elevationMeters: Int?
    /// Summit coordinates, when known — used for offline navigation.
    let latitude: Double?
    let longitude: Double?

    init(
        name: String,
        region: String,
        aliases: [String],
        elevationMeters: Int? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) {
        self.name = name
        self.region = region
        self.aliases = aliases
        self.elevationMeters = elevationMeters
        self.latitude = latitude
        self.longitude = longitude
    }
}

enum MountainDatabase {
    static let all: [KnownMountain] = [
        // Indonesia — most frequently hiked
        KnownMountain(name: "Mount Rinjani", region: "Lombok, Indonesia", aliases: ["Rinjani", "Gunung Rinjani"], elevationMeters: 3726, latitude: -8.4109, longitude: 116.4575),
        KnownMountain(name: "Mount Semeru", region: "East Java, Indonesia", aliases: ["Semeru", "Gunung Semeru", "Mahameru"], elevationMeters: 3676, latitude: -8.1077, longitude: 112.9224),
        KnownMountain(name: "Mount Merbabu", region: "Central Java, Indonesia", aliases: ["Merbabu", "Gunung Merbabu"], elevationMeters: 3145, latitude: -7.4548, longitude: 110.4404),
        KnownMountain(name: "Mount Merapi", region: "Central Java, Indonesia", aliases: ["Merapi", "Gunung Merapi"], elevationMeters: 2930, latitude: -7.5407, longitude: 110.4457),
        KnownMountain(name: "Mount Prau", region: "Central Java, Indonesia", aliases: ["Prau", "Gunung Prau", "Prahu"], elevationMeters: 2565, latitude: -7.2078, longitude: 109.9222),
        KnownMountain(name: "Mount Sindoro", region: "Central Java, Indonesia", aliases: ["Sindoro", "Gunung Sindoro", "Sundoro"], elevationMeters: 3153, latitude: -7.3006, longitude: 109.9927),
        KnownMountain(name: "Mount Sumbing", region: "Central Java, Indonesia", aliases: ["Sumbing", "Gunung Sumbing"], elevationMeters: 3371, latitude: -7.3844, longitude: 110.0725),
        KnownMountain(name: "Mount Slamet", region: "Central Java, Indonesia", aliases: ["Slamet", "Gunung Slamet"], elevationMeters: 3428, latitude: -7.2425, longitude: 109.2085),
        KnownMountain(name: "Mount Ciremai", region: "West Java, Indonesia", aliases: ["Ciremai", "Gunung Ciremai", "Cereme"], elevationMeters: 3078, latitude: -6.8917, longitude: 108.4022),
        KnownMountain(name: "Mount Gede", region: "West Java, Indonesia", aliases: ["Gede", "Gunung Gede"], elevationMeters: 2958, latitude: -6.7897, longitude: 106.9861),
        KnownMountain(name: "Mount Pangrango", region: "West Java, Indonesia", aliases: ["Pangrango", "Gunung Pangrango"], elevationMeters: 3019, latitude: -6.7742, longitude: 106.9761),
        KnownMountain(name: "Mount Papandayan", region: "West Java, Indonesia", aliases: ["Papandayan", "Gunung Papandayan"], elevationMeters: 2665, latitude: -7.3197, longitude: 107.7314),
        KnownMountain(name: "Mount Guntur", region: "West Java, Indonesia", aliases: ["Guntur", "Gunung Guntur"], elevationMeters: 2249, latitude: -7.1428, longitude: 107.8386),
        KnownMountain(name: "Mount Salak", region: "West Java, Indonesia", aliases: ["Salak", "Gunung Salak"], elevationMeters: 2211, latitude: -6.7195, longitude: 106.7301),
        KnownMountain(name: "Mount Lawu", region: "Central/East Java, Indonesia", aliases: ["Lawu", "Gunung Lawu"], elevationMeters: 3265, latitude: -7.6250, longitude: 111.1922),
        KnownMountain(name: "Mount Andong", region: "Central Java, Indonesia", aliases: ["Andong", "Gunung Andong"], elevationMeters: 1726, latitude: -7.3887, longitude: 110.3716),
        KnownMountain(name: "Mount Ungaran", region: "Central Java, Indonesia", aliases: ["Ungaran", "Gunung Ungaran"], elevationMeters: 2050, latitude: -7.1856, longitude: 110.3411),
        KnownMountain(name: "Ijen Crater", region: "East Java, Indonesia", aliases: ["Ijen", "Kawah Ijen", "Mount Ijen"], elevationMeters: 2799, latitude: -8.0581, longitude: 114.2420),
        KnownMountain(name: "Mount Bromo", region: "East Java, Indonesia", aliases: ["Bromo", "Gunung Bromo"], elevationMeters: 2329, latitude: -7.9425, longitude: 112.9530),
        KnownMountain(name: "Mount Batur", region: "Bali, Indonesia", aliases: ["Batur", "Gunung Batur"], elevationMeters: 1717, latitude: -8.2422, longitude: 115.3752),
        KnownMountain(name: "Mount Agung", region: "Bali, Indonesia", aliases: ["Agung", "Gunung Agung"], elevationMeters: 3031, latitude: -8.3427, longitude: 115.5081),
        KnownMountain(name: "Mount Kerinci", region: "Sumatra, Indonesia", aliases: ["Kerinci", "Gunung Kerinci"], elevationMeters: 3805, latitude: -1.6975, longitude: 101.2642),
        KnownMountain(name: "Mount Kelud", region: "East Java, Indonesia", aliases: ["Kelud", "Kelut", "Gunung Kelud"], elevationMeters: 1731, latitude: -7.9306, longitude: 112.3083),
        KnownMountain(name: "Mount Latimojong", region: "South Sulawesi, Indonesia", aliases: ["Latimojong", "Rantemario"], elevationMeters: 3478, latitude: -3.3833, longitude: 119.9333),
        KnownMountain(name: "Mount Binaiya", region: "Seram, Indonesia", aliases: ["Binaiya", "Gunung Binaiya"], elevationMeters: 3027, latitude: -3.1732, longitude: 129.4545),
        KnownMountain(name: "Kelimutu", region: "Flores, Indonesia", aliases: ["Kelimutu", "Mount Kelimutu"], elevationMeters: 1639, latitude: -8.7583, longitude: 121.8181),
        KnownMountain(name: "Mount Sibayak", region: "North Sumatra, Indonesia", aliases: ["Sibayak", "Gunung Sibayak"], elevationMeters: 2212, latitude: 3.2394, longitude: 98.5048),
        KnownMountain(name: "Mount Sinabung", region: "North Sumatra, Indonesia", aliases: ["Sinabung", "Gunung Sinabung"], elevationMeters: 2460, latitude: 3.1700, longitude: 98.3927),

        // Southeast Asia
        KnownMountain(name: "Mount Kinabalu", region: "Sabah, Malaysia", aliases: ["Kinabalu"], elevationMeters: 4095, latitude: 6.0754, longitude: 116.5584),
        KnownMountain(name: "Mount Fansipan", region: "Sapa, Vietnam", aliases: ["Fansipan", "Fan Si Pan"], elevationMeters: 3147, latitude: 22.3033, longitude: 103.7750),
        KnownMountain(name: "Mount Pulag", region: "Luzon, Philippines", aliases: ["Pulag"], elevationMeters: 2922, latitude: 16.5989, longitude: 120.8994),
        KnownMountain(name: "Mount Apo", region: "Mindanao, Philippines", aliases: ["Apo"], elevationMeters: 2954, latitude: 6.9875, longitude: 125.2725),
        KnownMountain(name: "Doi Inthanon", region: "Chiang Mai, Thailand", aliases: ["Inthanon"], elevationMeters: 2565, latitude: 18.5883, longitude: 98.4867),

        // East Asia
        KnownMountain(name: "Mount Fuji", region: "Honshu, Japan", aliases: ["Fuji", "Fujisan"], elevationMeters: 3776, latitude: 35.3606, longitude: 138.7274),
        KnownMountain(name: "Mount Yotei", region: "Hokkaido, Japan", aliases: ["Yotei"], elevationMeters: 1898, latitude: 42.8333, longitude: 140.8117),
        KnownMountain(name: "Halla Mountain", region: "Jeju, South Korea", aliases: ["Hallasan", "Halla"], elevationMeters: 1947, latitude: 33.3617, longitude: 126.5292),
        KnownMountain(name: "Huangshan", region: "Anhui, China", aliases: ["Yellow Mountain"], elevationMeters: 1864, latitude: 30.1319, longitude: 118.1667),
        KnownMountain(name: "Yushan", region: "Taiwan", aliases: ["Jade Mountain"], elevationMeters: 3952, latitude: 23.4708, longitude: 120.9575),

        // South Asia / Himalayas
        KnownMountain(name: "Mount Everest", region: "Nepal / Tibet", aliases: ["Everest", "Sagarmatha", "Chomolungma"], elevationMeters: 8849, latitude: 27.9881, longitude: 86.9250),
        KnownMountain(name: "Annapurna", region: "Nepal", aliases: ["Annapurna Base Camp"], elevationMeters: 8091, latitude: 28.5961, longitude: 83.8203),
        KnownMountain(name: "Kangchenjunga", region: "Nepal / India", aliases: [], elevationMeters: 8586, latitude: 27.7025, longitude: 88.1475),
        KnownMountain(name: "Nanda Devi", region: "Uttarakhand, India", aliases: [], elevationMeters: 7816, latitude: 30.3761, longitude: 79.9701),

        // North America
        KnownMountain(name: "Denali", region: "Alaska, USA", aliases: ["Mount McKinley"], elevationMeters: 6190, latitude: 63.0692, longitude: -151.0070),
        KnownMountain(name: "Mount Rainier", region: "Washington, USA", aliases: ["Rainier"], elevationMeters: 4392, latitude: 46.8523, longitude: -121.7603),
        KnownMountain(name: "Mount Whitney", region: "California, USA", aliases: ["Whitney"], elevationMeters: 4421, latitude: 36.5786, longitude: -118.2923),
        KnownMountain(name: "Mount Hood", region: "Oregon, USA", aliases: ["Hood"], elevationMeters: 3429, latitude: 45.3736, longitude: -121.6960),
        KnownMountain(name: "Half Dome", region: "Yosemite, California, USA", aliases: [], elevationMeters: 2694, latitude: 37.7459, longitude: -119.5332),
        KnownMountain(name: "Longs Peak", region: "Colorado, USA", aliases: ["Longs"], elevationMeters: 4346, latitude: 40.2549, longitude: -105.6151),
        KnownMountain(name: "Mount Elbert", region: "Colorado, USA", aliases: ["Elbert"], elevationMeters: 4401, latitude: 39.1178, longitude: -106.4454),
        KnownMountain(name: "Mount Washington", region: "New Hampshire, USA", aliases: [], elevationMeters: 1917, latitude: 44.2706, longitude: -71.3033),
        KnownMountain(name: "Mount Katahdin", region: "Maine, USA", aliases: ["Katahdin"], elevationMeters: 1606, latitude: 45.9044, longitude: -68.9214),
        KnownMountain(name: "Grand Teton", region: "Wyoming, USA", aliases: ["Teton"], elevationMeters: 4199, latitude: 43.7410, longitude: -110.8024),

        // South America / Africa / Oceania / Europe
        KnownMountain(name: "Aconcagua", region: "Mendoza, Argentina", aliases: [], elevationMeters: 6961, latitude: -32.6532, longitude: -70.0109),
        KnownMountain(name: "Mount Kilimanjaro", region: "Tanzania", aliases: ["Kilimanjaro"], elevationMeters: 5895, latitude: -3.0674, longitude: 37.3556),
        KnownMountain(name: "Mount Kenya", region: "Kenya", aliases: [], elevationMeters: 5199, latitude: -0.1521, longitude: 37.3084),
        KnownMountain(name: "Table Mountain", region: "Cape Town, South Africa", aliases: [], elevationMeters: 1085, latitude: -33.9628, longitude: 18.4098),
        KnownMountain(name: "Mont Blanc", region: "France / Italy", aliases: ["Monte Bianco"], elevationMeters: 4808, latitude: 45.8326, longitude: 6.8652),
        KnownMountain(name: "Matterhorn", region: "Switzerland / Italy", aliases: [], elevationMeters: 4478, latitude: 45.9763, longitude: 7.6586),
        KnownMountain(name: "Mount Kosciuszko", region: "New South Wales, Australia", aliases: ["Kosciuszko"], elevationMeters: 2228, latitude: -36.4559, longitude: 148.2633),
        KnownMountain(name: "Aoraki Mount Cook", region: "South Island, New Zealand", aliases: ["Mount Cook", "Aoraki"], elevationMeters: 3724, latitude: -43.5950, longitude: 170.1418)
    ]

    /// A gazetteer of ~13.8k named Indonesian peaks/volcanoes at least 500m in elevation,
    /// sourced offline from GeoNames (feature codes MT/PK/VLC — mountain, peak, volcano),
    /// which aggregates official national mapping-agency data. Supplements the hand-curated
    /// list above with much broader Indonesia-wide coverage, including real elevation,
    /// coordinates, and up to five alternate names/historical spellings per peak where
    /// GeoNames has them (e.g. "Goenoeng Rintjani" for Rinjani) — bundled as a flat text
    /// resource so matching and navigation both work fully offline.
    ///
    /// Scoped to Indonesia for now rather than worldwide: GeoNames has ~360k named peaks
    /// globally, which is too large to bundle and search quickly on-device. Indonesia alone
    /// is a manageable size at a low elevation cutoff and covers the market that matters
    /// most right now. Revisit widening this (with a higher elevation floor to keep the
    /// dataset bounded) if broader coverage is needed later.
    private static let worldwide: [KnownMountain] = {
        guard let url = Bundle.main.url(forResource: "world_mountains", withExtension: "txt"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return []
        }

        let curatedNames = Set(all.flatMap { [$0.name] + $0.aliases }.map(normalize))

        var result: [KnownMountain] = []
        result.reserveCapacity(65_000)

        for line in contents.split(separator: "\n") {
            let parts = line.split(separator: "|", omittingEmptySubsequences: false)
            guard parts.count >= 5, !parts[0].isEmpty else { continue }
            let name = String(parts[0])

            // Skip anything already represented (with richer aliases) in the curated list.
            guard !curatedNames.contains(normalize(name)) else { continue }

            let region = String(parts[1])
            let elevation = Int(parts[2])
            let latitude = Double(parts[3])
            let longitude = Double(parts[4])
            let aliases: [String] = parts.count >= 6 && !parts[5].isEmpty
                ? parts[5].split(separator: ";").map(String.init)
                : []

            result.append(KnownMountain(
                name: name,
                region: region,
                aliases: aliases,
                elevationMeters: elevation,
                latitude: latitude,
                longitude: longitude
            ))
        }

        return result
    }()

    /// Curated entries first, then the worldwide gazetteer — used for both matching and
    /// resolving a previously matched name back to its full record.
    private static let combined: [KnownMountain] = all + worldwide

    /// Exact `.name`s of the hand-curated entries — used to break a scoring tie in favor of the
    /// verified list over the auto-generated gazetteer. GeoNames' alternate-names data is noisy
    /// enough that this happens for real: "Gunung Semen", an unrelated 2945m peak, lists "Gunung
    /// Semeru" as one of its own aliases, so a query for "Semeru" scores an exact 1.0 against both
    /// it and the real, curated Mount Semeru. Without a deterministic tiebreak, which one
    /// `rankedMatches` returned depended on `Dictionary`'s per-process hash-seed iteration order —
    /// correct about half the time, silently wrong the other half.
    private static let curatedMountainNames = Set(all.map(\.name))

    private static let nameToMountain: [String: KnownMountain] = Dictionary(
        combined.map { ($0.name, $0) },
        uniquingKeysWith: { first, _ in first }
    )

    /// All candidate strings (canonical name + aliases) mapped back to their canonical entry.
    private static let lookup: [(searchable: String, mountain: KnownMountain)] = {
        combined.flatMap { mountain in
            ([mountain.name] + mountain.aliases).map { (searchable: normalize($0), mountain: mountain) }
        }
    }()

    /// Shown by Siri when it asks "which mountain?" with no name to go on at all — there's
    /// nothing said yet to match against, so unlike `entities(matching:)` this can't be
    /// query-dependent; it's a fixed, hand-picked spread instead of `all.prefix(8)`, which was
    /// every quick-pick option being Central Java (the curated list's first entries happen to
    /// cluster there), reading as a much narrower database than the one behind it actually is.
    static let popularNames = [
        "Mount Rinjani", "Mount Semeru", "Mount Kerinci", "Mount Kinabalu",
        "Mount Fuji", "Mount Everest", "Mount Kilimanjaro", "Aoraki Mount Cook"
    ]

    static var popular: [KnownMountain] {
        popularNames.compactMap { name in all.first { $0.name == name } }
    }

    static func mountain(named name: String) -> KnownMountain? {
        let target = normalize(name)
        return lookup.first { $0.searchable == target }?.mountain
    }

    struct ScoredMountain {
        let mountain: KnownMountain
        let confidence: Double
    }

    /// Ranks known mountains (curated + worldwide) by closeness to a (possibly
    /// mis-transcribed) query string. Combines substring containment with edit-distance
    /// tolerance so near-miss dictation like "goenoeng rinjani" or "mount rinjany" still
    /// resolves to the right peak.
    ///
    /// Sorted deterministically — by score, then curated-before-gazetteer, then name — rather
    /// than just by score: a `Dictionary`'s iteration order isn't stable across process launches,
    /// so without an explicit tiebreak, two candidates scoring exactly the same could come back in
    /// either order from one run to the next. See `curatedMountainNames`' comment for a real case.
    static func rankedMatches(for query: String, limit: Int = 8) -> [ScoredMountain] {
        let normalizedQuery = normalize(query)
        guard !normalizedQuery.isEmpty else { return [] }

        var bestScoreByName: [String: Double] = [:]

        for entry in lookup {
            guard let score = similarity(entry.searchable, normalizedQuery) else { continue }
            let existing = bestScoreByName[entry.mountain.name] ?? 0
            if score > existing {
                bestScoreByName[entry.mountain.name] = score
            }
        }

        return bestScoreByName
            .sorted { lhs, rhs in
                if lhs.value != rhs.value { return lhs.value > rhs.value }
                let lhsCurated = curatedMountainNames.contains(lhs.key)
                let rhsCurated = curatedMountainNames.contains(rhs.key)
                if lhsCurated != rhsCurated { return lhsCurated }
                return lhs.key < rhs.key
            }
            .prefix(limit)
            .compactMap { name, score in nameToMountain[name].map { ScoredMountain(mountain: $0, confidence: score) } }
    }

    static func fuzzyMatches(for query: String, limit: Int = 8) -> [KnownMountain] {
        rankedMatches(for: query, limit: limit).map(\.mountain)
    }

    /// The single best-guess mountain for a spoken/typed query, if any candidate is close
    /// enough to be worth confirming with the user.
    static func bestMatch(for query: String) -> ScoredMountain? {
        rankedMatches(for: query, limit: 1).first
    }

    /// A permissive check used to decide whether a user's own past trail name
    /// is worth surfacing as a match for a spoken query.
    static func isCloseMatch(_ candidate: String, to query: String) -> Bool {
        similarity(normalize(candidate), normalize(query)) != nil
    }

    // MARK: - Matching internals

    /// Leading connector words Siri's phrase slots can hand back attached to the mountain name
    /// instead of cleanly isolated — e.g. "to Semeru" for the `"...to \(\.$mountain)"` phrase in
    /// `MountaineerShortcuts`, or "up Semeru" for the "...up \(\.$mountain)" one. Left in, "to
    /// semeru" only matches "semeru" as a substring (score ≈0.83), not the exact match it really
    /// is (1.0) — enough to fall under the confidence bar `MountainEntityQuery` uses to resolve
    /// without asking the user to pick from a list, which is exactly the "always shows a
    /// disambiguation list" symptom this was written to fix.
    private static let leadingConnectors = ["to ", "up ", "toward ", "towards "]

    private static func normalize(_ string: String) -> String {
        let folded = string.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()

        var withoutConnector = folded
        for connector in leadingConnectors where withoutConnector.hasPrefix(connector) {
            withoutConnector = String(withoutConnector.dropFirst(connector.count))
            break
        }

        let stripped = withoutConnector
            .replacingOccurrences(of: "gunung ", with: "")
            .replacingOccurrences(of: "mount ", with: "")
            .replacingOccurrences(of: "mt. ", with: "")
            .replacingOccurrences(of: "mt ", with: "")
        let allowed = stripped.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }
        return String(String.UnicodeScalarView(allowed)).trimmingCharacters(in: .whitespaces)
    }

    /// Returns a 0...1 similarity score, or nil if the strings are too dissimilar to consider a match.
    private static func similarity(_ a: String, _ b: String) -> Double? {
        if a == b { return 1.0 }

        let longestLength = max(a.count, b.count)
        guard longestLength > 0 else { return nil }

        let shortestLength = min(a.count, b.count)
        // A short fragment (e.g. "e") turning up inside an unrelated long name is noise,
        // not a match — with a ~25k-entry worldwide database there are enough odd short
        // names that an unguarded containment check would routinely outscore genuine
        // near-misses. Require the shorter string to carry real signal: at least 4
        // characters and at least half the length of the longer one.
        if (a.contains(b) || b.contains(a)), shortestLength >= 4, Double(shortestLength) / Double(longestLength) >= 0.5 {
            return 0.7 + 0.2 * (Double(shortestLength) / Double(longestLength))
        }

        // Edit distance can never be smaller than the length difference, so this is a cheap
        // reject before running full Levenshtein — matters with a ~25k-entry lookup table.
        guard Double(abs(a.count - b.count)) / Double(longestLength) <= 0.4 else { return nil }

        let distance = levenshteinDistance(a, b)
        let normalizedDistance = Double(distance) / Double(longestLength)
        // Tolerate roughly one garbled character per three or four correct ones —
        // enough slack for dictation mangling short proper nouns, not so much
        // that unrelated names start matching.
        guard normalizedDistance <= 0.4 else { return nil }

        return 1.0 - normalizedDistance
    }

    private static func levenshteinDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a)
        let b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }

        var distances = Array(0...b.count)

        for i in 1...a.count {
            var previousDiagonal = distances[0]
            distances[0] = i
            for j in 1...b.count {
                let temp = distances[j]
                distances[j] = a[i - 1] == b[j - 1]
                    ? previousDiagonal
                    : min(distances[j], distances[j - 1], previousDiagonal) + 1
                previousDiagonal = temp
            }
        }

        return distances[b.count]
    }
}
