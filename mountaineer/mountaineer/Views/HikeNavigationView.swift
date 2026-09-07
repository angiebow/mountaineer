import SwiftUI

struct HikeNavigationView: View {
    let plan: HikePlan

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HeroHeader(
                        badgeIcon: "map.fill",
                        badgeText: "Navigation",
                        title: "D-Day Navigation",
                        subtitle: plan.location,
                        backgroundIcon: "map.fill"
                    )

                    GlassStatBar(
                        value: "--",
                        label: "ETA to Summit",
                        icon: "clock.fill"
                    )
                    .padding(.horizontal, 20)
                    .offset(y: -32)
                    .padding(.bottom, -32)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Distance",
                            value: "0",
                            subtitle: "km traveled",
                            icon: "location.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Elevation",
                            value: "0",
                            subtitle: "m gained",
                            icon: "mountain.2.fill",
                            tint: Theme.cardBackgroundElevated
                        )
                    }
                    .padding(.horizontal, 20)

                    mapPlaceholder
                        .padding(.horizontal, 20)

                    snapshotButton
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                }
            }
            .screenBackground()
            .navigationTitle("Navigation")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var mapPlaceholder: some View {
        VStack(spacing: 10) {
            Image(systemName: "map.fill")
                .font(.largeTitle)
                .foregroundStyle(Theme.accent)
            Text("MapKit route")
                .font(.headline)
                .foregroundStyle(.white)
            Text("Your route and current position will appear here on D-Day.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private var snapshotButton: some View {
        Button {
            // Offline snapshot support will be added with MapKit integration.
        } label: {
            Label("Add Snapshot", systemImage: "camera.fill")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(Theme.accent)
    }
}

#Preview {
    HikeNavigationView(plan: .sample)
        .preferredColorScheme(.dark)
}
