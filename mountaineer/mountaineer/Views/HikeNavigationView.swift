import SwiftUI
import MapKit
import CoreLocation
import UIKit

struct HikeNavigationView: View {
    let plan: HikePlan

    @StateObject private var locationService = LocationService()
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var destinationCoordinate: CLLocationCoordinate2D?
    @State private var plans: [HikePlan] = []
    @State private var selectedPlanID: UUID?
    /// Whether the map has been framed around the user and the summit for the current hike, so later
    /// location updates don't pull the camera back while the user is looking around.
    @State private var hasFramedUser = false

    @State private var snapshots: [HikeSnapshot] = []
    @State private var isShowingCamera = false
    @State private var snapshotErrorMessage: String?
    @State private var fullScreenSnapshot: HikeSnapshot?
    /// Set by either the gallery's long-press menu or the full-screen viewer's trash button; both
    /// go through the same confirmation before anything is actually deleted.
    @State private var snapshotPendingDelete: HikeSnapshot?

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
                    }

                    mapHero

                    // Unlike the other tabs' decorative hero, this one is a live map that must keep
                    // Apple's legal attribution in its bottom corner visible and tappable, so this
                    // stat bar sits fully below it rather than overlapping its bottom edge.
                    GlassStatBar(
                        value: etaText,
                        label: "ETA to Destination",
                        icon: "clock.fill"
                    )
                    .padding(.horizontal, 20)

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

                    if locationService.authorizationStatus == .notDetermined {
                        enableLocationButton
                            .padding(.horizontal, 20)
                    }

                    snapshotButton
                        .padding(.horizontal, 20)

                    if let snapshotErrorMessage {
                        Text(snapshotErrorMessage)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.horizontal, 20)
                    }

                    if !snapshots.isEmpty {
                        snapshotGallery
                    }
                }
                .padding(.bottom, 20)
            }
            .screenBackground()
            .navigationTitle("Navigation")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                plans = HikeStore.loadPlans()
                if selectedPlanID == nil {
                    selectedPlanID = HikeStore.primaryPlan(in: plans)?.id ?? plan.id
                }
                await geocodeDestinationIfNeeded()
                snapshots = HikeSnapshotStore.snapshots(for: selectedPlan.id)
            }
            .onChange(of: locationService.currentLocation) { _, _ in
                frameUserAndSummit()
            }
            .onChange(of: selectedPlanID) { _, _ in
                destinationCoordinate = nil
                hasFramedUser = false
                Task {
                    await geocodeDestinationIfNeeded()
                    snapshots = HikeSnapshotStore.snapshots(for: selectedPlan.id)
                }
            }
            .fullScreenCover(item: $fullScreenSnapshot) { snapshot in
                SnapshotViewer(
                    snapshot: snapshot,
                    onClose: { fullScreenSnapshot = nil },
                    onRequestDelete: { snapshotPendingDelete = snapshot }
                )
            }
            .alert("Delete Photo?", isPresented: Binding(get: { snapshotPendingDelete != nil }, set: { if !$0 { snapshotPendingDelete = nil } })) {
                Button("Delete", role: .destructive) {
                    if let snapshot = snapshotPendingDelete {
                        deleteSnapshot(snapshot)
                        if fullScreenSnapshot?.id == snapshot.id { fullScreenSnapshot = nil }
                    }
                    snapshotPendingDelete = nil
                }
                Button("Cancel", role: .cancel) { snapshotPendingDelete = nil }
            } message: {
                Text("This can't be undone.")
            }
            .fullScreenCover(isPresented: $isShowingCamera) {
                CameraCaptureView(onCapture: handleCapturedPhoto, onCancel: { isShowingCamera = false })
                    .ignoresSafeArea()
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

    /// The tab's hero: the live map itself, in place of the gradient-and-icon placeholder every
    /// other tab uses, with the hike's name overlaid the same way a real photo would be.
    private var mapHero: some View {
        ZStack(alignment: .bottomLeading) {
            Map(position: $cameraPosition) {
                UserAnnotation()

                if !selectedPlan.routeCoordinates.isEmpty {
                    MapPolyline(coordinates: selectedPlan.routeCoordinates.map(\.coordinate))
                        .stroke(Theme.accent, lineWidth: 3)
                }

                if let destinationCoordinate {
                    if let user = locationService.currentLocation {
                        // As the crow flies; the trail, when there is one, is the solid line.
                        MapPolyline(coordinates: [user.coordinate, destinationCoordinate])
                            .stroke(.white.opacity(0.8), style: StrokeStyle(lineWidth: 2, dash: [6, 6]))
                    }
                    Marker(selectedPlan.name, systemImage: "mountain.2.fill", coordinate: destinationCoordinate)
                        .tint(Theme.accent)
                }
            }
            .mapStyle(.standard(elevation: .realistic))
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }

            // Keeps the title readable over bright map tiles, same treatment HeroHeader gives a photo.
            LinearGradient(
                colors: [.clear, .clear, .black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 6) {
                Text("D-Day Navigation")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text(selectedPlan.location)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 36)
            .allowsHitTesting(false)
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusLarge, style: .continuous))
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
            captureSnapshot()
        } label: {
            Label("Take a Photo", systemImage: "camera.fill")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(Theme.accent)
    }

    private var snapshotGallery: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Saved Snapshots")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(snapshots) { snapshot in
                        snapshotThumbnail(snapshot)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private func snapshotThumbnail(_ snapshot: HikeSnapshot) -> some View {
        Group {
            if let uiImage = UIImage(contentsOfFile: snapshot.fileURL.path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(Theme.cardBackgroundElevated)
            }
        }
        .frame(width: 90, height: 90)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadiusSmall, style: .continuous))
        .onTapGesture { fullScreenSnapshot = snapshot }
        .contextMenu {
            Button("Delete", role: .destructive) { snapshotPendingDelete = snapshot }
        }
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
            let region = MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.3))
            destinationCoordinate = coordinate
            cameraPosition = .region(region)
            frameUserAndSummit()
            return
        }

        let geocoder = CLGeocoder()
        do {
            let placemarks = try await geocoder.geocodeAddressString(selectedPlan.location)
            guard let coordinate = placemarks.first?.location?.coordinate else { return }

            let region = MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.3, longitudeDelta: 0.3))
            destinationCoordinate = coordinate
            cameraPosition = .region(region)
            frameUserAndSummit()
        } catch {
            print("[HikeNavigationView] geocoding error for '\(selectedPlan.location)': \(error.localizedDescription)")
        }
    }

    /// Once both the user's position and the summit are known, shows the two together. Without a
    /// location (not allowed yet, or no fix) the map stays on the summit.
    private func frameUserAndSummit() {
        guard !hasFramedUser, let user = locationService.currentLocation, let destinationCoordinate else { return }

        hasFramedUser = true
        withAnimation {
            cameraPosition = .rect(MapFraming.rect(containing: user.coordinate, destinationCoordinate))
        }
    }

    private func captureSnapshot() {
        // False on hardware with no camera; modern Xcode Simulators report true and hand back a
        // simulated feed instead. Guarding this rather than presenting anyway avoids
        // `UIImagePickerController` failing to appear at all on a device that really has none.
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            snapshotErrorMessage = "No camera is available on this device."
            return
        }
        snapshotErrorMessage = nil
        isShowingCamera = true
    }

    private func handleCapturedPhoto(_ image: UIImage) {
        isShowingCamera = false
        if let saved = HikeSnapshotStore.save(image, for: selectedPlan.id) {
            snapshots.insert(saved, at: 0)
        } else {
            snapshotErrorMessage = "Couldn't save the photo."
        }
    }

    private func deleteSnapshot(_ snapshot: HikeSnapshot) {
        HikeSnapshotStore.delete(snapshot)
        snapshots.removeAll { $0.id == snapshot.id }
    }
}

private struct SnapshotViewer: View {
    let snapshot: HikeSnapshot
    let onClose: () -> Void
    /// Only asks the parent to confirm — the parent owns the actual delete and the shared
    /// confirmation alert, since the gallery's long-press menu needs to trigger the same one.
    let onRequestDelete: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()

            if let uiImage = UIImage(contentsOfFile: snapshot.fileURL.path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
            }

            HStack(spacing: 16) {
                Button(action: onRequestDelete) {
                    Image(systemName: "trash.circle.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                }

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                }
            }
            .padding()
        }
    }
}

#Preview {
    HikeNavigationView(plan: .sample)
        .preferredColorScheme(.dark)
}
