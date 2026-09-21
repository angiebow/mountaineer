import SwiftUI
import UIKit

struct HikesView: View {
    let plan: HikePlan

    @Environment(\.scenePhase) private var scenePhase
    @State private var plans: [HikePlan] = []
    @State private var editingPlan: HikePlan?
    @State private var pendingHike: PendingHike?
    @State private var isAddingHike = false
    @State private var isShowingAssistant = false
    @State private var heroImage: UIImage?
    @State private var heroCredit: HikePhotoCredit?
    @State private var photoRevision = 0
    @State private var isFetchingTrail = false
    @State private var isChoosingRoute = false

    @StateObject private var healthService: HealthService
    @StateObject private var locationService: LocationService
    @StateObject private var assistant: HikeAssistantService
    @State private var draftText = ""

    private var primaryPlan: HikePlan {
        HikeStore.primaryPlan(in: plans) ?? plan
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
                        PendingHikeCard(
                            hike: pendingHike,
                            onConfirm: { confirmPendingHike(pendingHike) },
                            onCancel: { PendingHikeStore.clear() }
                        )
                        .padding(.horizontal, 20)
                    }

                    HeroHeader(
                        title: primaryPlan.name,
                        subtitle: "\(primaryPlan.location) · \(primaryPlan.formattedDate)",
                        backgroundIcon: "mountain.2.fill",
                        photo: heroImage,
                        credit: heroCredit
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
                            subtitle: lengthSubtitle,
                            icon: "point.topleft.down.curvedto.point.bottomright.up",
                            tint: Theme.cardBackgroundElevated,
                            onTap: { isChoosingRoute = true }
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
            .contentMargins(.bottom, 72, for: .scrollContent)
            .overlay(alignment: .bottomTrailing) {
                assistantButton
            }
            .navigationTitle("Hikes")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                plans = HikeStore.loadPlans()
                pendingHike = PendingHikeStore.load()
            }
            .task(id: LookupTaskKey(planID: primaryPlan.id, isSaved: isPrimaryPlanSaved, revision: photoRevision)) {
                refreshHeroPhoto()
                // Only real, saved plans: the demo plan shown when there are none has a new id
                // every launch and would trigger a fresh lookup each time.
                guard isPrimaryPlanSaved else { return }
                await HikePhotoService.ensureAutoPhoto(for: primaryPlan)
                refreshHeroPhoto()
            }
            .task(id: LookupTaskKey(planID: primaryPlan.id, isSaved: isPrimaryPlanSaved, revision: photoRevision)) {
                guard isPrimaryPlanSaved else { return }
                isFetchingTrail = TrailDataService.hasWork(for: primaryPlan.id)
                await TrailDataService.ensureTrailData(for: primaryPlan.id)
                isFetchingTrail = false
                plans = HikeStore.loadPlans()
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
                    photoRevision += 1
                }
            }
            .sheet(isPresented: $isAddingHike) {
                AddHikePlanView { newPlan in
                    HikeStore.savePlan(newPlan)
                    plans = HikeStore.loadPlans()
                }
            }
            .sheet(isPresented: $isChoosingRoute) {
                RouteChooserView(
                    plan: primaryPlan,
                    onChosen: {
                        plans = HikeStore.loadPlans()
                        isChoosingRoute = false
                    },
                    onClose: { isChoosingRoute = false }
                )
            }
            .sheet(isPresented: $isShowingAssistant) {
                AssistantChatView(
                    assistant: assistant,
                    draftText: $draftText,
                    pendingHike: pendingHike,
                    onConfirmPendingHike: { confirmPendingHike($0) },
                    onCancelPendingHike: { PendingHikeStore.clear() },
                    onClose: { isShowingAssistant = false }
                )
            }
        }
    }

    /// `ContentView` hands this view the real primary plan as its fallback, so the plan's id is
    /// already right before `plans` has loaded. `isSaved` is in the key so the task re-runs once
    /// it has; without it the id never changes and the photo lookup silently never starts.
    private struct LookupTaskKey: Hashable {
        let planID: UUID
        let isSaved: Bool
        let revision: Int
    }

    /// The Length tile's caption: which route the number describes when it came from one.
    private var lengthSubtitle: String {
        if primaryPlan.lengthKilometers == 0 && isFetchingTrail { return "finding trail…" }
        if let name = primaryPlan.routeName, let short = TrailDataService.shortName(forRouteNamed: name) {
            return "km via \(short)"
        }
        return "km trail"
    }

    private var isPrimaryPlanSaved: Bool {
        plans.contains { $0.id == primaryPlan.id }
    }

    /// Decoded once here rather than in `body`, which re-runs on every state change.
    private func refreshHeroPhoto() {
        let photo = HikePhotoStore.heroPhoto(for: primaryPlan.id)
        heroImage = photo.flatMap { UIImage(data: $0.imageData) }
        heroCredit = photo?.credit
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

    /// Opens the assistant chat. Shows a spinner while a reply is still being generated, so a
    /// response that lands after the sheet was closed isn't invisible.
    private var assistantButton: some View {
        Button {
            isShowingAssistant = true
        } label: {
            Group {
                if assistant.isResponding {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "sparkles")
                }
            }
            .font(.title2.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 56, height: 56)
            .background(Theme.accent, in: Circle())
            // The ring keeps it visible where it floats over the accent-coloured stat tiles.
            .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        }
        .accessibilityLabel("Ask the assistant")
        .padding(.trailing, 20)
        .padding(.bottom, 12)
    }

    private var daysUntilText: String {
        let days = HikeStore.daysUntil(primaryPlan.date)
        return days > 0 ? "\(days)" : "Today"
    }

    private var otherJourneys: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Other journeys")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            // Everything except the primary card above, in HikeStore's chronological order
            // — which includes hikes that have already passed, so nothing is hidden.
            ForEach(plans.filter { $0.id != primaryPlan.id }) { journey in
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
