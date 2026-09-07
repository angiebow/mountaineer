import SwiftUI

struct TrainingView: View {
    let plan: HikePlan
    @StateObject private var healthService = HealthService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HeroHeader(
                        badgeIcon: "heart.text.square.fill",
                        badgeText: "Readiness",
                        title: "Training Readiness",
                        subtitle: "\(plan.difficulty) · \(plan.elevationGain) m gain",
                        backgroundIcon: "figure.hiking"
                    )

                    GlassStatBar(
                        value: daysUntilText,
                        label: "Days to Prepare",
                        icon: "calendar.badge.clock"
                    )
                    .padding(.horizontal, 20)
                    .offset(y: -32)
                    .padding(.bottom, -32)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Difficulty",
                            value: plan.difficulty,
                            subtitle: "trail rating",
                            icon: "flag.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Sessions",
                            value: "\(plan.trainingRecommendations.count)",
                            subtitle: "recommended",
                            icon: "bolt.fill",
                            tint: Theme.cardBackgroundElevated
                        )
                    }
                    .padding(.horizontal, 20)

                    healthSection
                        .padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recommended preparation")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)

                        ForEach(plan.trainingRecommendations) { recommendation in
                            TrainingRow(recommendation: recommendation)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
            .screenBackground()
            .navigationTitle("Readiness")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if healthService.authorizationState == .authorized {
                    await healthService.fetchRecentActivity()
                }
            }
        }
    }

    private var daysUntilText: String {
        let days = Calendar.current.dateComponents([.day], from: Date(), to: plan.date).day ?? 0
        return days > 0 ? "\(days)" : "Today"
    }

    private var healthSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Retrieved Health Data", systemImage: "heart.text.square.fill")
                .font(.headline)
                .foregroundStyle(.white)

            if healthService.authorizationState == .authorized, let activity = healthService.recentActivity {
                retrievedDataView(activity)
            } else {
                Text(healthMessage)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            if healthService.authorizationState == .notRequested {
                Button("Connect Health") {
                    Task { await healthService.requestAuthorization() }
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private func retrievedDataView(_ activity: RecentActivitySummary) -> some View {
        let summary = healthService.activitySummary
        let hasNothing = activity.workoutCount == 0 && (summary?.hasAnyValue != true)

        return VStack(alignment: .leading, spacing: 14) {
            if hasNothing {
                Text("No health data recorded in the last 7 days. Your general preparation plan is still ready to use.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                if let summary, summary.hasAnyValue {
                    metricsGrid(summary)
                }

                if activity.workoutCount > 0 {
                    Text("\(activity.workoutCount) workout\(activity.workoutCount == 1 ? "" : "s") · \(activity.totalMinutes) active minutes this week")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)

                    VStack(spacing: 8) {
                        ForEach(healthService.recentWorkouts) { workout in
                            workoutRow(workout)
                        }
                    }
                }
            }
        }
    }

    private func metricsGrid(_ summary: HealthActivitySummary) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            if let steps = summary.stepCount {
                metricChip(value: "\(Int(steps))", label: "steps")
            }
            if let energy = summary.activeEnergyBurned {
                metricChip(value: "\(Int(energy))", label: "kcal active")
            }
            if let distance = summary.distanceKilometers {
                metricChip(value: String(format: "%.1f", distance), label: "km covered")
            }
            if let flights = summary.flightsClimbed {
                metricChip(value: "\(Int(flights))", label: "flights climbed")
            }
            if let restingHeartRate = summary.restingHeartRate {
                metricChip(value: "\(Int(restingHeartRate))", label: "resting bpm")
            }
        }
    }

    private func metricChip(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.cardBackgroundElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func workoutRow(_ workout: WorkoutEntry) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                Text(workout.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }

            Spacer()

            Text("\(workout.durationMinutes) min")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.cardBackgroundElevated)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var healthMessage: String {
        switch healthService.authorizationState {
        case .notRequested:
            return "Allow read-only workout access to make future readiness guidance more personal."
        case .requesting:
            return "Waiting for Health permission..."
        case .authorized:
            return "Loading your recent activity..."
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
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(color)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text(recommendation.title)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(recommendation.detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle()
    }

    private var color: Color {
        switch recommendation.tint {
        case "red": return .red
        case "orange": return .orange
        case "green": return Theme.accent
        default: return .blue
        }
    }
}

#Preview {
    TrainingView(plan: .sample)
        .preferredColorScheme(.dark)
}
