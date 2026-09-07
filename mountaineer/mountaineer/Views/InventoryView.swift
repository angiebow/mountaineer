import SwiftUI

struct InventoryView: View {
    let plan: HikePlan
    @StateObject private var checklistService = ChecklistService()
    @StateObject private var weatherService = WeatherService()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HeroHeader(
                        badgeIcon: "backpack.fill",
                        badgeText: "Inventory",
                        title: "Packing Checklist",
                        subtitle: "\(plan.durationHours)h hike · \(plan.elevationGain) m gain",
                        backgroundIcon: "backpack.fill"
                    )

                    GlassStatBar(
                        value: "\(Int(checklistService.completionPercentage() * 100))%",
                        label: "Packed",
                        icon: "checkmark.seal.fill"
                    )
                    .padding(.horizontal, 20)
                    .offset(y: -32)
                    .padding(.bottom, -32)

                    HStack(spacing: 12) {
                        StatTile(
                            title: "Packed",
                            value: "\(checklistService.items.filter(\.isPacked).count)",
                            subtitle: "items ready",
                            icon: "checkmark.circle.fill",
                            tint: Theme.accent
                        )
                        StatTile(
                            title: "Missing",
                            value: "\(checklistService.missingItems().count)",
                            subtitle: "to acquire",
                            icon: "cart.fill",
                            tint: Theme.cardBackgroundElevated
                        )
                    }
                    .padding(.horizontal, 20)

                    checklistSections
                        .padding(.horizontal, 20)

                    missingItemsSection
                        .padding(.horizontal, 20)
                        .padding(.bottom, 20)
                }
            }
            .screenBackground()
            .navigationTitle("Inventory")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                await weatherService.fetchForecast(for: plan)
                checklistService.generateChecklist(for: plan, weather: weatherService.forecast)
            }
        }
    }

    private var checklistSections: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Items by category")
                .font(.title3.weight(.semibold))
                .foregroundStyle(.white)

            ForEach(sortedCategories(), id: \.self) { category in
                checklistSection(for: category)
            }
        }
    }

    private func checklistSection(for category: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)

            VStack(spacing: 8) {
                ForEach(checklistService.itemsByCategory()[category] ?? []) { item in
                    ChecklistRowView(item: item, action: {
                        checklistService.toggleItem(item)
                    })
                }
            }
        }
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private var missingItemsSection: some View {
        let missing = checklistService.missingItems()

        return VStack(alignment: .leading, spacing: 12) {
            if !missing.isEmpty {
                Text("Items to acquire")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)

                ForEach(missing) { item in
                    NavigationLink(destination: EcommerceNavigationView(item: item)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)

                                Text(item.category)
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .darkCardStyle()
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
                    .foregroundStyle(item.isPacked ? Theme.accent : .white.opacity(0.4))

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline)
                        .foregroundStyle(.white)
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
        .preferredColorScheme(.dark)
}
