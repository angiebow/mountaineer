import SwiftUI

struct EcommerceNavigationView: View {
    let item: PackingItem

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    itemCard
                    shoppingLinksSection
                }
                .padding()
            }
            .screenBackground()
            .navigationTitle("Find Item")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var itemCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)

            Label(item.category, systemImage: "tag.fill")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)

            Text("Open a shopping link below to find and purchase this item.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private var shoppingLinksSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where to buy")
                .font(.headline)
                .foregroundStyle(.white)

            VStack(spacing: 10) {
                ForEach(item.suggestedSources, id: \.name) { source in
                    shoppingLink(source: source)
                }
            }
        }
        .darkCardStyle(cornerRadius: Theme.cornerRadiusMedium)
    }

    private func shoppingLink(source: ShoppingSource) -> some View {
        Group {
            if let url = source.buildURL(forItem: item.title) {
                Link(destination: url) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(source.name)
                                .font(.headline)
                                .foregroundStyle(Theme.accent)

                            Text("Search for '\(item.title)'")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }

                        Spacer()

                        Image(systemName: "arrow.up.right")
                            .foregroundStyle(Theme.accent)
                    }
                    .padding()
                    .background(Theme.cardBackgroundElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
    }
}

#Preview {
    EcommerceNavigationView(item: .init(title: "Hiking boots", category: "Clothing", suggestedSources: [
        ShoppingSource(name: "Amazon", urlPath: "https://www.amazon.com/s", category: "General"),
        ShoppingSource(name: "REI", urlPath: "https://www.rei.com/s", category: "Outdoor")
    ]))
}
