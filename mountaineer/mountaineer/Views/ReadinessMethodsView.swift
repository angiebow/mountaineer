import SwiftUI

/// Explains the three readiness checks on the Readiness tab. The numbers quoted here
/// (score bands, recovery thresholds, Naismith's allowances) mirror `ReadinessCalculator`;
/// change them together.
struct ReadinessMethodsView: View {
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    MethodCard(
                        icon: "figure.hiking",
                        title: "Trail Difficulty",
                        question: "How hard is the route?",
                        details: [
                            ("How it works", "Trail length and elevation gain are combined into a score (the SoCalHiker rating), from Easiest (under 50) to Very Strenuous (200 or more)."),
                            ("Energy miles", "Every 500 ft of climbing counts as one extra mile of effort.")
                        ]
                    )

                    MethodCard(
                        icon: "heart.fill",
                        title: "Cardio Recovery",
                        question: "How quickly does your heart recover?",
                        details: [
                            ("The test", "Step up and down for 15 minutes wearing a loaded pack, then check your heart rate right away and again one minute later."),
                            ("The result", "A drop of more than 30 bpm is Ready, 20–30 is Borderline, and under 20 is Not Ready.")
                        ]
                    )

                    MethodCard(
                        icon: "hourglass",
                        title: "Endurance",
                        question: "Have you trained long enough on your feet?",
                        details: [
                            ("How it works", "Naismith's Rule estimates how long the hike takes: 1 hour per 3 miles, plus 1 hour per 2,000 ft climbed."),
                            ("The result", "It's compared with your longest walk or hike in the last 90 days from Apple Health. At least as long is Ready; shorter is Not Ready.")
                        ]
                    )

                    Text("These are widely published rules of thumb, not original research or medical advice. Treat them as guidance, and check with a doctor first if you have any health concerns.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("How Readiness Works")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.background)
    }
}

private struct MethodCard: View {
    let icon: String
    let title: String
    let question: String
    let details: [(heading: String, text: String)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Label(title, systemImage: icon)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(question)
                    .font(.subheadline)
                    .foregroundStyle(Theme.accent)
            }

            ForEach(details, id: \.heading) { detail in
                VStack(alignment: .leading, spacing: 2) {
                    Text(detail.heading)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .textCase(.uppercase)
                    Text(detail.text)
                        .font(.subheadline)
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }
}

#Preview {
    ReadinessMethodsView {}
        .preferredColorScheme(.dark)
}
