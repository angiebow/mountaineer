import SwiftUI

struct HikesView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var plans: [HikePlan]

    init(plan: HikePlan) {
        _plans = State(initialValue: HikeStore.loadPlans())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let plan = plans.first {
                        mountainCard(plan: plan)
                        journeyStats(plan: plan)
                    } else {
                        emptyState
                    }

                    if plans.count > 1 {
                        otherJourneys
                    }

                    addHikeButton
                }
                .padding()
            }
            .navigationTitle("Hikes")
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    plans = HikeStore.loadPlans()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: HikeStore.plansDidChangeNotification)) { _ in
                plans = HikeStore.loadPlans()
            }
        }
    }

    private func mountainCard(plan: HikePlan) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                LinearGradient(
                    colors: [.indigo, .cyan.opacity(0.7), .mint.opacity(0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .frame(height: 230)

                Image(systemName: "mountain.2.fill")
                    .font(.system(size: 100))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Upcoming target mountain")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.white.opacity(0.85))

                    Text(plan.name)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(.white)
                }
                .padding()
            }

            VStack(alignment: .leading, spacing: 6) {
                Label(plan.location, systemImage: "location.fill")
                Text(plan.formattedDate)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func journeyStats(plan: HikePlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Journey stats")
                .font(.headline)

            HStack(spacing: 12) {
                JourneyStat(title: "Elevation", value: "\(plan.elevationGain) m", icon: "mountain.2")
                JourneyStat(title: "Duration", value: "\(plan.durationHours) hrs", icon: "clock")
            }
        }
    }

    private var otherJourneys: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Upcoming journeys")
                .font(.headline)

            ForEach(Array(plans.dropFirst())) { plan in
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name)
                            .font(.headline)
                        Text("\(plan.location) · \(plan.formattedDate)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private var addHikeButton: some View {
        Button {
            // Hike creation will be connected to the Siri planner and form flow next.
        } label: {
            Label("Add a New Hike", systemImage: "plus.circle.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "No hikes yet",
            systemImage: "mountain.2",
            description: Text("Schedule a hike with Siri or add one here to start your journey.")
        )
    }
}

private struct JourneyStat: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.blue)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

#Preview {
    HikesView(plan: .sample)
}