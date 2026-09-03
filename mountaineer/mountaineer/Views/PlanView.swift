import SwiftUI

struct PlanView: View {
    let plan: HikePlan

    var body: some View {
        NavigationStack {
            List {
                Section("Trail overview") {
                    LabeledContent("Route", value: plan.name)
                    LabeledContent("Location", value: plan.location)
                    LabeledContent("Date", value: plan.formattedDate)
                    LabeledContent("Difficulty", value: plan.difficulty)
                    LabeledContent("Elevation gain", value: "\(plan.elevationGain) m")
                }

                Section("Preparation") {
                    Text("Build endurance, strengthen legs, and review route conditions before the hike.")
                }
            }
            .navigationTitle("Plan")
        }
    }
}

#Preview {
    PlanView(plan: .sample)
}
