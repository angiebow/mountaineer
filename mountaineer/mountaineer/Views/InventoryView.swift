import SwiftUI

struct InventoryView: View {
    let plan: HikePlan
    @StateObject private var checklistService = ChecklistService()
    @StateObject private var weatherService = WeatherService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    inventoryHeader
                    progressCard
                    checklistSections
                    missingItemsSection
                }
                .padding()
            }
            .navigationTitle("Inventory")
            .task {
                await weatherService.fetchForecast(for: plan)
                checklistService.generateChecklist(for: plan, weather: weatherService.forecast)
            }
        }
    }

    private var inventoryHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Packing Checklist", systemImage: "backpack.fill")
                .font(.headline)

            Text("Prepare all items for your \(plan.durationHours)-hour hike with \(plan.elevationGain) m elevation gain.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Packing Progress")
                        .font(.headline)

                    Text("\(checklistService.items.filter(\.isPacked).count) of \(checklistService.items.count) items packed")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(Int(checklistService.completionPercentage() * 100))%")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.blue)
            }

            ProgressView(value: checklistService.completionPercentage())
                .tint(.green)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var checklistSections: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Items by category")
                .font(.headline)
                .padding(.horizontal)

            ForEach(sortedCategories(), id: \.self) { category in
                checklistSection(for: category)
            }
        }
    }

    private func checklistSection(for category: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                ForEach(checklistService.itemsByCategory()[category] ?? []) { item in
                    ChecklistRowView(item: item, action: {
                        checklistService.toggleItem(item)
                    })
                }
            }
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var missingItemsSection: some View {
        let missing = checklistService.missingItems()

        return VStack(alignment: .leading, spacing: 12) {
            if !missing.isEmpty {
                Text("Items to acquire")
                    .font(.headline)
                    .padding(.horizontal)

                ForEach(missing) { item in
                    NavigationLink(destination: EcommerceNavigationView(item: item)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)

                                Text(item.category)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    private func sortedCategories() -> [String] {
        Array(checklistService.itemsByCategory().keys).sorted()
    }
}

private struct ChecklistRowView: View {
    let item: PackingItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: item.isPacked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isPacked ? .green : .gray)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .strikethrough(item.isPacked)

                    if item.isWeatherDependent {
                        Text("Weather-dependent")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                Spacer()
            }
            .contentShape(Rectangle())
        }
    }
}

#Preview {
    InventoryView(plan: .sample)
}
