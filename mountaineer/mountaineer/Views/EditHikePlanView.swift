import SwiftUI

struct EditHikePlanView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var plan: HikePlan
    @State private var heightText: String
    @State private var lengthText: String
    @State private var elevationGainText: String
    @State private var latitudeText: String
    @State private var longitudeText: String

    let onSave: (HikePlan) -> Void

    init(plan: HikePlan, onSave: @escaping (HikePlan) -> Void) {
        _plan = State(initialValue: plan)
        _heightText = State(initialValue: plan.heightMeters > 0 ? "\(plan.heightMeters)" : "")
        _lengthText = State(initialValue: plan.lengthKilometers > 0 ? String(plan.lengthKilometers) : "")
        _elevationGainText = State(initialValue: plan.elevationGain > 0 ? "\(plan.elevationGain)" : "")
        _latitudeText = State(initialValue: plan.latitude.map { String($0) } ?? "")
        _longitudeText = State(initialValue: plan.longitude.map { String($0) } ?? "")
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Mountain Name") {
                    TextField("Mountain name", text: $plan.name)
                }
                Section("Height") {
                    TextField("Meters above sea level", text: $heightText)
                        .keyboardType(.numberPad)
                }
                Section("Length") {
                    TextField("Trail distance in km", text: $lengthText)
                        .keyboardType(.decimalPad)
                }
                Section("Elevation Gain") {
                    TextField("Meters gained on this route", text: $elevationGainText)
                        .keyboardType(.numberPad)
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
        }
    }

    private func save() {
        var updated = plan
        updated.heightMeters = Int(heightText) ?? 0
        updated.lengthKilometers = Double(lengthText) ?? 0
        updated.elevationGain = Int(elevationGainText) ?? 0
        updated.latitude = Double(latitudeText)
        updated.longitude = Double(longitudeText)
        onSave(updated)
        dismiss()
    }
}

#Preview {
    EditHikePlanView(plan: .sample) { _ in }
        .preferredColorScheme(.dark)
}
