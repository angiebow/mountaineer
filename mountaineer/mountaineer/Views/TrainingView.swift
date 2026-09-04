import SwiftUI

struct TrainingView: View {
    let plan: HikePlan
    @StateObject private var healthService = HealthService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    readinessSummary

                    Text("Recommended preparation")
                        .font(.title3.weight(.semibold))

                    ForEach(plan.trainingRecommendations) { recommendation in
                        TrainingRow(recommendation: recommendation)
                    }

                    healthSection
                }
                .padding()
            }
            .navigationTitle("Training")
        }
    }

    private var readinessSummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Hike readiness", systemImage: "mountain.2.fill")
                .font(.headline)

            Text("Prepare for a \(plan.difficulty.lowercased()) hike with \(plan.elevationGain) m of elevation gain and about \(plan.durationHours) hours on trail.")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Use your activity history", systemImage: "heart.text.square.fill")
                .font(.headline)

            Text(healthMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if healthService.authorizationState == .notRequested {
                Button("Connect Health") {
                    Task { await healthService.requestAuthorization() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var healthMessage: String {
        switch healthService.authorizationState {
        case .notRequested:
            return "Allow read-only workout access to make future readiness guidance more personal."
        case .requesting:
            return "Waiting for Health permission..."
        case .authorized:
            return "Health access is connected. Personalized activity insights can be added next."
        case .unavailable:
            return "Health data is unavailable on this device. The general preparation plan is still ready to use."
        case .denied:
            return "Health access was not enabled. You can continue with the general preparation plan."
        }
    }
}

private struct TrainingRow: View {
    let recommendation: TrainingRecommendation

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: recommendation.systemImage)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(recommendation.title)
                    .font(.headline)
                Text(recommendation.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var color: Color {
        switch recommendation.tint {
        case "red": return .red
        case "orange": return .orange
        case "green": return .green
        default: return .blue
        }
    }
}

#Preview {
    TrainingView(plan: .sample)
}
