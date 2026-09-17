import SwiftUI

/// Manual hike creation — the other path into `HikeStore.savePlan` besides the
/// assistant's staged/confirmed `scheduleHike` flow. No confirmation gate is needed
/// here the way `PendingHikeStore` gates the model: that gate exists to stop the
/// *model* from saving silently, not to gate hike creation in general — a user
/// tapping through their own native form is already the confirmation.
///
/// Produces a plan in the same "bare" shape `HikesView.confirmPendingHike` creates
/// (name/location/coordinates set; difficulty, length, and elevation gain left at
/// their defaults) — the user fills those in afterward via the same "Edit Hike
/// Details" → "Fetch from OpenStreetMap" flow every other plan already uses.
struct AddHikePlanView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var selectedMountain: KnownMountain?
    @State private var date = Date()

    let onCreate: (HikePlan) -> Void

    private var searchResults: [KnownMountain] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? MountainDatabase.popular : MountainDatabase.fuzzyMatches(for: trimmed, limit: 8)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Mountain") {
                    TextField("Search by name", text: $query)
                        .onChange(of: query) { _, _ in selectedMountain = nil }

                    ForEach(searchResults, id: \.name) { mountain in
                        mountainRow(mountain)
                    }

                    if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, searchResults.isEmpty {
                        customMountainRow
                    }
                }

                Section("Date") {
                    DatePicker("Hike date", selection: $date, displayedComponents: .date)
                        .labelsHidden()
                }
            }
            .navigationTitle("Add a New Hike")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { create() }
                        .disabled(selectedMountain == nil)
                }
            }
        }
    }

    private func mountainRow(_ mountain: KnownMountain) -> some View {
        Button {
            selectedMountain = mountain
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(mountain.name)
                        .foregroundStyle(.primary)
                    Text(mountain.region)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if selectedMountain?.name == mountain.name {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    /// Falls back to the raw typed name when nothing in the ~13.8k-entry database
    /// matches — mirrors `MountainEntityQuery`'s same fallback for the Siri path, so a
    /// genuinely new or obscure trail never hits a dead end.
    private var customMountainRow: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return Button {
            selectedMountain = KnownMountain(name: trimmed, region: "", aliases: [])
        } label: {
            HStack {
                Text("Add \"\(trimmed)\" as a new mountain")
                Spacer()
                if selectedMountain?.name == trimmed {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }

    private func create() {
        guard let selectedMountain else { return }

        let newPlan = HikePlan(
            id: UUID(),
            name: selectedMountain.name,
            location: selectedMountain.region,
            date: date,
            difficulty: "To be assessed",
            elevationGain: 0,
            durationHours: 0,
            weather: "Forecast not loaded",
            summary: "Added manually from the Hikes tab.",
            checklist: [],
            heightMeters: selectedMountain.elevationMeters ?? 0,
            lengthKilometers: 0,
            latitude: selectedMountain.latitude,
            longitude: selectedMountain.longitude
        )

        onCreate(newPlan)
        dismiss()
    }
}

#Preview {
    AddHikePlanView { _ in }
        .preferredColorScheme(.dark)
}
