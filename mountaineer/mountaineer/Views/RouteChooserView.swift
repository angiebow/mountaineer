import SwiftUI
import CoreLocation

/// Lists the routes found for a hike so the user can switch from the automatically chosen one
/// (the shortest that reaches the summit) to another. Opened from the Hikes tab's Length tile.
struct RouteChooserView: View {
    let plan: HikePlan
    let onChosen: () -> Void
    let onClose: () -> Void

    private enum Phase {
        case loading
        case loaded([TrailRoute])
        case failed(String, retryable: Bool)
    }

    @State private var phase: Phase = .loading
    @State private var applyingRouteID: Int?
    @State private var attempt = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch phase {
                    case .loading:
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Looking up routes on OpenStreetMap… this can take up to half a minute the first time.")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    case .failed(let message, let retryable):
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)

                        if retryable {
                            Button("Try again") { attempt += 1 }
                                .buttonStyle(.borderedProminent)
                                .tint(Theme.accent)
                        }
                    case .loaded(let routes):
                        Text("The shortest route that reaches the summit is filled in automatically. Pick another to use its length and elevation gain instead.")
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)

                        ForEach(routes) { route in
                            routeRow(route)
                        }
                    }
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("Choose a Route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
            .task(id: attempt) { await loadRoutes() }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.background)
    }

    private func routeRow(_ route: TrailRoute) -> some View {
        Button {
            choose(route)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(route.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    Text(detail(for: route))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }

                Spacer()

                if applyingRouteID == route.id {
                    ProgressView()
                } else if plan.routeName == route.name {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .darkCardStyle()
        }
        .buttonStyle(.plain)
        .disabled(applyingRouteID != nil)
    }

    private func detail(for route: TrailRoute) -> String {
        var text = String(format: "%.1f km", route.distanceKilometers)
        if route.distanceFromSummitMeters > TrailDataService.reachesSummitMeters {
            text += String(format: " · %.0f km from the summit", route.distanceFromSummitMeters / 1000)
        }
        return text
    }

    private func loadRoutes() async {
        guard plan.latitude != nil, plan.longitude != nil else {
            phase = .failed("Set this hike's summit coordinates in Edit Hike first.", retryable: false)
            return
        }

        phase = .loading
        do {
            phase = .loaded(TrailDataService.choosable(from: try await TrailDataService.routeCandidates(for: plan)))
        } catch {
            // This view going away is not a failure; the search carries on and the next one joins it.
            if Task.isCancelled { return }
            phase = failure(for: error)
        }
    }

    private func failure(for error: Error) -> Phase {
        switch error as? TrailRouteError {
        case .noRouteFound:
            return .failed("No OpenStreetMap hiking route was found near this summit.", retryable: false)
        case .offline:
            return .failed("You're offline. Connect to the internet and try again.", retryable: true)
        case .busy:
            return .failed("OpenStreetMap is busy right now. Try again in a minute.", retryable: true)
        default:
            return .failed("Couldn't reach OpenStreetMap. Try again in a moment.", retryable: true)
        }
    }

    private func choose(_ route: TrailRoute) {
        applyingRouteID = route.id
        Task {
            await TrailDataService.choose(route, for: plan.id)
            applyingRouteID = nil
            onChosen()
        }
    }
}
