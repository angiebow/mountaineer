import Testing
import Foundation
@testable import mountaineer

struct PackingItemTests {
    // MARK: - Shopping sources

    @Test func tokopediaIsAmongTheGeneralSources() {
        #expect(ShoppingSource.general.contains { $0.name == "Tokopedia" })
    }

    @Test func tokopediaComesFirstAsTheMostLikelyPlaceToBuy() {
        // The app's hikes are all in Indonesia, so it should be offered before the
        // international retailers rather than buried after them.
        #expect(ShoppingSource.general.first?.name == "Tokopedia")
    }

    @Test func tokopediaLinkSearchesForTheItemByName() throws {
        let tokopedia = try #require(ShoppingSource.general.first { $0.name == "Tokopedia" })
        let url = try #require(tokopedia.buildURL(forItem: "Hiking boots"))

        #expect(url.host == "www.tokopedia.com")
        #expect(url.path == "/search")

        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.queryItems?.first { $0.name == "q" }?.value == "Hiking boots")
    }

    @Test func tokopediaLinkHandlesItemNamesWithSpecialCharacters() {
        let tokopedia = ShoppingSource.general.first { $0.name == "Tokopedia" }
        // Parentheses and a comma, as in "Socks (multiple pairs)" — must still build a valid URL.
        #expect(tokopedia?.buildURL(forItem: "Socks (multiple pairs)") != nil)
    }

    @Test func tokopediaLinkSortsByReviewsNotTheAdInfluencedDefault() throws {
        // ob=5 is "Ulasan" (most-reviewed) — confirmed live against tokopedia.com's own sort
        // dropdown. Leaving this off falls back to "Paling Sesuai", where paid placements show.
        let tokopedia = try #require(ShoppingSource.general.first { $0.name == "Tokopedia" })
        let url = try #require(tokopedia.buildURL(forItem: "Hiking boots"))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.queryItems?.first { $0.name == "ob" }?.value == "5")
    }

    @Test func onlyTokopediaGetsTheSortOverride() throws {
        // Amazon/REI/Backcountry have no such concept — the extra parameter must not leak onto
        // sources it was never meant for.
        for source in ShoppingSource.general where source.name != "Tokopedia" {
            let url = try #require(source.buildURL(forItem: "Hiking boots"))
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.queryItems?.count == 1, "\(source.name) should only carry the search text")
        }
    }

    // MARK: - Missing items get shopping sources

    @Test func generatedPackingItemsCarryTheGeneralShoppingSources() {
        let plan = HikePlan.sample
        let items = plan.generatePackingList()

        #expect(!items.isEmpty)
        for item in items {
            #expect(item.suggestedSources.map(\.name) == ShoppingSource.general.map(\.name))
        }
    }
}
