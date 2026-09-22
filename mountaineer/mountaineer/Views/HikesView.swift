import SwiftUI
import CoreLocation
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
    @State private var isShowingDurationInfo = false
    /// Which hike the slider has picked. Nil until the user touches it, which leaves `displayedPlan`
    /// on the primary plan.
    @State private var selectedPlanID: UUID?

    @StateObject private var healthService: HealthService
    @StateObject private var locationService: LocationService
    @StateObject private var assistant: HikeAssistantService
    @State private var draftText = ""

    private var primaryPlan: HikePlan {
        HikeStore.primaryPlan(in: plans) ?? plan
    }

    /// The hike everything below the slider shows. Falls back to the primary plan when nothing has
    /// been picked yet, or the picked hike was since deleted or edited away — so a stale selection
    /// can't point at a hike that no longer exists.
    private var displayedPlan: HikePlan {
        plans.first { $0.id == selectedPlanID } ?? primaryPlan
    }

    /// Switches to the Navigation tab; the tab bar lives in `ContentView`.
    private let onOpenNavigation: () -> Void

    init(plan: HikePlan, onOpenNavigation: @escaping () -> Void = {}) {
        self.plan = plan
        self.onOpenNavigation = onOpenNavigation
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
                    if plans.count > 1 {
                        planSwitcher
                            .padding(.horizontal, 20)
                    }

                    if let pendingHike {
                        PendingHikeCard(
                            hike: pendingHike,
                            onConfirm: { confirmPendingHike(pendingHike) },
                            onCancel: { PendingHikeStore.clear() }
                        )
                        .padding(.horizontal, 20)
                    }

                    HeroHeader(
                        title: displayedPlan.name,
                        subtitle: "\(displayedPlan.location) · \(displayedPlan.formattedDate)",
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
                            value: displayedPlan.heightMeters > 0 ? "\(displayedPlan.heightMeters)" : "--",
                            subtitle: "meters summit",
                            icon: "mountain.2.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Length",
                            value: displayedPlan.lengthKilometers > 0 ? String(format: "%.1f", displayedPlan.lengthKilometers) : "--",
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
                            value: durationTile.value,
                            subtitle: durationTile.subtitle,
                            icon: "clock.fill",
                            tint: Theme.cardBackgroundElevated,
                            onTap: durationEstimate == nil ? nil : { isShowingDurationInfo = true }
                        )
                        StatTile(
                            title: "Navigation",
                            value: displayedPlan.latitude != nil ? "Set" : "--",
                            subtitle: "coordinates saved",
                            icon: "location.fill",
                            tint: Theme.accent,
                            onTap: openNavigation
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
            .task(id: LookupTaskKey(planID: displayedPlan.id, isSaved: isDisplayedPlanSaved, revision: photoRevision)) {
                refreshHeroPhoto()
                // Only real, saved plans: the demo plan shown when there are none has a new id
                // every launch and would trigger a fresh lookup each time.
                guard isDisplayedPlanSaved else { return }
                await HikePhotoService.ensureAutoPhoto(for: displayedPlan)
                refreshHeroPhoto()
            }
            .task(id: LookupTaskKey(planID: displayedPlan.id, isSaved: isDisplayedPlanSaved, revision: photoRevision)) {
                guard isDisplayedPlanSaved else { return }
                isFetchingTrail = TrailDataService.hasWork(for: displayedPlan.id)
                await TrailDataService.ensureTrailData(for: displayedPlan.id)
                isFetchingTrail = false
                plans = HikeStore.loadPlans()
            }
            .task(id: DurationTaskKey(planID: displayedPlan.id, isSaved: isDisplayedPlanSaved, hours: storedDurationHours, isSettled: isPaceSettled)) {
                saveDurationEstimate()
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
            .alert("How long is this hike?", isPresented: $isShowingDurationInfo) {
                // Health access is only ever asked for from the Readiness tab, so offer it here too.
                if healthService.authorizationState == .notRequested {
                    Button("Connect Health") { Task { await healthService.requestAuthorization() } }
                    Button("Not now", role: .cancel) {}
                } else {
                    Button("OK", role: .cancel) {}
                }
            } message: {
                Text(durationEstimate.map { DurationEstimator.explanation(for: $0, healthConnected: healthService.authorizationState == .authorized) } ?? "")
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
                    plan: displayedPlan,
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

    private struct DurationTaskKey: Hashable {
        let planID: UUID
        let isSaved: Bool
        let hours: Int?
        let isSettled: Bool
    }

    private var durationEstimate: DurationEstimate? {
        DurationEstimator.estimate(
            lengthKilometers: displayedPlan.lengthKilometers,
            elevationGainMeters: displayedPlan.elevationGain,
            pastHikes: healthService.pastHikes
        )
    }

    /// Whether the user's Health history has been read, or there is none to wait for. Until then
    /// the estimate would be the standard one only because the list is still empty, and saving that
    /// would flip the stored value back and forth on every rebuild of the tab view.
    private var isPaceSettled: Bool {
        healthService.authorizationState != .authorized || healthService.pastHikesLoaded
    }

    private var storedDurationHours: Int? {
        durationEstimate.map(DurationEstimator.storedHours(for:))
    }

    private var durationTile: (value: String, subtitle: String) {
        guard let estimate = durationEstimate, let hours = storedDurationHours else {
            if displayedPlan.durationHours > 0 { return ("\(displayedPlan.durationHours)", "hours on trail") }
            switch (displayedPlan.lengthKilometers > 0, displayedPlan.elevationGain > 0) {
            case (false, false): return ("--", "add length & gain")
            case (false, true): return ("--", "add trail length")
            default: return ("--", "add elevation gain")
            }
        }
        // While Health is still loading, keep showing what was last saved rather than a number
        // that is about to change.
        if !isPaceSettled && displayedPlan.durationHours > 0 {
            return ("\(displayedPlan.durationHours)", "hours on trail")
        }
        return ("\(hours)", estimate.isPersonalized ? "hours · your pace" : "hours · standard pace")
    }

    /// Keeps `HikePlan.durationHours` in step with the tile, since the packing list, training text,
    /// assistant and Siri read it. Writes only when it differs, so the plan-changed rebuild this
    /// triggers ends here.
    private func saveDurationEstimate() {
        guard isDisplayedPlanSaved, isPaceSettled, let hours = storedDurationHours,
              var latest = HikeStore.loadPlans().first(where: { $0.id == displayedPlan.id }),
              latest.durationHours != hours else {
            return
        }
        latest.durationHours = hours
        HikeStore.savePlan(latest)
        plans = HikeStore.loadPlans()
    }

    /// Opens the Navigation tab, which shows where the user is against this hike's summit. That
    /// needs location access, so ask now if it hasn't been asked yet instead of leaving the user to
    /// find the button there.
    private func openNavigation() {
        if locationService.authorizationStatus == .notDetermined {
            locationService.requestAuthorization()
        }
        onOpenNavigation()
    }

    /// The Length tile's caption: which route the number describes when it came from one.
    private var lengthSubtitle: String {
        if displayedPlan.lengthKilometers == 0 && isFetchingTrail { return "finding trail…" }
        if let name = displayedPlan.routeName, let short = TrailDataService.shortName(forRouteNamed: name) {
            return "km via \(short)"
        }
        return "km trail"
    }

    private var isDisplayedPlanSaved: Bool {
        plans.contains { $0.id == displayedPlan.id }
    }

    /// Decoded once here rather than in `body`, which re-runs on every state change.
    private func refreshHeroPhoto() {
        let photo = HikePhotoStore.heroPhoto(for: displayedPlan.id)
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
        let days = HikeStore.daysUntil(displayedPlan.date)
        return days > 0 ? "\(days)" : "Today"
    }

    /// Lets the user swipe between their hikes; everything below follows whichever one is selected.
    private var planSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(plans) { candidate in
                    Button {
                        withAnimation(.snappy) { selectedPlanID = candidate.id }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(candidate.name)
                                .font(.subheadline.weight(.semibold))
                            Text(candidate.formattedDate)
                                .font(.caption2)
                                .opacity(0.7)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(candidate.id == displayedPlan.id ? Theme.accent : Theme.cardBackgroundElevated)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        // So the row isn't clipped to the VStack's leading edge and the first/last chip still
        // gets its full shadow-free background against the screen edge.
        .padding(.vertical, 2)
    }

    private var otherJourneys: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Other journeys")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            // Everything except the primary card above, in HikeStore's chronological order
            // — which includes hikes that have already passed, so nothing is hidden.
            ForEach(plans.filter { $0.id != displayedPlan.id }) { journey in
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
            editingPlan = displayedPlan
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
