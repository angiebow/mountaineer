import SwiftUI
import MapKit
import CoreLocation

struct HikeNavigationView: View {
    let plan: HikePlan

    @StateObject private var locationService = LocationService()
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var destinationCoordinate: CLLocationCoordinate2D?
    @State private var plans: [HikePlan] = []
    @State private var selectedPlanID: UUID?

    private var selectedPlan: HikePlan {
        plans.first { $0.id == selectedPlanID } ?? plans.first ?? plan
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HeroHeader(
                        title: "D-Day Navigation",
                        subtitle: selectedPlan.location,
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

                    if plans.count > 1 {
                        planPicker
                            .padding(.horizontal, 20)
                    }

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
                            value: "\(selectedPlan.elevationGain)",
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
                plans = HikeStore.loadPlans()
                if selectedPlanID == nil {
                    selectedPlanID = plans.first?.id ?? plan.id
                }
                await geocodeDestinationIfNeeded()
            }
            .onChange(of: selectedPlanID) { _, _ in
                destinationCoordinate = nil
                Task { await geocodeDestinationIfNeeded() }
            }
        }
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

    private var mapCard: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            if !selectedPlan.routeCoordinates.isEmpty {
                MapPolyline(coordinates: selectedPlan.routeCoordinates.map(\.coordinate))
                    .stroke(Theme.accent, lineWidth: 3)
            }

            if let destinationCoordinate {
                Marker(selectedPlan.name, systemImage: "mountain.2.fill", coordinate: destinationCoordinate)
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
        if let latitude = selectedPlan.latitude, let longitude = selectedPlan.longitude {
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            destinationCoordinate = coordinate
            cameraPosition = .region(
                MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.3))
            )
            return
        }

        let geocoder = CLGeocoder()
        do {
            let placemarks = try await geocoder.geocodeAddressString(selectedPlan.location)
            guard let coordinate = placemarks.first?.location?.coordinate else { return }

            destinationCoordinate = coordinate
            cameraPosition = .region(
                MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.3))
            )
        } catch {
            print("[HikeNavigationView] geocoding error for '\(selectedPlan.location)': \(error.localizedDescription)")
        }
    }
}

#Preview {
    HikeNavigationView(plan: .sample)
        .preferredColorScheme(.dark)
}
