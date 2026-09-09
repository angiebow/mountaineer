import SwiftUI

struct HikesView: View {
    let plan: HikePlan

    @Environment(\.scenePhase) private var scenePhase
    @State private var plans: [HikePlan] = []
    @State private var editingPlan: HikePlan?

    private var primaryPlan: HikePlan {
        plans.first ?? plan
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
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
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    plans = HikeStore.loadPlans()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: HikeStore.plansDidChangeNotification)) { _ in
                plans = HikeStore.loadPlans()
            }
            .sheet(item: $editingPlan) { plan in
                EditHikePlanView(plan: plan) { updated in
                    HikeStore.savePlan(updated)
                    plans = HikeStore.loadPlans()
                }
            }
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
            // Hike creation flow will be connected next.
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
