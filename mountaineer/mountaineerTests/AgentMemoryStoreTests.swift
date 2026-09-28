import Testing
import Foundation
@testable import mountaineer

struct AgentMemoryStoreTests {
    private func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aFreshStoreHasNoFacts() {
        #expect(AgentMemoryStore.all(in: tempDirectory()).isEmpty)
    }

    @Test func rememberingAFactPersistsItAndReturnsTrue() {
        let directory = tempDirectory()
        let wasNew = AgentMemoryStore.remember("Already owns trekking poles", in: directory)
        #expect(wasNew)

        let facts = AgentMemoryStore.all(in: directory)
        #expect(facts.count == 1)
        #expect(facts[0].text == "Already owns trekking poles")
    }

    @Test func factsSurviveBeingReloadedFromANewCallSimulatingARelaunch() {
        let directory = tempDirectory()
        AgentMemoryStore.remember("Has bad knees, flag steep descents", in: directory)

        // A fresh `all(in:)` call with no shared in-memory state simulates what happens
        // across an app relaunch — the whole point of a cross-session store.
        let reloaded = AgentMemoryStore.all(in: directory)
        #expect(reloaded.count == 1)
        #expect(reloaded[0].text == "Has bad knees, flag steep descents")
    }

    @Test func aCaseInsensitiveDuplicateIsNotAddedTwice() {
        let directory = tempDirectory()
        #expect(AgentMemoryStore.remember("Is vegetarian", in: directory))
        #expect(!AgentMemoryStore.remember("is vegetarian", in: directory))
        #expect(AgentMemoryStore.all(in: directory).count == 1)
    }

    @Test func distinctFactsBothPersistIndependently() {
        let directory = tempDirectory()
        AgentMemoryStore.remember("Is vegetarian", in: directory)
        AgentMemoryStore.remember("Gets cold easily", in: directory)

        let facts = AgentMemoryStore.all(in: directory).map(\.text)
        #expect(facts.contains("Is vegetarian"))
        #expect(facts.contains("Gets cold easily"))
        #expect(facts.count == 2)
    }

    @Test func emptyOrWhitespaceFactsAreNeverRecorded() {
        let directory = tempDirectory()
        #expect(!AgentMemoryStore.remember("", in: directory))
        #expect(!AgentMemoryStore.remember("   ", in: directory))
        #expect(AgentMemoryStore.all(in: directory).isEmpty)
    }

    @Test func theStoreIsCappedDroppingTheOldestFactFirst() {
        let directory = tempDirectory()
        for index in 0..<(AgentMemoryStore.maxFacts + 5) {
            AgentMemoryStore.remember("fact number \(index)", in: directory)
        }

        let facts = AgentMemoryStore.all(in: directory)
        #expect(facts.count == AgentMemoryStore.maxFacts)
        #expect(!facts.contains { $0.text == "fact number 0" })
        #expect(facts.contains { $0.text == "fact number \(AgentMemoryStore.maxFacts + 4)" })
    }

    @Test func forgetRemovesOnlyTheMatchingFact() {
        let directory = tempDirectory()
        AgentMemoryStore.remember("Is vegetarian", in: directory)
        AgentMemoryStore.remember("Gets cold easily", in: directory)
        let toForget = try! #require(AgentMemoryStore.all(in: directory).first { $0.text == "Is vegetarian" })

        AgentMemoryStore.forget(id: toForget.id, in: directory)

        let remaining = AgentMemoryStore.all(in: directory)
        #expect(remaining.count == 1)
        #expect(remaining[0].text == "Gets cold easily")
    }

    @Test func clearRemovesEverything() {
        let directory = tempDirectory()
        AgentMemoryStore.remember("Is vegetarian", in: directory)
        AgentMemoryStore.clear(in: directory)
        #expect(AgentMemoryStore.all(in: directory).isEmpty)
    }
}

struct RememberFactToolTests {
    private func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func callingTheToolPersistsTheFactToTheDefaultStore() async throws {
        // RememberFactTool always writes to AgentMemoryStore's real default directory
        // (it has no injectable directory parameter, matching how a live Tool call would
        // run) — isolate this test's effect by using a unique, throwaway fact string and
        // cleaning it up afterward rather than clearing the whole store.
        let uniqueFact = "Test-only fact \(UUID().uuidString)"
        let result = try await RememberFactTool().call(arguments: RememberFactTool.Arguments(fact: uniqueFact))

        #expect(result.contains("Noted"))
        #expect(AgentMemoryStore.all().contains { $0.text == uniqueFact })

        let recorded = try #require(AgentMemoryStore.all().first { $0.text == uniqueFact })
        AgentMemoryStore.forget(id: recorded.id)
    }

    @Test func callingTheToolTwiceWithTheSameFactReportsNoChangeTheSecondTime() async throws {
        let uniqueFact = "Test-only fact \(UUID().uuidString)"
        _ = try await RememberFactTool().call(arguments: RememberFactTool.Arguments(fact: uniqueFact))
        let second = try await RememberFactTool().call(arguments: RememberFactTool.Arguments(fact: uniqueFact))

        #expect(second.contains("Already remembered"))

        let recorded = try #require(AgentMemoryStore.all().first { $0.text == uniqueFact })
        AgentMemoryStore.forget(id: recorded.id)
    }
}

struct ComposedInstructionsTests {
    @Test func withNoFactsAndNoSummaryOnlyTheBaseInstructionsAreUsed() {
        let result = HikeAssistantService.composedInstructions(persistedFacts: [], conversationSummary: nil)
        #expect(result == HikeAssistantService.instructions)
    }

    @Test func persistedFactsAreListedBeforeTheSummary() {
        let fact = AgentMemoryFact(text: "Already owns trekking poles")
        let result = HikeAssistantService.composedInstructions(persistedFacts: [fact], conversationSummary: "Planning a hike to Kerinci on January 20.")

        #expect(result.contains("Already owns trekking poles"))
        #expect(result.contains("Planning a hike to Kerinci"))

        let factsRange = try! #require(result.range(of: "Already owns trekking poles"))
        let summaryRange = try! #require(result.range(of: "Planning a hike to Kerinci"))
        #expect(factsRange.lowerBound < summaryRange.lowerBound)
    }

    @Test func multiplePersistedFactsAllAppear() {
        let facts = [AgentMemoryFact(text: "Is vegetarian"), AgentMemoryFact(text: "Gets cold easily")]
        let result = HikeAssistantService.composedInstructions(persistedFacts: facts, conversationSummary: nil)
        #expect(result.contains("Is vegetarian"))
        #expect(result.contains("Gets cold easily"))
    }
}
