import Testing
import Foundation
@testable import mountaineer

struct CalendarServiceTests {
    @Test func titleNamesTheHike() {
        // Shared by makeEvent and isAlreadyAdded — they must agree on this or the "already in
        // your calendar" check would never find the event the app itself created.
        #expect(CalendarService.title(for: .sample) == "Hike: \(HikePlan.sample.name)")
    }

    @Test func notesIncludeWhateverThePlanKnows() {
        let notes = CalendarService.notes(for: .sample)

        #expect(notes.contains("Added from Mountaineer."))
        #expect(notes.contains("Summit: 3726 m"))
        #expect(notes.contains("Trail length: 11.5 km"))
        #expect(notes.contains("Estimated duration: 8 h"))
    }

    @Test func notesOmitWhateverThePlanDoesNotKnowYet() {
        var plan = HikePlan.sample
        plan.heightMeters = 0
        plan.lengthKilometers = 0
        plan.durationHours = 0

        let notes = CalendarService.notes(for: plan)

        #expect(notes == "Added from Mountaineer.")
        #expect(!notes.contains("Summit"))
        #expect(!notes.contains("Trail length"))
        #expect(!notes.contains("duration"))
    }
}
