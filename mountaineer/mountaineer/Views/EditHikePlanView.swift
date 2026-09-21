import SwiftUI
import CoreLocation
import PhotosUI

struct EditHikePlanView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var plan: HikePlan
    @State private var heightText: String
    @State private var lengthText: String
    @State private var elevationGainText: String
    @State private var latitudeText: String
    @State private var longitudeText: String
    @State private var fetchedRouteCoordinates: [RouteCoordinate]
    // Set when a route is applied in this session; otherwise the length is whatever is typed.
    @State private var appliedRouteName: String?
    private let originalLengthText: String

    @State private var isFetchingRoute = false
    @State private var routeFetchMessage: String?
    @State private var routeCandidates: [TrailRoute] = []
    @State private var isFetchingElevation = false

    // The user's own photo is staged here and only written when Save is tapped.
    @State private var pickerItem: PhotosPickerItem?
    @State private var userPhotoData: Data?
    @State private var previewImage: UIImage?
    private let originalUserPhotoData: Data?
    private let downloadedPhoto: HikeHeroPhoto?

    let onSave: (HikePlan) -> Void

    init(plan: HikePlan, onSave: @escaping (HikePlan) -> Void) {
        _plan = State(initialValue: plan)
        _heightText = State(initialValue: plan.heightMeters > 0 ? "\(plan.heightMeters)" : "")
        let initialLengthText = plan.lengthKilometers > 0 ? String(plan.lengthKilometers) : ""
        originalLengthText = initialLengthText
        _lengthText = State(initialValue: initialLengthText)
        _elevationGainText = State(initialValue: plan.elevationGain > 0 ? "\(plan.elevationGain)" : "")
        _latitudeText = State(initialValue: plan.latitude.map { String($0) } ?? "")
        _longitudeText = State(initialValue: plan.longitude.map { String($0) } ?? "")
        _fetchedRouteCoordinates = State(initialValue: plan.routeCoordinates)
        let existingUserPhoto = HikePhotoStore.userPhotoData(for: plan.id)
        originalUserPhotoData = existingUserPhoto
        _userPhotoData = State(initialValue: existingUserPhoto)

        let downloaded = HikePhotoStore.autoRecord(for: plan.id).flatMap { record in
            HikePhotoStore.autoPhotoData(for: plan.id).map { HikeHeroPhoto(imageData: $0, credit: record.credit, isUserPhoto: false) }
        }
        downloadedPhoto = downloaded
        _previewImage = State(initialValue: (existingUserPhoto ?? downloaded?.imageData).flatMap { UIImage(data: $0) })

        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Mountain Name") {
                    TextField("Mountain name", text: $plan.name)
                }
                photoSection
                Section("Height") {
                    TextField("Meters above sea level", text: $heightText)
                        .keyboardType(.numberPad)
                }
                Section("Length") {
                    TextField("Trail distance in km", text: $lengthText)
                        .keyboardType(.decimalPad)
                    fetchRouteButton
                    if isFetchingRoute {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Looking up trail routes on OpenStreetMap…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } else if summitCoordinate == nil {
                        Text("Set summit coordinates first.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let routeFetchMessage {
                        Text(routeFetchMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Elevation Gain") {
                    TextField("Meters gained on this route", text: $elevationGainText)
                        .keyboardType(.numberPad)
                    if isFetchingElevation {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Estimating elevation gain from OpenStreetMap route…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Location") {
                    TextField("Location", text: $plan.location)
                }
                Section("Navigation") {
                    TextField("Latitude", text: $latitudeText)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Longitude", text: $longitudeText)
                        .keyboardType(.numbersAndPunctuation)
                }
                Section("Date") {
                    DatePicker("Hike date", selection: $plan.date, displayedComponents: .date)
                        .labelsHidden()
                }
            }
            .navigationTitle("Edit Hike")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(plan.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let jpeg = HikePhotoService.normalizedJPEG(from: data) {
                        userPhotoData = jpeg
                        previewImage = UIImage(data: jpeg)
                    }
                }
            }
            .confirmationDialog(
                "Choose a Trail Route",
                isPresented: routeCandidatesBinding,
                titleVisibility: .visible
            ) {
                ForEach(routeCandidates) { route in
                    Button(routeLabel(route)) {
                        apply(route)
                    }
                }
                Button("Cancel", role: .cancel) { routeCandidates = [] }
            }
        }
    }

    private var photoSection: some View {
        Section("Photo") {
            if let previewImage {
                Image(uiImage: previewImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 140)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Text(photoSourceText)
                .font(.caption)
                .foregroundStyle(.secondary)

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Choose your own photo", systemImage: "photo")
            }

            if userPhotoData != nil {
                Button("Remove my photo", role: .destructive) {
                    userPhotoData = nil
                    pickerItem = nil
                    previewImage = downloadedPhoto.flatMap { UIImage(data: $0.imageData) }
                }
            }
        }
    }

    private var photoSourceText: String {
        if userPhotoData != nil {
            return "Your photo. It replaces any downloaded one."
        }
        if let credit = downloadedPhoto?.credit {
            return credit.text
        }
        return "No photo yet. One is downloaded automatically when the hike is shown, if a good one exists."
    }

    private var routeCandidatesBinding: Binding<Bool> {
        Binding(get: { !routeCandidates.isEmpty }, set: { if !$0 { routeCandidates = [] } })
    }

    private var summitCoordinate: CLLocationCoordinate2D? {
        guard let latitude = plan.latitude, let longitude = plan.longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    private var fetchRouteButton: some View {
        Button {
            fetchRoute()
        } label: {
            Label("Fetch from OpenStreetMap", systemImage: "map")
        }
        .disabled(summitCoordinate == nil || isFetchingRoute)
        .font(.subheadline)
    }

    private func fetchRoute() {
        guard let summitCoordinate else {
            routeFetchMessage = "Set summit coordinates first."
            return
        }

        isFetchingRoute = true
        routeFetchMessage = nil

        Task {
            do {
                let routes = try await TrailRouteService.fetchRoutes(near: summitCoordinate)
                isFetchingRoute = false
                // Only skip the picker for a lone route that actually reaches the summit — the
                // search also returns neighboring peaks' routes, which a single result could be.
                if routes.count == 1, let onlyRoute = routes.first, onlyRoute.distanceFromSummitMeters <= TrailDataService.reachesSummitMeters {
                    apply(onlyRoute)
                } else {
                    routeCandidates = routes
                }
            } catch TrailRouteError.noRouteFound {
                isFetchingRoute = false
                routeFetchMessage = "No OpenStreetMap hiking route found near this summit — enter length manually."
            } catch {
                isFetchingRoute = false
                routeFetchMessage = "Couldn't reach OpenStreetMap — try again in a moment, or enter length manually."
            }
        }
    }

    private func routeLabel(_ route: TrailRoute) -> String {
        var label = "\(route.name) (\(String(format: "%.1f", route.distanceKilometers)) km)"
        if route.distanceFromSummitMeters > TrailDataService.reachesSummitMeters {
            label += " · \(String(format: "%.0f", route.distanceFromSummitMeters / 1000)) km from summit"
        }
        return label
    }

    private func apply(_ route: TrailRoute) {
        lengthText = String(format: "%.1f", route.distanceKilometers)
        fetchedRouteCoordinates = route.coordinates
        appliedRouteName = route.name
        routeFetchMessage = "Using \(route.name) from OpenStreetMap (\(String(format: "%.1f", route.distanceKilometers)) km)."
        routeCandidates = []

        isFetchingElevation = true
        Task {
            do {
                let gain = try await ElevationService.fetchElevationGain(along: route.coordinates)
                elevationGainText = "\(gain)"
                routeFetchMessage = "Using \(route.name) from OpenStreetMap (\(String(format: "%.1f", route.distanceKilometers)) km, ~\(gain) m gain)."
            } catch {
                // Distance and route already applied fine — elevation gain just
                // stays whatever it was (manual entry still works).
            }
            isFetchingElevation = false
        }
    }

    private func save() {
        var updated = plan
        updated.heightMeters = Int(heightText) ?? 0
        updated.lengthKilometers = Double(lengthText) ?? 0
        updated.elevationGain = Int(elevationGainText) ?? 0
        updated.latitude = Double(latitudeText)
        updated.longitude = Double(longitudeText)
        updated.routeCoordinates = fetchedRouteCoordinates
        if let appliedRouteName {
            updated.routeName = appliedRouteName
        } else if lengthText != originalLengthText {
            // A length typed by hand no longer describes the route it used to come from.
            updated.routeName = nil
        }
        if userPhotoData != originalUserPhotoData {
            if let userPhotoData {
                HikePhotoStore.saveUserPhoto(userPhotoData, for: plan.id)
            } else {
                HikePhotoStore.removeUserPhoto(for: plan.id)
            }
        }
        onSave(updated)
        dismiss()
    }
}

#Preview {
    EditHikePlanView(plan: .sample) { _ in }
        .preferredColorScheme(.dark)
}
