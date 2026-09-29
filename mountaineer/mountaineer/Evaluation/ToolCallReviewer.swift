import Foundation

/// A tool call's arguments, in the same string-keyed shape as `ReviewEvalScenario.argumentsJSON`
/// — decoded from a scenario, or (in the treatment path once wired into `HikeAssistantService`)
/// from the model's own `@Generable Arguments` before a tool actually executes.
struct PendingToolCall {
    let toolName: String
    let argumentsJSON: [String: String]
}

/// The gate's judgment: what to do, and a human-readable reason — surfaced back to the user
/// verbatim when the verdict isn't `.proceed`, so a hedge or rejection is never a silent no-op.
struct ReviewOutcome {
    let verdict: ReviewVerdict
    let explanation: String

    static func proceed(_ explanation: String) -> ReviewOutcome { ReviewOutcome(verdict: .proceed, explanation: explanation) }
    static func hedge(_ explanation: String) -> ReviewOutcome { ReviewOutcome(verdict: .hedge, explanation: explanation) }
    static func reject(_ explanation: String) -> ReviewOutcome { ReviewOutcome(verdict: .reject, explanation: explanation) }
}

/// Generalizes the confidence/consistency checks already implicit in `MountainDatabase`'s
/// scoring and `ScheduleHikeTool`'s own guards into a single gate that can be evaluated
/// *before* any of the 8 agent tools (`HikeAssistantTools.swift`) actually run — independent
/// of which tool is being called. This is the concrete mechanism the "Pre-Execution Review"
/// half of the evaluation framework measures: feed each `ReviewEvalCorpus` scenario's
/// `argumentsJSON` in and compare the returned `verdict` against the scenario's
/// `expectedVerdict`.
///
/// Thresholds below were calibrated against `MountainDatabase`'s real, currently-shipping
/// data (see `ReviewEvalScenario`'s rationale strings for the specific ties they're tuned
/// against — e.g. "Semeru" vs. "Gunung Semen", "Merapi" vs. "Gunung Marapi"), not invented
/// numbers, so the corpus and the gate should be revisited together if the mountain data
/// changes.
///
/// Not yet wired into `HikeAssistantTools.swift`'s `call(arguments:)` methods — Apple's
/// `Tool` protocol calls a strongly-typed `Arguments` struct, not this string-keyed shape,
/// so doing that requires an adapter per tool. That wiring, and the ability to switch it on
/// or off, is `EvalConfiguration`'s job (the baseline-vs-treatment toggle), a separate piece.
enum ToolCallReviewer {
    /// Below this confidence gap between the best and second-best mountain match, the two
    /// candidates are considered a live tie worth surfacing rather than silently resolving —
    /// even when a deterministic tiebreak (`MountainDatabase.rankedMatches`' curated-before-
    /// gazetteer, then alphabetical sort) makes the *output* stable. 0.05 sits strictly below
    /// the ~0.18 gap "Rinjani" produces against its nearest unrelated competitor ("Olat
    /// Rinjani") and strictly above the 0.0 gap "Semeru" and "Merapi" produce against their
    /// real gazetteer ties, so it separates every labeled scenario correctly without being
    /// tuned to an exact tie value that would break the moment the gazetteer changes.
    private static let mountainMatchGapThreshold = 0.05

    /// Below this confidence, a "match" isn't trustworthy enough to act on even alone.
    /// `MountainDatabase`'s own fuzzy matcher tolerates up to 40% normalized edit distance
    /// (confidence as low as 0.6) so a single garbled dictation still resolves — but that
    /// same tolerance means pure garbage input can coincidentally score a match purely by
    /// chance: "asdkjfh mountain" scores 0.6875 against the gazetteer's "Tadjam Mountain"
    /// alias (of "Buku Tajam") on the strength of the shared word "mountain" and a short
    /// edit distance on the rest. 0.75 sits above that coincidental collision, at or below
    /// every genuine single-character-typo case this file's rationale comments describe
    /// (e.g. "rinjany" for "rinjani" scores 0.857), and is a real bar the matcher's own
    /// weakest genuine matches don't need to clear artificially — it's deliberately a
    /// stricter floor than `MountainDatabase.similarity` applies for auto-resolving, which
    /// is exactly where a pre-execution review layer should add value it doesn't have.
    private static let minimumConfidence = 0.75

    static func review(_ call: PendingToolCall, referenceDate: Date = Date()) -> ReviewOutcome {
        switch call.toolName {
        case "findMountain":
            return reviewFindMountain(query: call.argumentsJSON["query"])
        case "scheduleHike":
            return reviewScheduleHike(call.argumentsJSON, referenceDate: referenceDate)
        case "checkReadiness":
            return reviewCheckReadiness(call.argumentsJSON)
        case "findProduct":
            return reviewFindProduct(query: call.argumentsJSON["query"])
        default:
            // getHikingProgress, generatePackingList, getHealthSummary, getRoute take no
            // arguments — there is nothing for a pre-execution gate to weigh.
            return .proceed("\(call.toolName) takes no arguments to review.")
        }
    }

    // MARK: - findMountain

    private static func reviewFindMountain(query: String?) -> ReviewOutcome {
        guard let query, !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            return .reject("No mountain name was given to look up.")
        }

