import SwiftUI

struct HomeView: View {
    let plan: HikePlan

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerCard
                    statsGrid
                    summaryCard
                    checklistPreview
                }
                .padding()
            }
            .navigationTitle("Mountaineer")
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Upcoming hike")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(plan.name)
                .font(.largeTitle)
                .fontWeight(.bold)

            Label(plan.location, systemImage: "location.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(plan.formattedDate)
                .font(.headline)
                .foregroundStyle(.blue)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            LinearGradient(
                colors: [.blue.opacity(0.2), .mint.opacity(0.15)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var statsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
            StatCard(title: "Difficulty", value: plan.difficulty)
            StatCard(title: "Elevation", value: "\(plan.elevationGain) m")
            StatCard(title: "Duration", value: "\(plan.durationHours) hrs")
            StatCard(title: "Weather", value: "Forecast")
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Trip overview")
                .font(.headline)

            Text(plan.summary)
                .font(.body)
                .foregroundStyle(.secondary)

            Text(plan.weather)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var checklistPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Packing checklist")
                    .font(.headline)

                Spacer()

                Text("\(plan.checklist.filter(\.isPacked).count)/\(plan.checklist.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ForEach(plan.checklist.prefix(4)) { item in
                HStack {
                    Image(systemName: item.isPacked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(item.isPacked ? .green : .gray)

                    Text(item.title)

                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.title3)
                .fontWeight(.semibold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

#Preview {
    HomeView(plan: .sample)
}
