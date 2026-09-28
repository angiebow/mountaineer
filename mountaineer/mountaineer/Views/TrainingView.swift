import SwiftUI

struct TrainingView: View {
    let plan: HikePlan
    @StateObject private var healthService = HealthService()
    @State private var activeHeartRateText = ""
    @State private var recoveryHeartRateText = ""
    /// Forces the manual step-test entry even when Health already has a recent reading —
    /// set by the "Enter a test manually instead" escape hatch on the Health-sourced card.
    @State private var isEnteringHRManually = false
    @State private var plans: [HikePlan] = []
    @State private var selectedPlanID: UUID?
    @State private var isShowingMethods = false

    private var selectedPlan: HikePlan {
        plans.first { $0.id == selectedPlanID } ?? HikeStore.primaryPlan(in: plans) ?? plan
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if plans.count > 1 {
                        planPicker
                            .padding(.horizontal, 20)
                            .padding(.top, 8)
                    }

                    GlassStatBar(
                        value: daysUntilText,
                        label: "Days to Prepare",
                        icon: "calendar.badge.clock"
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, plans.count > 1 ? 0 : 8)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Difficulty",
                            value: difficultySummary.label,
                            subtitle: difficultySummary.detail,
                            icon: "flag.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Sessions",
                            value: "\(selectedPlan.trainingRecommendations.count)",
                            subtitle: "recommended",
                            icon: "bolt.fill",
                            tint: Theme.cardBackgroundElevated
                        )
                    }
                    .padding(.horizontal, 20)

                    healthSection
                        .padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Readiness Checks")
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.white)

                            Spacer()

                            Button {
                                isShowingMethods = true
                            } label: {
                                Label("How it works", systemImage: "info.circle")
                                    .font(.subheadline)
                            }
                            .tint(Theme.accent)
                        }

                        difficultyCard
                        cardioRecoveryCard
                        enduranceCard
                    }
                    .padding(.horizontal, 20)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recommended preparation")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)

                        ForEach(selectedPlan.trainingRecommendations) { recommendation in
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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingMethods = true
                    } label: {
                        Image(systemName: "info.circle")
                    }
                    .accessibilityLabel("How readiness is calculated")
                }
            }
            .sheet(isPresented: $isShowingMethods) {
                ReadinessMethodsView { isShowingMethods = false }
            }
            .task {
                plans = HikeStore.loadPlans()
                if selectedPlanID == nil {
                    selectedPlanID = HikeStore.primaryPlan(in: plans)?.id ?? plan.id
                }
                if healthService.authorizationState == .authorized {
                    await healthService.fetchRecentActivity()
                }
            }
        }
    }

    private var difficultySummary: (label: String, detail: String) {
        ReadinessCalculator.difficultySummary(distanceKilometers: selectedPlan.lengthKilometers, elevationGainMeters: selectedPlan.elevationGain)
    }

    private var planPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(plans) { hikePlan in
                    Button {
                        selectedPlanID = hikePlan.id
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hikePlan.name)
                                .font(.subheadline.weight(.semibold))
                            Text(hikePlan.formattedDate)
                                .font(.caption2)
                                .opacity(0.7)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(hikePlan.id == selectedPlanID ? Theme.accent : Theme.cardBackgroundElevated)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    private var daysUntilText: String {
        let days = HikeStore.daysUntil(selectedPlan.date)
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

    // MARK: - Readiness checks

    private var difficultyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Trail Difficulty", systemImage: "figure.hiking")
                .font(.headline)
                .foregroundStyle(.white)

            if let result = ReadinessCalculator.difficulty(distanceKilometers: selectedPlan.lengthKilometers, elevationGainMeters: selectedPlan.elevationGain) {
                HStack(spacing: 12) {
                    readinessMetric(value: String(format: "%.0f", result.rating), label: "difficulty score")
                    readinessMetric(value: String(format: "%.1f", result.energyMiles), label: "energy miles")
                }

                Text(result.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)

                Text("Based on the SoCalHiker difficulty rating (√(2 × distance × elevation gain)) and the Paul Petzoldt Energy Miles formula used by NOLS.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Text("Add this hike's trail length and elevation gain in the Hikes tab to see a difficulty score.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private var cardioRecoveryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Cardio Recovery Test", systemImage: "heart.fill")
                .font(.headline)
                .foregroundStyle(.white)

            if let sample = healthService.latestHeartRateRecovery, !isEnteringHRManually {
                healthSourcedRecovery(sample)
            } else {
                manualRecoveryEntry
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    /// Apple Watch already runs this exact measurement after many workouts
    /// (`heartRateRecoveryOneMinute`) — read straight in rather than asking the user to redo by
    /// hand what their watch already recorded.
    private func healthSourcedRecovery(_ sample: HeartRateRecoverySample) -> some View {
        let verdict = ReadinessCalculator.recoveryVerdict(forHRR: sample.bpm)

        return VStack(alignment: .leading, spacing: 10) {
            Text("From a workout in Apple Health, \(sample.date.formatted(date: .abbreviated, time: .omitted)).")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            HStack {
                readinessMetric(value: String(format: "%.0f", sample.bpm), label: "bpm recovered")
                Spacer()
                Text(verdict.rawValue)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(color(for: verdict))
            }

            Button("Enter a test manually instead") {
                isEnteringHRManually = true
            }
            .font(.caption)
            .tint(Theme.accent)
        }
    }

    /// The original hand-entry flow, now the fallback for when Health has nothing recent enough
    /// (or the user asked for it anyway) — unchanged from before Health was read for this.
    private var manualRecoveryEntry: some View {
        let activeHR = Double(activeHeartRateText)
        let restHR = Double(recoveryHeartRateText)

        return VStack(alignment: .leading, spacing: 10) {
            // Nothing to compute from yet — Health had no recent reading (or the card is a
            // Health one the user chose to redo) and neither field is filled in. Says so above
            // the form itself, rather than just showing empty fields with no result and no
            // explanation why.
            if activeHR == nil || restHR == nil {
                Text("No cardio recovery data yet — take the test below to get a result.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }

            Text("Step up and down a 12–17\" step for 15 minutes wearing a pack loaded to about 10% of your body weight. Measure your heart rate the instant you stop, then again exactly 1 minute later.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Active bpm")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                    TextField("e.g. 150", text: $activeHeartRateText)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("1-min recovery bpm")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                    TextField("e.g. 115", text: $recoveryHeartRateText)
                        .keyboardType(.numberPad)
                        .textFieldStyle(.roundedBorder)
                }
            }

            if let activeHR, let restHR {
                let result = ReadinessCalculator.heartRateRecovery(activeHeartRate: activeHR, oneMinuteRestHeartRate: restHR)
                HStack {
                    readinessMetric(value: String(format: "%.0f", result.hrr), label: "bpm recovered")
                    Spacer()
                    Text(result.verdict.rawValue)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(color(for: result.verdict))
                }
            }

            if healthService.latestHeartRateRecovery != nil {
                Button("Use my Apple Health reading instead") {
                    isEnteringHRManually = false
                }
                .font(.caption)
                .tint(Theme.accent)
            }
        }
    }

    private var enduranceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Endurance Check", systemImage: "hourglass")
                .font(.headline)
                .foregroundStyle(.white)

            if let neededHours = ReadinessCalculator.naismithHours(distanceKilometers: selectedPlan.lengthKilometers, elevationGainMeters: selectedPlan.elevationGain) {
                Text("Naismith's Rule estimates this hike needs about \(String(format: "%.1f", neededHours)) hours of continuous effort.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)

                if let longestWalk = healthService.longestWalkDuration {
                    let longestHours = longestWalk / 3600
                    HStack {
                        readinessMetric(value: String(format: "%.1f", longestHours), label: "longest training walk (h)")
                        Spacer()
                        Text(longestHours >= neededHours ? "Ready" : "Not Ready")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(longestHours >= neededHours ? Theme.accent : .red)
                    }

                    if longestHours < neededHours {
                        Text("Your longest recent training walk is shorter than this hike's estimated duration — your muscles may not yet have the fatigue resistance for the full trail.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                } else {
                    Text("Connect Health and log a training walk to compare against this hike's estimated duration.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            } else {
                Text("Add this hike's trail length and elevation gain in the Hikes tab to estimate required endurance.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private func readinessMetric(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func color(for verdict: ReadinessCalculator.RecoveryVerdict) -> Color {
        switch verdict {
        case .ready: return Theme.accent
        case .borderline: return .orange
        case .notReady: return .red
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
