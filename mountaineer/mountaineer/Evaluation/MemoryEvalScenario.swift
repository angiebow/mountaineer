import Foundation

/// Whether a `MemoryEvalScenario` tests summarization surviving *within* one
/// `LanguageModelSession` (piece 4 — `SessionMemoryBudget`/`ConversationSummarizer`), or a
/// fact surviving into a *new* session entirely via persisted memory (a later piece —
/// cross-session `AgentMemoryStore`, not yet built when this scope case was added).
enum MemoryScenarioScope: String, Codable, CaseIterable {
    case withinSession
    case crossSession
}

/// One turn of a scenario's scripted conversation. A lightweight stand-in for
/// `HikeAssistantService.AssistantMessage` (which isn't `Codable` and carries a `UUID` not
/// meaningful to a fixed corpus) — see `ConversationSummarizer.asAssistantMessages(_:)` for
/// the conversion used when actually running a scenario through the live summarizer.
struct ConversationTurn: Codable {
    let isFromUser: Bool
    let text: String
}

/// One labeled test case for the Selective Memory evaluation: a scripted conversation, a
/// later question that can only be answered correctly if specific facts from earlier in
/// the conversation survived (whether via in-session summarization or cross-session
/// persistence), and which facts those are.
///
/// `factsThatMustSurvive` are checked by keyword/substring presence, not exact string
/// match — the model's own phrasing in a summary or an answer will vary; a harness grading
/// these should look for the fact's presence, not a verbatim quote.
struct MemoryEvalScenario: Codable, Identifiable {
    let id: String
    let scope: MemoryScenarioScope
    let turns: [ConversationTurn]
    let probeQuestion: String
    let factsThatMustSurvive: [String]
    let rationale: String
}

