import SwiftUI
import EventKit
import EventKitUI

/// Wraps Apple's own event-edit screen so adding a hike to Calendar looks and behaves exactly like
/// adding any other event does — the user can change the title, alert, or calendar before saving,
/// or cancel without anything being written.
struct CalendarEventEditView: UIViewControllerRepresentable {
    let event: EKEvent
    let eventStore: EKEventStore
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        controller.event = event
        controller.eventStore = eventStore
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        private let onFinish: () -> Void

        init(onFinish: @escaping () -> Void) {
            self.onFinish = onFinish
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            // Saved, cancelled or deleted — either way the sheet is done; nothing here depends on
            // which one it was.
            onFinish()
        }
    }
}
