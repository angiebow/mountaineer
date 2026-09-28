import SwiftUI
import CoreLocation
import EventKit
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
    @State private var isAddingToCalendar = false
    @State private var pendingCalendarEvent: EKEvent?
    @State private var isShowingCalendarAccessAlert = false
    /// Whether the displayed hike already has a matching event in the calendar, for the statement
    /// under the countdown card. Bumping this re-checks — after the calendar sheet closes, or the
    /// app comes back from the background where the user might have changed something in Calendar.
    @State private var isPlannedInCalendar = false
    @State private var calendarStatusRevision = 0
    @State private var isShowingRemoveCalendarConfirm = false
    @State private var weatherForecast: WeatherForecast?
    @State private var isLoadingWeather = false
    /// Only fetched once a real forecast has been ruled out for being too far out — never for
    /// missing coordinates or a past date, where a "typical conditions" number wouldn't help either.
    @State private var climateNormal: ClimateNormal?
    @State private var isLoadingClimateNormal = false

    @StateObject private var healthService: HealthService
    @StateObject private var locationService: LocationService
    @StateObject private var assistant: HikeAssistantService
    @StateObject private var calendarService = CalendarService()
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
                        credit: heroCredit,
                        onEdit: { editingPlan = displayedPlan }
                    )

                    GlassStatBar(
                        value: daysUntilText,
                        label: "Days Until Summit",
                        icon: "calendar.badge.plus",
                        onTap: calendarTapAction
                    )
                    .padding(.horizontal, 20)
                    .offset(y: -32)
                    .padding(.bottom, -32)

                    if isDisplayedPlanSaved {
                        calendarStatusLabel
                            .padding(.horizontal, 24)
                    }

                    if let heardText = displayedPlan.siriHeardText {
                        siriHeardLabel(heardText)
                            .padding(.horizontal, 24)
                    }

                    WeatherCard(
                        forecast: weatherForecast,
                        isLoadingForecast: isLoadingWeather,
                        climateNormal: climateNormal,
                        isLoadingClimateNormal: isLoadingClimateNormal,
                        unavailableReason: weatherUnavailableReason
                    )
                    .padding(.horizontal, 20)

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
                    .padding(.bottom, 20)
                }
            }
            .screenBackground()
            .contentMargins(.bottom, 72, for: .scrollContent)
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 12) {
                    addHikeButton
                    assistantButton
                }
                .padding(.trailing, 20)
                .padding(.bottom, 12)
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
            .task(id: LookupTaskKey(planID: displayedPlan.id, isSaved: isDisplayedPlanSaved, revision: photoRevision)) {
                guard isDisplayedPlanSaved else { weatherForecast = nil; climateNormal = nil; return }
                isLoadingWeather = true
                weatherForecast = await WeatherService.fetchForecast(for: displayedPlan)
                isLoadingWeather = false

                climateNormal = nil
                guard weatherForecast == nil, let latitude = displayedPlan.latitude, let longitude = displayedPlan.longitude,
                      WeatherService.daysAhead(of: displayedPlan.date) > WeatherService.maxDaysAheadToRequest else {
                    return
                }
                isLoadingClimateNormal = true
                climateNormal = await ClimateNormalsService.fetchTypicalConditions(latitude: latitude, longitude: longitude, date: displayedPlan.date)
                isLoadingClimateNormal = false
            }
            .task(id: CalendarStatusKey(planID: displayedPlan.id, isSaved: isDisplayedPlanSaved, revision: calendarStatusRevision)) {
                isPlannedInCalendar = isDisplayedPlanSaved && calendarService.isAlreadyAdded(displayedPlan)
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
                    // The user may have added or removed the event from the Calendar app itself.
                    calendarStatusRevision += 1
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
            .alert("Calendar Access Needed", isPresented: $isShowingCalendarAccessAlert) {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                Button("Not now", role: .cancel) {}
            } message: {
                Text("Allow calendar access in Settings to add this hike.")
            }
            .alert("Remove from Calendar?", isPresented: $isShowingRemoveCalendarConfirm) {
                Button("Remove", role: .destructive) { removeFromCalendar() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the hike from your calendar. You can add it again anytime.")
            }
            .sheet(isPresented: $isAddingToCalendar) {
                if let pendingCalendarEvent {
                    CalendarEventEditView(event: pendingCalendarEvent, eventStore: calendarService.eventStore) {
                        isAddingToCalendar = false
                        // Saved, cancelled or deleted all change whether it's "already in the
                        // calendar" now, so re-check rather than assume it was saved.
                        calendarStatusRevision += 1
                    }
                    .ignoresSafeArea()
                }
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

    private struct CalendarStatusKey: Hashable {
        let planID: UUID
        let isSaved: Bool
        let revision: Int
    }

    private var calendarStatusLabel: some View {
        HStack(spacing: 8) {
            Label(
                isPlannedInCalendar ? "Already in your calendar" : "Not yet added to your calendar",
                systemImage: isPlannedInCalendar ? "checkmark.circle.fill" : "circle"
            )
            .font(.caption)
            .foregroundStyle(isPlannedInCalendar ? Theme.accent : Theme.textSecondary)

            if isPlannedInCalendar {
                Button {
                    isShowingRemoveCalendarConfirm = true
                } label: {
                    Text("Remove")
                        .font(.caption.weight(.semibold))
                        .underline()
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    /// Shown only for hikes Siri created, so the user can tell what it actually heard from what
    /// it matched that to — e.g. seeing 'Heard: "to Semeru"' next to a hike named "Mount Semeru"
    /// makes clear the match, not the recognition, is what to double-check if it's wrong.
    private func siriHeardLabel(_ text: String) -> some View {
        Label("Heard: \u{201C}\(text)\u{201D}", systemImage: "waveform")
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
    }

    private var weatherUnavailableReason: String {
        WeatherService.unavailableReason(forDate: displayedPlan.date, hasCoordinates: displayedPlan.latitude != nil)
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

    /// Nil for the unsaved demo plan shown when there are no real hikes yet — nothing to add.
    private var calendarTapAction: (() -> Void)? {
        guard isDisplayedPlanSaved else { return nil }
        return { addToCalendar() }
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

    /// Requests calendar access if needed, then hands Apple's own event-edit screen an unsaved
    /// event for the displayed hike's summit day — nothing is written until the user saves it there.
    private func addToCalendar() {
        Task {
            guard await calendarService.requestAccess() else {
                isShowingCalendarAccessAlert = true
                return
            }
            pendingCalendarEvent = calendarService.makeEvent(for: displayedPlan)
            isAddingToCalendar = true
        }
    }

    /// Deletes the hike's event outright rather than reopening the native edit screen to delete it
    /// there — the user already confirmed once, in the alert that triggers this.
    private func removeFromCalendar() {
        calendarService.removeEvents(for: displayedPlan)
        calendarStatusRevision += 1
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

    /// Floats next to the assistant button rather than sitting in the scrollable content, so it's
    /// reachable from wherever the user has scrolled to.
    private var addHikeButton: some View {
        Button {
            isAddingHike = true
        } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Theme.cardBackgroundElevated, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
        }
        .accessibilityLabel("Add a new hike")
    }
}

#Preview {
    HikesView(plan: .sample)
        .preferredColorScheme(.dark)
}
