import SwiftUI

struct TrainingView: View {
    let plan: HikePlan

    var body: some View {
        NavigationStack {
            List {
                Section("Recommended preparation") {
                    TrainingRow(title: "Cardio", detail: "2-3 sessions per week for endurance")
                    TrainingRow(title: "Leg strength", detail: "Focus on squats, lunges, and step-ups")
                    TrainingRow(title: "Recovery", detail: "Keep mobility work and rest days in the plan")
                }

                Section("Hike readiness") {
                    Text("This plan is designed for a \(plan.difficulty.lowercased()) hike with approximately \(plan.durationHours) hours on-trail time.")
                }
            }
            .navigationTitle("Training")
        }
    }
}

private struct TrainingRow: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    TrainingView(plan: .sample)
}
