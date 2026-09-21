import SwiftUI

/// The hard confirmation gate: the assistant's `scheduleHike` tool only ever stages a hike —
/// this card, and the user's own tap on Confirm, is what actually saves it (see
/// `PendingHikeStore` for why). Shown at the top of the Hikes tab and also inside the
/// assistant chat sheet, so the card is never hidden behind the conversation that produced it.
struct PendingHikeCard: View {
    let hike: PendingHike
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Confirm Hike", systemImage: "checkmark.seal")
                .font(.headline)
                .foregroundStyle(.white)

            Text("\(hike.mountainName) in \(hike.region) on \(hike.formattedDate)")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 12) {
                Button(action: onConfirm) {
                    Label("Confirm", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)

                Button(role: .cancel, action: onCancel) {
                    Text("Cancel")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }
}
