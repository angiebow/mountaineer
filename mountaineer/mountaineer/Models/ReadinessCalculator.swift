import Foundation

/// Hiking-readiness formulas drawn from established backpacking/sports-science sources:
/// the Shenandoah/SoCalHiker difficulty rating, the Paul Petzoldt (NOLS) Energy Miles
/// formula, Naismith's Rule for trail time, and a standard heart-rate-recovery field
/// test. None of these are original research — they're widely published estimates, so
/// treat their outputs as guidance, not certainty.
enum ReadinessCalculator {
    // MARK: - Trail difficulty (SoCalHiker-style rating + Petzoldt Energy Miles)

    struct DifficultyResult {
        let rating: Double
        let energyMiles: Double
        let label: String
    }

    /// - Parameters:
    ///   - distanceKilometers: one-way or round-trip trail length, whatever the plan stores.
    ///   - elevationGainMeters: total elevation gain for the route.
    static func difficulty(distanceKilometers: Double, elevationGainMeters: Int) -> DifficultyResult? {
        guard distanceKilometers > 0, elevationGainMeters > 0 else { return nil }

        let distanceMiles = distanceKilometers * 0.621371
        let elevationGainFeet = Double(elevationGainMeters) * 3.28084

        let rating = (2 * distanceMiles * elevationGainFeet).squareRoot()
        let energyMiles = distanceMiles + (elevationGainFeet / 500)

        return DifficultyResult(rating: rating, energyMiles: energyMiles, label: label(forRating: rating))
    }

    /// What the Readiness tab's Difficulty tile shows: the calculated label and score, or what's
    /// still missing. Uses the same calculation (and score formatting) as the Trail Difficulty card
    /// below it, so the two can't disagree the way the tile and the card did when the tile showed a
    /// stored text field that was "To be assessed" for every hike created in the app.
    static func difficultySummary(distanceKilometers: Double, elevationGainMeters: Int) -> (label: String, detail: String) {
        if let result = difficulty(distanceKilometers: distanceKilometers, elevationGainMeters: elevationGainMeters) {
            return (result.label, "score \(String(format: "%.0f", result.rating))")
        }

        switch (distanceKilometers > 0, elevationGainMeters > 0) {
        case (false, false): return ("--", "add length & gain")
        case (false, true): return ("--", "add trail length")
        default: return ("--", "add elevation gain")
        }
    }

    private static func label(forRating rating: Double) -> String {
        switch rating {
        case ..<50: return "Easiest"
        case 50..<100: return "Moderate"
        case 100..<150: return "Moderately Strenuous"
        case 150..<200: return "Strenuous"
        default: return "Very Strenuous"
        }
    }

    // MARK: - Cardio recovery (Hiking Step Test / Heart Rate Recovery)

    enum RecoveryVerdict: String {
        case ready = "Ready"
        case borderline = "Borderline"
        case notReady = "Not Ready"
    }

    /// - Parameters:
    ///   - activeHeartRate: heart rate (bpm) measured immediately after the 15-minute step test.
    ///   - oneMinuteRestHeartRate: heart rate (bpm) measured exactly 1 minute later.
    static func heartRateRecovery(activeHeartRate: Double, oneMinuteRestHeartRate: Double) -> (hrr: Double, verdict: RecoveryVerdict) {
        let hrr = activeHeartRate - oneMinuteRestHeartRate
        return (hrr, recoveryVerdict(forHRR: hrr))
    }

    /// The same bands `heartRateRecovery` uses, exposed on their own so a heart-rate-recovery
    /// value Apple Watch already computed (`HKQuantityTypeIdentifier.heartRateRecoveryOneMinute`
    /// — the drop in bpm one minute after a workout, the same quantity this test measures by
    /// hand) can be read straight into the same verdict without re-deriving it from a separate
    /// active/rest pair.
    static func recoveryVerdict(forHRR hrr: Double) -> RecoveryVerdict {
        if hrr > 30 {
            return .ready
        } else if hrr < 20 {
            return .notReady
        } else {
            return .borderline
        }
    }

    // MARK: - Endurance (Naismith's Rule time-to-fatigue check)

    /// Baseline trail duration per Naismith's Rule: allow 1 hour per 3 miles, plus 1
    /// hour per 2000 feet of elevation gain.
    static func naismithHours(distanceKilometers: Double, elevationGainMeters: Int) -> Double? {
        guard distanceKilometers > 0, elevationGainMeters > 0 else { return nil }

        let distanceMiles = distanceKilometers * 0.621371
        let elevationGainFeet = Double(elevationGainMeters) * 3.28084

        return (distanceMiles / 3) + (elevationGainFeet / 2000)
    }
}
