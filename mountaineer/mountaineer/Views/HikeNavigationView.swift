import SwiftUI
import MapKit
import CoreLocation

struct HikeNavigationView: View {
    let plan: HikePlan

    @StateObject private var locationService = LocationService()
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var destinationCoordinate: CLLocationCoordinate2D?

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
                        value: etaText,
                        label: "ETA to Destination",
                        icon: "clock.fill"
                    )
                    .padding(.horizontal, 20)
                    .offset(y: -32)
                    .padding(.bottom, -32)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Distance",
                            value: distanceValueText,
                            subtitle: "km to destination",
                            icon: "location.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Elevation",
                            value: "\(plan.elevationGain)",
                            subtitle: "m gain planned",
                            icon: "mountain.2.fill",
                            tint: Theme.cardBackgroundElevated
                        )
                    }
                    .padding(.horizontal, 20)

                    mapCard
                        .padding(.horizontal, 20)

                    if locationService.authorizationStatus == .notDetermined {
                        enableLocationButton
                            .padding(.horizontal, 20)
                    }

                    snapshotButton
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                }
            }
            .screenBackground()
            .navigationTitle("Navigation")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await geocodeDestinationIfNeeded()
            }
        }
    }

    private var mapCard: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            if let destinationCoordinate {
                Marker(plan.name, systemImage: "mountain.2.fill", coordinate: destinationCoordinate)
                    .tint(Theme.accent)
            }
        }
        .mapStyle(.standard(elevation: .realistic))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .frame(height: 280)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusMedium, style: .continuous))
        .overlay(alignment: .top) {
            if locationService.authorizationStatus == .denied || locationService.authorizationStatus == .restricted {
                locationDeniedBanner
            }
        }
    }

    private var locationDeniedBanner: some View {
        Text("Location access is off. Enable it in Settings to see your position on the trail.")
            .font(.caption)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(8)
            .background(.black.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(8)
    }

    private var enableLocationButton: some View {
        Button {
            locationService.requestAuthorization()
        } label: {
            Label("Enable Location", systemImage: "location.fill")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.accent)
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

    private var distanceKilometers: Double? {
        guard let current = locationService.currentLocation, let destinationCoordinate else { return nil }
        let destination = CLLocation(latitude: destinationCoordinate.latitude, longitude: destinationCoordinate.longitude)
        return current.distance(from: destination) / 1000
    }

    private var distanceValueText: String {
        guard let distanceKilometers else { return "--" }
        return String(format: "%.1f", distanceKilometers)
    }

    private var etaText: String {
        guard let distanceKilometers else { return "--" }
        let averageHikingSpeedKmh = 3.5
        let totalMinutes = Int((distanceKilometers / averageHikingSpeedKmh) * 60)

        guard totalMinutes >= 60 else { return "\(totalMinutes) min" }
        return "\(totalMinutes / 60)h \(totalMinutes % 60)m"
    }

    private func geocodeDestinationIfNeeded() async {
        guard destinationCoordinate == nil else { return }

        // Prefer the summit coordinates captured when the hike was scheduled — precise,
        // and works offline. Only fall back to geocoding the location text for older
        // plans (or hand-entered ones) that don't have coordinates yet.
        if let latitude = plan.latitude, let longitude = plan.longitude {
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            destinationCoordinate = coordinate
            cameraPosition = .region(
                MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.3))
            )
            return
        }

        let geocoder = CLGeocoder()
        do {
            let placemarks = try await geocoder.geocodeAddressString(plan.location)
            guard let coordinate = placemarks.first?.location?.coordinate else { return }

            destinationCoordinate = coordinate
            cameraPosition = .region(
                MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.3))
            )
        } catch {
            print("[HikeNavigationView] geocoding error for '\(plan.location)': \(error.localizedDescription)")
        }
    }
}

#Preview {
    HikeNavigationView(plan: .sample)
        .preferredColorScheme(.dark)
}
