import Testing
import Foundation
@testable import mountaineer

struct SessionMemoryBudgetTests {
    @Test func aFreshConversationIsNowhereNearTheThreshold() {
        #expect(SessionMemoryBudget.shouldSummarize(messages: [], instructions: HikeAssistantService.instructions) == false)
    }

    @Test func aLongConversationCrossesTheThreshold() {
        // 400 messages of ~200 characters each is roughly 20,000 characters — comfortably
        // past 70% of a 4096-token budget under the ~4-characters-per-token estimate.
        let longMessages = (0..<400).map { index in
            AssistantMessage(isFromUser: index.isMultiple(of: 2), text: String(repeating: "a", count: 200))
        }
        #expect(SessionMemoryBudget.shouldSummarize(messages: longMessages, instructions: HikeAssistantService.instructions))
    }

    @Test func estimatedTokensRoughlyMatchesTheFourCharacterRuleOfThumb() {
        #expect(SessionMemoryBudget.estimatedTokens(for: "abcd") == 1)
        #expect(SessionMemoryBudget.estimatedTokens(for: "") == 0)
        #expect(SessionMemoryBudget.estimatedTokens(for: String(repeating: "a", count: 4096 * 4)) == 4096)
    }

    @Test func theTriggerFractionSitsStrictlyBelowFull() {
        #expect(SessionMemoryBudget.summarizationTriggerFraction > 0)
        #expect(SessionMemoryBudget.summarizationTriggerFraction < 1)
    }
}

struct ConversationSummarizerTests {
    private func message(_ text: String, fromUser: Bool = true) -> AssistantMessage {
        AssistantMessage(isFromUser: fromUser, text: text)
    }

    @Test func aShortConversationIsKeptEntirelyVerbatim() {
        let messages = (0..<3).map { message("turn \($0)") }
        let (toSummarize, toKeep) = ConversationSummarizer.split(messages)
        #expect(toSummarize.isEmpty)
        #expect(toKeep.count == 3)
    }

    @Test func aLongConversationSplitsKeepingOnlyTheMostRecentTurnsVerbatim() {
        let messages = (0..<10).map { message("turn \($0)") }
        let (toSummarize, toKeep) = ConversationSummarizer.split(messages)

        #expect(toSummarize.count == 6)
        #expect(toKeep.count == ConversationSummarizer.recentTurnsKeptVerbatim)
        #expect(toKeep.first?.text == "turn 6")
        #expect(toKeep.last?.text == "turn 9")
    }

    @Test func splittingNeverDropsOrDuplicatesMessages() {
        let messages = (0..<37).map { message("turn \($0)") }
        let (toSummarize, toKeep) = ConversationSummarizer.split(messages)
        #expect(toSummarize.count + toKeep.count == messages.count)
        #expect((toSummarize + toKeep).map(\.text) == messages.map(\.text))
    }

    @Test func thePromptAsksForNamesDatesNumbersAndCorrections() {
        let prompt = ConversationSummarizer.summarizationPrompt(
            for: [message("Schedule Rinjani for Nov 15", fromUser: true)],
            priorSummary: nil
        )
        #expect(prompt.contains("mountain names"))
        #expect(prompt.contains("corrected"))
        #expect(prompt.contains("declined"))
        #expect(prompt.contains("Rinjani"))
    }

    @Test func thePromptFoldsInAPriorSummaryWhenPresent() {
        let prompt = ConversationSummarizer.summarizationPrompt(for: [], priorSummary: "User is planning Kerinci for January 20.")
        #expect(prompt.contains("Summary of the conversation so far"))
        #expect(prompt.contains("Kerinci"))
    }

    @Test func aMissingPriorSummaryAddsNoPlaceholderText() {
        let prompt = ConversationSummarizer.summarizationPrompt(for: [], priorSummary: nil)
        #expect(!prompt.contains("Summary of the conversation so far"))
    }

    @Test func corpusTurnsConvertToAssistantMessagesPreservingOrderAndSpeaker() {
        let scenario = try! #require(MemoryEvalCorpus.scenarios.first)
        let converted = ConversationSummarizer.asAssistantMessages(scenario.turns)
        #expect(converted.count == scenario.turns.count)
        #expect(converted.map(\.isFromUser) == scenario.turns.map(\.isFromUser))
        #expect(converted.map(\.text) == scenario.turns.map(\.text))
    }
}

struct MemoryEvalCorpusTests {
    @Test func everyScenarioHasAtLeastOneFactToCheck() {
        for scenario in MemoryEvalCorpus.scenarios {
            #expect(!scenario.factsThatMustSurvive.isEmpty, "\(scenario.id) has no facts to grade against")
        }
    }

    @Test func everyWithinSessionScenarioIsLongEnoughToBeAGenuineSummarizationCase() {
        for scenario in MemoryEvalCorpus.scenarios(forScope: .withinSession) {
            #expect(scenario.turns.count > ConversationSummarizer.recentTurnsKeptVerbatim, "\(scenario.id) is too short to ever be split by ConversationSummarizer")
        }
    }

    @Test func everyScenariosFactsThatMustSurviveActuallyAppearSomewhereInItsOwnTurns() {
        // Sanity check on the corpus's own authoring: a fact the corpus claims must
        // survive summarization has to have actually been stated at some point in the
        // scripted conversation, otherwise the scenario is testing nothing real.
        for scenario in MemoryEvalCorpus.scenarios {
            let fullTranscript = scenario.turns.map(\.text).joined(separator: " ")
            for fact in scenario.factsThatMustSurvive {
                #expect(fullTranscript.localizedCaseInsensitiveContains(fact), "\(scenario.id): fact \"\(fact)\" never appears in its own scripted turns")
            }
        }
    }
}
