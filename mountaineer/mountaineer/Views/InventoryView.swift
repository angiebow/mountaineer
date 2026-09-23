import SwiftUI

struct InventoryView: View {
    let plan: HikePlan

    @StateObject private var checklistService = ChecklistService()
    @State private var plans: [HikePlan] = []
    @State private var selectedPlanID: UUID?
    @State private var isAddingItem = false
    @State private var newItemTitle = ""
    @State private var newItemCategory = ""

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
                            .padding(.top, 8)
                    }

                    GlassStatBar(
                        value: "\(Int(checklistService.completionPercentage() * 100))%",
                        label: "Packed",
                        icon: "checkmark.seal.fill"
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, plans.count > 1 ? 0 : 8)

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

                    addItemButton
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
                plans = HikeStore.loadPlans()
                if selectedPlanID == nil {
                    selectedPlanID = HikeStore.primaryPlan(in: plans)?.id ?? plan.id
                }
                await loadChecklist(for: selectedPlan)
            }
            .onChange(of: selectedPlanID) { _, _ in
                Task { await loadChecklist(for: selectedPlan) }
            }
            .alert("Add Item", isPresented: $isAddingItem) {
                TextField("Item name", text: $newItemTitle)
                TextField("Category (optional)", text: $newItemCategory)
                Button("Cancel", role: .cancel) {
                    newItemTitle = ""
                    newItemCategory = ""
                }
                Button("Add") {
                    checklistService.addCustomItem(title: newItemTitle, category: newItemCategory)
                    newItemTitle = ""
                    newItemCategory = ""
                }
            }
        }
    }

    private func loadChecklist(for plan: HikePlan) async {
        let forecast = await WeatherService.fetchForecast(for: plan)
        checklistService.generateChecklist(for: plan, weather: forecast)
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
                    ChecklistRowView(
                        item: item,
                        action: { checklistService.toggleItem(item) },
                        onDelete: { checklistService.removeItem(item) }
                    )
                }
            }
        }
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private var addItemButton: some View {
        Button {
            isAddingItem = true
        } label: {
            Label("Add Custom Item", systemImage: "plus.circle.fill")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .tint(Theme.accent)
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
    let onDelete: () -> Void

    /// Not `item.suggestedSources` — custom items the user typed in have none, but should still get
    /// a search link like everything else, so this always falls back to the shared list.
    private var tokopediaURL: URL? {
        (item.suggestedSources.first { $0.name == "Tokopedia" } ?? ShoppingSource.general.first { $0.name == "Tokopedia" })?
            .buildURL(forItem: item.title)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: action) {
                Image(systemName: item.isPacked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isPacked ? Theme.accent : .white.opacity(0.4))
            }
            .buttonStyle(.plain)
            // Lines up with the title's first line instead of the whole multi-line block.
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(.subheadline)
                    .foregroundStyle(.white)
                    .strikethrough(item.isPacked)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: action)

                if item.isWeatherDependent {
                    Text("Weather-dependent")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }

                // Only while it's still missing — once packed there's nothing left to buy.
                if !item.isPacked, let tokopediaURL {
                    Link(destination: tokopediaURL) {
                        Label("Find on Tokopedia", systemImage: "cart.fill")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }

            Spacer()

            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Theme.textSecondary)
            }
            .buttonStyle(.plain)
        }
    }
}

#Preview {
    InventoryView(plan: .sample)
        .preferredColorScheme(.dark)
}