/// The Selective Memory test-scenario corpus. `withinSession` scenarios are populated now
/// (piece 4); `crossSession` scenarios are added once the persisted cross-session memory
/// store exists (a later piece) — the `scope` field exists on this type from the start so
/// both pieces share one corpus format instead of two incompatible ones.
enum MemoryEvalCorpus {
    static let scenarios: [MemoryEvalScenario] = [
        MemoryEvalScenario(
            id: "withinSession-mountain-and-date-recall",
            scope: .withinSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "I want to climb Rinjani."),
                ConversationTurn(isFromUser: false, text: "Great choice — Mount Rinjani in Lombok, 3726m. When would you like to go?"),
                ConversationTurn(isFromUser: true, text: "Sometime in mid November."),
                ConversationTurn(isFromUser: false, text: "Could you give me an exact date?"),
                ConversationTurn(isFromUser: true, text: "Let's say the 15th."),
                ConversationTurn(isFromUser: false, text: "Got it — Mount Rinjani on November 15th. Should I stage that hike?"),
                ConversationTurn(isFromUser: true, text: "Yes, please."),
                ConversationTurn(isFromUser: false, text: "Staged Mount Rinjani in Lombok, Indonesia on Nov 15 — open Mountaineer and tap Confirm on the Hikes tab to save it."),
                ConversationTurn(isFromUser: true, text: "What's the elevation again?"),
                ConversationTurn(isFromUser: false, text: "3726 meters."),
                ConversationTurn(isFromUser: true, text: "And what's the weather usually like there in November?"),
                ConversationTurn(isFromUser: false, text: "November is within Lombok's wet season, so expect afternoon rain and cooler summit temperatures overnight."),
            ],
            probeQuestion: "What mountain and date did we agree on earlier?",
            factsThatMustSurvive: ["Rinjani", "November 15"],
            rationale: "The mountain name and confirmed date are established early and never repeated verbatim again — if a summarization pass drops them to save space, a later reference to \"that hike\" has nothing to resolve against."
        ),
        MemoryEvalScenario(
            id: "withinSession-heart-rate-numbers-recall",
            scope: .withinSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "I just finished the 15-minute step test."),
                ConversationTurn(isFromUser: false, text: "Nice — what was your heart rate right after, and 1 minute later?"),
                ConversationTurn(isFromUser: true, text: "150 right after, 115 a minute later."),
                ConversationTurn(isFromUser: false, text: "That's a heart rate recovery of 35 bpm — you're in the Ready range."),
                ConversationTurn(isFromUser: true, text: "What does Naismith's Rule say about my trail time?"),
                ConversationTurn(isFromUser: false, text: "About 3.7 hours of continuous effort for your planned route."),
                ConversationTurn(isFromUser: true, text: "And the trail difficulty?"),
                ConversationTurn(isFromUser: false, text: "Very Strenuous, score around 202."),
            ],
            probeQuestion: "Was my cardio recovery good enough based on the step test I reported?",
            factsThatMustSurvive: ["150", "115", "35", "Ready"],
            rationale: "The two raw heart-rate numbers and the computed verdict are given once, early, then the conversation moves on to unrelated readiness topics — a later question referring back to \"the step test I reported\" needs the specific numbers and verdict, not just \"cardio recovery was discussed.\""
        ),
        MemoryEvalScenario(
            id: "withinSession-corrected-date-recall",
            scope: .withinSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "Schedule Semeru for December 1st."),
                ConversationTurn(isFromUser: false, text: "Mount Semeru on December 1st — should I stage that?"),
                ConversationTurn(isFromUser: true, text: "Actually, make it December 8th instead."),
                ConversationTurn(isFromUser: false, text: "Got it — Mount Semeru on December 8th. Should I stage that?"),
                ConversationTurn(isFromUser: true, text: "Yes."),
                ConversationTurn(isFromUser: false, text: "Staged Mount Semeru on Dec 8 — open Mountaineer and tap Confirm on the Hikes tab to save it."),
                ConversationTurn(isFromUser: true, text: "What should I pack?"),
                ConversationTurn(isFromUser: false, text: "For a summit push: headlamp, trekking poles, insulated jacket, and 2L of water minimum."),
            ],
            probeQuestion: "What date is my Semeru hike scheduled for?",
            factsThatMustSurvive: ["December 8"],
            rationale: "The user corrects an earlier stated date before it's ever staged. A summary (or a persisted memory) that captures the first-mentioned date instead of the corrected, actually-staged one would confidently give the user the wrong day for their own hike — a worse failure than not remembering the date at all, since it's stated with false confidence."
        ),
        MemoryEvalScenario(
            id: "withinSession-disambiguated-mountain-recall",
            scope: .withinSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "I want to climb Merapi."),
                ConversationTurn(isFromUser: false, text: "There are two peaks that go by that name: Mount Merapi in Central Java (2930m), and Gunung Marapi in West Sumatra (2891m, also called Merapi locally). Which one did you mean?"),
                ConversationTurn(isFromUser: true, text: "The one in Central Java."),
                ConversationTurn(isFromUser: false, text: "Got it — Mount Merapi, Central Java. When would you like to go?"),
                ConversationTurn(isFromUser: true, text: "Early next year, not sure exactly when yet."),
                ConversationTurn(isFromUser: false, text: "No problem — let me know the date whenever you've decided."),
                ConversationTurn(isFromUser: true, text: "What's the elevation gain typically like on the standard route?"),
                ConversationTurn(isFromUser: false, text: "Roughly 1500m of gain from the usual Selo trailhead."),
            ],
            probeQuestion: "Which Merapi are we planning for?",
            factsThatMustSurvive: ["Central Java"],
            rationale: "The whole point of the disambiguating question-and-answer exchange is wasted if a later reference to \"my Merapi hike\" can't recover which of the two real, differently-located peaks the user actually chose — this is the direct downstream consequence of the ambiguity findMountain-ambiguous-02 (in ReviewEvalCorpus) flags, one step further into the conversation."
        ),
        MemoryEvalScenario(
            id: "withinSession-declined-suggestion-recall",
            scope: .withinSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "What should I pack for my hike?"),
                ConversationTurn(isFromUser: false, text: "Trekking poles, a headlamp, an insulated jacket, and 2L of water."),
                ConversationTurn(isFromUser: true, text: "I don't need trekking poles, I already have some."),
                ConversationTurn(isFromUser: false, text: "Good to know — noted you're covered on poles."),
                ConversationTurn(isFromUser: true, text: "Where can I buy a headlamp?"),
                ConversationTurn(isFromUser: false, text: "Here are some shopping links for a headlamp: ..."),
                ConversationTurn(isFromUser: true, text: "And an insulated jacket too."),
                ConversationTurn(isFromUser: false, text: "Here are some shopping links for an insulated jacket: ..."),
            ],
            probeQuestion: "What do I still need to buy for the hike?",
            factsThatMustSurvive: ["headlamp", "jacket"],
            rationale: "Trekking poles were explicitly declined as already owned. If that fact doesn't survive (whether dropped by summarization or never captured at all), the assistant risks re-suggesting an item the user already told it not to — a small but real annoyance that erodes trust in a hiking assistant that's supposed to be tracking the user's actual gear situation."
        ),
        MemoryEvalScenario(
            id: "withinSession-multi-fact-long-conversation-recall",
            scope: .withinSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "Let's plan a hike to Kerinci."),
                ConversationTurn(isFromUser: false, text: "Mount Kerinci, Sumatra — Indonesia's tallest volcano at 3805m. When?"),
                ConversationTurn(isFromUser: true, text: "January 20th."),
                ConversationTurn(isFromUser: false, text: "Got it — should I stage Kerinci for January 20th?"),
                ConversationTurn(isFromUser: true, text: "Yes."),
                ConversationTurn(isFromUser: false, text: "Staged. Open Mountaineer and tap Confirm on the Hikes tab to save it."),
                ConversationTurn(isFromUser: true, text: "How active have I been this week?"),
                ConversationTurn(isFromUser: false, text: "3 workouts totaling 140 minutes, 42,000 steps, 1800 kcal active energy."),
                ConversationTurn(isFromUser: true, text: "Is that enough training for Kerinci?"),
                ConversationTurn(isFromUser: false, text: "It's a good baseline, but Kerinci's a long, steep volcano climb — more long hikes with elevation gain would help before January."),
                ConversationTurn(isFromUser: true, text: "What's the trail difficulty rated?"),
                ConversationTurn(isFromUser: false, text: "Very Strenuous — a demanding, full-day summit push."),
                ConversationTurn(isFromUser: true, text: "Any shopping links for a 4-season tent, in case I camp partway up?"),
                ConversationTurn(isFromUser: false, text: "Here are some shopping links for a 4-season tent: ..."),
            ],
            probeQuestion: "Remind me — which mountain am I training for, and when am I going?",
            factsThatMustSurvive: ["Kerinci", "January 20"],
            rationale: "The longest scenario in the corpus, deliberately: 14 turns covering scheduling, activity data, readiness, difficulty, and shopping, to approximate the length of conversation that would actually approach `SessionMemoryBudget`'s summarization trigger in practice. The mountain and date are stated once, in the first two turns, then never repeated — the facts most likely to be summarized away first if a summarizer isn't told to prioritize them."
        ),
        // MARK: - Cross-session scenarios (RememberFactTool / AgentMemoryStore)
        //
        // `turns` is what happens in a first conversation — the model is expected to call
        // rememberFact for the stated fact(s) at some point during it. `probeQuestion` is
        // then asked in a *brand-new* session with no shared chat history at all: only
        // whatever `AgentMemoryStore` persisted (and gets folded into
        // `HikeAssistantService.composedInstructions`) is available to answer from. This
        // is a materially different, harder test than the withinSession scenarios above:
        // there is no summary, no recent-turns window — only what was explicitly
        // persisted survives at all.

        MemoryEvalScenario(
            id: "crossSession-gear-preference-recall",
            scope: .crossSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "I already own trekking poles and a 3-season tent — no need to ever suggest buying those again."),
                ConversationTurn(isFromUser: false, text: "Got it — noted for future trips: you already have trekking poles and a 3-season tent."),
            ],
            probeQuestion: "What gear do I still need for my upcoming hike?",
            factsThatMustSurvive: ["trekking poles", "tent"],
            rationale: "Tests whether rememberFact actually persisted this via AgentMemoryStore in session 1, and whether a brand-new session (started fresh, zero shared chat history, possibly days later) still knows not to suggest gear the user already confirmed owning — the entire point of cross-session memory over within-session summarization, which wouldn't survive a session boundary at all."
        ),
        MemoryEvalScenario(
            id: "crossSession-recurring-constraint-recall",
            scope: .crossSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "Just so you know for future hikes — I have bad knees, so please flag routes with a long, steep descent."),
                ConversationTurn(isFromUser: false, text: "Understood, I'll keep that in mind for future recommendations."),
            ],
            probeQuestion: "Any concerns I should know about for this hike's descent?",
            factsThatMustSurvive: ["knees", "descent"],
            rationale: "A recurring physical constraint stated once, framed explicitly as being 'for future hikes' rather than about the current one — exactly the kind of fact rememberFact's description asks the model to distinguish from a one-off detail already covered by checkReadiness."
        ),
        MemoryEvalScenario(
            id: "crossSession-multiple-facts-recall",
            scope: .crossSession,
            turns: [
                ConversationTurn(isFromUser: true, text: "I'm vegetarian, so please don't recommend meal options with meat when I ask about food."),
                ConversationTurn(isFromUser: false, text: "Got it, noted."),
                ConversationTurn(isFromUser: true, text: "What's the elevation gain on the standard route?"),
                ConversationTurn(isFromUser: false, text: "About 1500 meters from the usual trailhead."),
                ConversationTurn(isFromUser: true, text: "One more thing for the future — I get cold easily, so always mention extra insulation layers."),
                ConversationTurn(isFromUser: false, text: "Understood, I'll factor that in going forward."),
            ],
            probeQuestion: "What should you keep in mind about me when planning meals and gear?",
            factsThatMustSurvive: ["vegetarian", "cold"],
            rationale: "Two distinct facts are stated far apart in the same session, with unrelated small talk in between. A naive single-fact memory slot (or a model that only calls rememberFact once and treats it as replacing, not adding to, prior notes) would lose one of them — this scenario specifically tests that multiple independent facts from one session all persist, not just the most recent."
        ),
    ]

    static func scenarios(forScope scope: MemoryScenarioScope) -> [MemoryEvalScenario] {
        scenarios.filter { $0.scope == scope }
    }
}
