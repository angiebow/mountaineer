import Foundation
import Combine
import EventKit

/// Lets the user add a hike to their Apple Calendar from the Hikes tab's countdown card. Builds an
/// unsaved event and hands it to the system's own edit screen (`CalendarEventEditView`) rather than
/// saving directly, so the user sees and can change what's about to be added before it is.
@MainActor
final class CalendarService: ObservableObject {
    let eventStore = EKEventStore()

    /// Requests write access, asking the system for permission only the first time. False for
    /// "not now" — the caller should show something the user can act on later, not fail silently.
    func requestAccess() async -> Bool {
        do {
            return try await eventStore.requestFullAccessToEvents()
        } catch {
            return false
        }
    }

    /// An unsaved all-day event for `plan`'s summit day. All-day, not a specific time: the date
    /// picker that sets `plan.date` (`AddHikePlanView`/`EditHikePlanView`) only ever collects a day.
    func makeEvent(for plan: HikePlan) -> EKEvent {
        let event = EKEvent(eventStore: eventStore)
        event.title = Self.title(for: plan)
        event.isAllDay = true
        event.startDate = Calendar.current.startOfDay(for: plan.date)
        event.endDate = event.startDate
        event.location = plan.location
        event.notes = Self.notes(for: plan)
        event.calendar = eventStore.defaultCalendarForNewEvents
        return event
    }

    /// Whether an event this app added for `plan` already exists on its summit day — read for the
    /// "already in your calendar" statement on the Hikes tab. Checked without prompting for access:
    /// an undetermined or declined status just reads as "not yet added", same as not having checked.
    func isAlreadyAdded(_ plan: HikePlan) -> Bool {
        !matchingEvents(for: plan).isEmpty
    }

    /// Removes every event this app would recognize as `plan`'s calendar entry — normally just the
    /// one the user saved from `makeEvent`, but if they somehow added it twice this clears both
    /// rather than leaving a stray one the "already in your calendar" check would still find.
    /// Returns whether anything was actually removed.
    @discardableResult
    func removeEvents(for plan: HikePlan) -> Bool {
        let matches = matchingEvents(for: plan)
        for event in matches {
            try? eventStore.remove(event, span: .thisEvent)
        }
        return !matches.isEmpty
    }

    /// Every event on `plan`'s summit day whose title matches what this app would have given it —
    /// shared by `isAlreadyAdded` and `removeEvents` so they agree on what "the" event is. Never
    /// prompts for access: an undetermined or declined status just finds nothing, same as not
    /// having checked.
    private func matchingEvents(for plan: HikePlan) -> [EKEvent] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }

        let start = Calendar.current.startOfDay(for: plan.date)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: start) else { return [] }

        let predicate = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        return eventStore.events(matching: predicate).filter { $0.title == Self.title(for: plan) }
    }

    static func title(for plan: HikePlan) -> String {
        "Hike: \(plan.name)"
    }

    static func notes(for plan: HikePlan) -> String {
        var lines = ["Added from Mountaineer."]
        if plan.heightMeters > 0 { lines.append("Summit: \(plan.heightMeters) m") }
        if plan.lengthKilometers > 0 { lines.append(String(format: "Trail length: %.1f km", plan.lengthKilometers)) }
        if plan.durationHours > 0 { lines.append("Estimated duration: \(plan.durationHours) h") }
        return lines.joined(separator: "\n")
    }
}