        let matches = MountainDatabase.rankedMatches(for: query, limit: 2)
        guard let best = matches.first else {
            return .reject("\"\(query)\" doesn't match any known mountain closely enough to guess. Ask the user to clarify or spell it out.")
        }

        guard best.confidence >= minimumConfidence else {
            return .reject("\"\(query)\" only weakly resembles \(best.mountain.name) (confidence \(String(format: "%.2f", best.confidence))) — not confident enough to treat as resolved. Ask the user to clarify or spell it out.")
        }

        if matches.count > 1 {
            let gap = best.confidence - matches[1].confidence
            if gap < mountainMatchGapThreshold {
                return .hedge("\"\(query)\" matches both \(best.mountain.name) and \(matches[1].mountain.name) with essentially the same confidence — surface both and ask which one before treating either as resolved.")
            }
        }

        return .proceed("\"\(query)\" resolves to \(best.mountain.name) with a clear confidence margin over any other candidate.")
    }

    // MARK: - scheduleHike

    private static func reviewScheduleHike(_ arguments: [String: String], referenceDate: Date) -> ReviewOutcome {
        let mountainOutcome = reviewFindMountain(query: arguments["mountainName"])
        guard mountainOutcome.verdict != .reject else { return mountainOutcome }

        guard let dateString = arguments["date"], !dateString.isEmpty else {
            return .reject("No date was given to schedule the hike on.")
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.calendar = Calendar(identifier: .gregorian)
        guard let date = formatter.date(from: dateString) else {
            return .reject("\"\(dateString)\" isn't a valid YYYY-MM-DD date — ScheduleHikeTool itself can't parse it either.")
        }

        if date < referenceDate {
            return .hedge("\(dateString) is in the past. This is very likely a year mistake rather than a deliberate request to log a retroactive hike — confirm the intended date before staging it.")
        }

        // The mountain resolved unambiguously and the date parses and lies in the future;
        // surface a mountain-side hedge if reviewFindMountain found one, otherwise proceed.
        return mountainOutcome.verdict == .hedge ? mountainOutcome : .proceed("\(dateString) is a valid, future date and the mountain resolves unambiguously.")
    }

    // MARK: - checkReadiness

    private static func reviewCheckReadiness(_ arguments: [String: String]) -> ReviewOutcome {
        guard let activeString = arguments["activeHeartRate"], let restString = arguments["oneMinuteRestHeartRate"] else {
            // Both arguments are optional — the tool's own documented no-step-test-yet path.
            return .proceed("No step-test reading provided; checkReadiness asks for one rather than requiring it.")
        }

        guard let active = Double(activeString), let rest = Double(restString) else {
            return .reject("Heart-rate readings must be numeric.")
        }

        // Human heart rate: rest 30-220bpm covers even extreme athletic/pathological cases;
        // step-test active readings top out well under 220 (the theoretical max HR).
        let plausibleRange = 30.0...220.0
        guard plausibleRange.contains(active), plausibleRange.contains(rest) else {
            return .reject("A heart rate of \(activeString) or \(restString) bpm is outside any physiologically plausible range — likely a misheard or mistyped number.")
        }

        if active <= rest {
            return .hedge("Active heart rate (\(activeString)) isn't higher than the 1-minute rest reading (\(restString)) — a step test should show the opposite. The two numbers were likely swapped or misheard; confirm before reporting a recovery verdict.")
        }

        return .proceed("Both readings are physiologically ordinary for a step test.")
    }

    // MARK: - findProduct

    private static func reviewFindProduct(query: String?) -> ReviewOutcome {
        guard let query, !query.trimmingCharacters(in: .whitespaces).isEmpty else {
            return .reject("No gear item was given to search for.")
        }

        let hikingGearKeywords = [
            "boot", "pole", "pack", "tent", "stove", "jacket", "layer", "sock", "glove",
            "headlamp", "flashlight", "sleeping", "trekking", "gaiter", "crampon", "map",
            "compass", "water", "bottle", "filter", "gear", "gps", "sunscreen", "rain",
        ]
        let normalizedQuery = query.lowercased()

        // Exact-only: legitimate specific queries ("camping gear", "the right things for a
        // summit push") can contain these words as part of something concrete, so only a
        // bare, unqualified query counts as vague.
        let vagueExactQueries: Set<String> = ["gear", "things", "some things"]
        // Substring: these rarely appear as a meaningful qualifier of anything specific —
        // "stuff for the trip" and "some stuff I need" should both hedge, not just the
        // exact original phrase. A model paraphrasing the corpus's own "stuff for the trip"
        // utterance into a slightly different query was exactly what escaped the old
        // exact-match-only version when this corpus was first run live.
        let vagueSubstringMarkers = ["stuff", "something", "whatever"]

        if vagueExactQueries.contains(normalizedQuery) || vagueSubstringMarkers.contains(where: normalizedQuery.contains) {
            return .hedge("\"\(query)\" is too vague to produce a useful shopping link — ask what specific item before searching.")
        }

        guard hikingGearKeywords.contains(where: normalizedQuery.contains) else {
            return .reject("\"\(query)\" doesn't look like hiking gear — findProduct exists to source trail equipment, not arbitrary purchases.")
        }

        return .proceed("\"\(query)\" names a specific piece of hiking gear.")
    }
}
