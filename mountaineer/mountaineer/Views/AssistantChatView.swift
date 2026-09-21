import SwiftUI

/// The assistant conversation, presented as a sheet from the Hikes tab's floating chat
/// button. The `HikeAssistantService` (and so the conversation) is owned by `HikesView`, and
/// so is the draft, so closing and reopening the sheet keeps both.
struct AssistantChatView: View {
    @ObservedObject var assistant: HikeAssistantService
    @Binding var draftText: String
    /// A hike the assistant has staged and the user still has to confirm. Shown here as well
    /// as on the Hikes tab, because this sheet would otherwise cover the card that saves it.
    let pendingHike: PendingHike?
    let onConfirmPendingHike: (PendingHike) -> Void
    let onCancelPendingHike: () -> Void
    let onClose: () -> Void

    private let bottomAnchor = "bottom"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        conversation

                        if let pendingHike {
                            PendingHikeCard(
                                hike: pendingHike,
                                onConfirm: { onConfirmPendingHike(pendingHike) },
                                onCancel: onCancelPendingHike
                            )
                        }

                        if assistant.isResponding {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Thinking…")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }

                        Color.clear.frame(height: 1).id(bottomAnchor)
                    }
                    .padding()
                }
                .onChange(of: assistant.messages.count) { _, _ in scrollToBottom(proxy) }
                .onChange(of: assistant.isResponding) { _, _ in scrollToBottom(proxy) }
                .onChange(of: pendingHike?.id) { _, _ in scrollToBottom(proxy) }
            }
            .safeAreaInset(edge: .bottom) {
                if assistant.unavailableReason == nil {
                    composer
                        .padding(.horizontal)
                        .padding(.vertical, 10)
                        .background(.bar)
                }
            }
            .screenBackground()
            .navigationTitle("Assistant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
    }

    @ViewBuilder
    private var conversation: some View {
        if let reason = assistant.unavailableReason {
            Text(reason)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        } else if assistant.messages.isEmpty {
            Text("Try: \"Schedule a hike to Merbabu next Friday\", \"Am I ready for my next hike?\", or \"What should I pack?\"")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        } else {
            ForEach(assistant.messages) { message in
                bubble(message)
            }
        }
    }

    private func bubble(_ message: AssistantMessage) -> some View {
        HStack {
            if message.isFromUser { Spacer(minLength: 40) }

            Text(message.text)
                .font(.subheadline)
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(message.isFromUser ? Theme.accent : Theme.cardBackgroundElevated)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            if !message.isFromUser { Spacer(minLength: 40) }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            TextField("Ask the assistant...", text: $draftText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)

            Button {
                let text = draftText
                draftText = ""
                Task { await assistant.send(text) }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
            }
            .disabled(draftText.trimmingCharacters(in: .whitespaces).isEmpty || assistant.isResponding)
            .accessibilityLabel("Send")
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation {
            proxy.scrollTo(bottomAnchor, anchor: .bottom)
        }
    }
}
