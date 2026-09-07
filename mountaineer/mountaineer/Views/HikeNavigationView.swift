import SwiftUI

struct HikeNavigationView: View {
    let plan: HikePlan

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    mapPlaceholder
                    progressStats
                    snapshotButton
                }
                .padding()
            }
            .navigationTitle("Navigation")
        }
    }

    private var mapPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.green.opacity(0.16))
                .frame(height: 280)

            VStack(spacing: 10) {
                Image(systemName: "map.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.blue)
                Text("MapKit route")
                    .font(.headline)
                Text("Your route and current position will appear here on D-Day.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            }
        }
    }

    private var progressStats: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Progress stats")
                .font(.headline)

            HStack {
                ProgressStat(title: "Distance", value: "Not started")
                ProgressStat(title: "Elevation", value: "0 m")
                ProgressStat(title: "ETA", value: "--")
            }
        }
    }

    private var snapshotButton: some View {
        Button {
            // Offline snapshot support will be added with MapKit integration.
        } label: {
            Label("Add Snapshot", systemImage: "camera.fill")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
    }
}

private struct ProgressStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview {
    HikeNavigationView(plan: .sample)
}