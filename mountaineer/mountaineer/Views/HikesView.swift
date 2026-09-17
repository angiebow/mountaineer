import SwiftUI

struct HikesView: View {
    let plan: HikePlan

    @Environment(\.scenePhase) private var scenePhase
    @State private var plans: [HikePlan] = []
    @State private var editingPlan: HikePlan?
    @State private var pendingHike: PendingHike?
    @State private var isAddingHike = false

    @StateObject private var healthService: HealthService
    @StateObject private var locationService: LocationService
    @StateObject private var assistant: HikeAssistantService
    @State private var draftText = ""

    private var primaryPlan: HikePlan {
        plans.first ?? plan
    }

    init(plan: HikePlan) {
        self.plan = plan
        let health = HealthService()
        let location = LocationService()
        _healthService = StateObject(wrappedValue: health)
        _locationService = StateObject(wrappedValue: location)
        _assistant = StateObject(wrappedValue: HikeAssistantService(healthService: health, locationService: location))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let pendingHike {
                        pendingHikeCard(pendingHike)
                            .padding(.horizontal, 20)
                    }

                    assistantSection
                        .padding(.horizontal, 20)

                    HeroHeader(
                        title: primaryPlan.name,
                        subtitle: "\(primaryPlan.location) · \(primaryPlan.formattedDate)",
                        backgroundIcon: "mountain.2.fill"
                    )

                    GlassStatBar(
                        value: daysUntilText,
                        label: "Days Until Summit",
                        icon: "calendar"
                    )
                    .padding(.horizontal, 20)
                    .offset(y: -32)
                    .padding(.bottom, -32)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Height",
                            value: primaryPlan.heightMeters > 0 ? "\(primaryPlan.heightMeters)" : "--",
                            subtitle: "meters summit",
                            icon: "mountain.2.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Length",
                            value: primaryPlan.lengthKilometers > 0 ? String(format: "%.1f", primaryPlan.lengthKilometers) : "--",
                            subtitle: "km trail",
                            icon: "point.topleft.down.curvedto.point.bottomright.up",
                            tint: Theme.cardBackgroundElevated
                        )
                    }
                    .padding(.horizontal, 20)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Duration",
                            value: "\(primaryPlan.durationHours)",
                            subtitle: "hours on trail",
                            icon: "clock.fill",
                            tint: Theme.cardBackgroundElevated
                        )
                        StatTile(
                            title: "Navigation",
                            value: primaryPlan.latitude != nil ? "Set" : "--",
                            subtitle: "coordinates saved",
                            icon: "location.fill",
                            tint: Theme.accent
                        )
                    }
                    .padding(.horizontal, 20)

                    editButton
                        .padding(.horizontal, 20)

                    if plans.count > 1 {
                        otherJourneys
                            .padding(.horizontal, 20)
                    }

                    addHikeButton
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                }
            }
            .screenBackground()
            .navigationTitle("Hikes")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                plans = HikeStore.loadPlans()
                pendingHike = PendingHikeStore.load()
            }
            .task {
                if healthService.authorizationState == .authorized {
                    await healthService.fetchRecentActivity()
                }
                assistant.start()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    plans = HikeStore.loadPlans()
                    pendingHike = PendingHikeStore.load()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: HikeStore.plansDidChangeNotification)) { _ in
                plans = HikeStore.loadPlans()
            }
            .onReceive(NotificationCenter.default.publisher(for: PendingHikeStore.didChangeNotification)) { _ in
                pendingHike = PendingHikeStore.load()
            }
            .sheet(item: $editingPlan) { plan in
                EditHikePlanView(plan: plan) { updated in
                    HikeStore.savePlan(updated)
                    plans = HikeStore.loadPlans()
                }
            }
            .sheet(isPresented: $isAddingHike) {
                AddHikePlanView { newPlan in
                    HikeStore.savePlan(newPlan)
                    plans = HikeStore.loadPlans()
                }
            }
        }
    }

    /// The hard confirmation gate: the assistant's `scheduleHike` tool only ever stages
    /// a hike here — this card, and the user's own tap, is what actually calls
    /// `HikeStore.savePlan`. See `PendingHikeStore` for why.
    private func pendingHikeCard(_ hike: PendingHike) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Confirm Hike", systemImage: "checkmark.seal")
                .font(.headline)
                .foregroundStyle(.white)

            Text("\(hike.mountainName) in \(hike.region) on \(hike.formattedDate)")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 12) {
                Button {
                    confirmPendingHike(hike)
                } label: {
                    Label("Confirm", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)

                Button(role: .cancel) {
                    PendingHikeStore.clear()
                } label: {
                    Text("Cancel")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private func confirmPendingHike(_ hike: PendingHike) {
        let confirmedPlan = HikePlan(
            id: UUID(),
            name: hike.mountainName,
            location: hike.region,
            date: hike.date,
            difficulty: "To be assessed",
            elevationGain: 0,
            durationHours: 0,
            weather: "Forecast not loaded",
            summary: "Your hike plan was created with the assistant.",
            checklist: [],
            heightMeters: hike.elevationMeters ?? 0,
            lengthKilometers: 0,
            latitude: hike.latitude,
            longitude: hike.longitude
        )

        HikeStore.savePlan(confirmedPlan)
        PendingHikeStore.clear()
    }

    private var assistantSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Assistant", systemImage: "sparkles")
                .font(.headline)
                .foregroundStyle(.white)

            if let reason = assistant.unavailableReason {
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                if assistant.messages.isEmpty {
                    Text("Try: \"Schedule a hike to Merbabu next Friday\", \"Am I ready for my next hike?\", or \"What should I pack?\"")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(assistant.messages) { message in
                            assistantBubble(message)
                        }
                    }
                }

                if assistant.isResponding {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Thinking…")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                assistantComposer
            }
        }
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private func assistantBubble(_ message: AssistantMessage) -> some View {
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

    private var assistantComposer: some View {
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
        }
    }

    private var daysUntilText: String {
        let days = Calendar.current.dateComponents([.day], from: Date(), to: primaryPlan.date).day ?? 0
        return days > 0 ? "\(days)" : "Today"
    }

    private var otherJourneys: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Other journeys")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            // Plans are already sorted closest-first by HikeStore, so the primary card
            // above is the nearest upcoming hike and this list is everything after it,
            // in the same chronological order.
            ForEach(Array(plans.dropFirst())) { journey in
                Button {
                    editingPlan = journey
                } label: {
                    journeyRow(journey)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func journeyRow(_ journey: HikePlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(journey.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("\(journey.location) · \(journey.formattedDate)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            HStack(spacing: 16) {
                journeyDetail(icon: "mountain.2.fill", text: journey.formattedHeight)
                journeyDetail(icon: "point.topleft.down.curvedto.point.bottomright.up", text: journey.formattedLength)
                journeyDetail(icon: "location.fill", text: journey.latitude != nil ? "Navigation set" : "No navigation")
            }
        }
        .darkCardStyle()
    }

    private func journeyDetail(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(Theme.textSecondary)
    }

    private var editButton: some View {
        Button {
            editingPlan = primaryPlan
        } label: {
            Label("Edit Hike Details", systemImage: "pencil")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(Theme.accent)
    }

    private var addHikeButton: some View {
        Button {
            isAddingHike = true
        } label: {
            Label("Add a New Hike", systemImage: "plus.circle.fill")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
    }
}

#Preview {
    HikesView(plan: .sample)
        .preferredColorScheme(.dark)
}
