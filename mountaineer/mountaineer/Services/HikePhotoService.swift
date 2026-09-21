import Foundation
import MapKit
import UIKit

enum HikePhotoServiceError: Error {
    case requestFailed
}

struct WikipediaArticle: Equatable {
    let title: String
    let imageName: String?
    let thumbnailURL: URL?
}

/// Finds a real picture for a hike's header. In order: a Wikipedia article's lead photo (when a
/// permissively licensed one exists), else a satellite image of the summit. The user's own
/// photo, which beats both, lives in `HikePhotoStore` and never needs this.
///
/// Measured before building: an article with a lead photo exists for about 91% of the curated
/// peaks and essentially none of the obscure ones, which is why the satellite fallback exists.
/// Wikipedia throttles bursts (HTTP 429), so this makes at most one lookup per hike, gated by
/// `HikePhotoStore.shouldAttemptAutoPhoto`, and never bulk-fetches.
enum HikePhotoService {
    private static let userAgent = "Mountaineer/1.0 (iOS hiking companion app; personal project)"
    private static var inFlight: [UUID: Task<Void, Never>] = [:]

    /// Fetches and stores a photo for `plan` if it doesn't have one yet. Safe to call every time
    /// the plan is shown: it does nothing when a photo exists or the plan can't be looked up. A
    /// network failure records nothing, so the next visit tries again.
    ///
    /// The lookup runs as its own task rather than inside the caller's: `ContentView` rebuilds
    /// the whole tab view on every scene activation and every plan change, which cancels the
    /// caller a moment after it starts, so a lookup tied to the caller never finished. A caller
    /// that arrives while one is running joins it instead of skipping it or starting a second.
    static func ensureAutoPhoto(for plan: HikePlan) async {
        if let running = inFlight[plan.id] {
            await running.value
            return
        }

        guard HikePhotoStore.shouldAttemptAutoPhoto(record: HikePhotoStore.autoRecord(for: plan.id)),
              let latitude = plan.latitude, let longitude = plan.longitude else {
            return
        }

        let lookup = Task { await fetchAndStoreAutoPhoto(planID: plan.id, name: plan.name, latitude: latitude, longitude: longitude) }
        inFlight[plan.id] = lookup
        await lookup.value
        inFlight[plan.id] = nil
    }

    private static func fetchAndStoreAutoPhoto(planID: UUID, name: String, latitude: Double, longitude: Double) async {
        do {
            if let photo = try await wikipediaPhoto(forMountainNamed: name, latitude: latitude, longitude: longitude) {
                HikePhotoStore.saveAutoPhoto(
                    photo.data,
                    record: AutoPhotoRecord(kind: .wikipedia, credit: photo.credit, attemptedAt: Date()),
                    for: planID
                )
                return
            }
        } catch {
            return
        }

        if let data = await satelliteImageData(latitude: latitude, longitude: longitude) {
            HikePhotoStore.saveAutoPhoto(
                data,
                // The snapshot has the Apple Maps mark burned into a corner, but the header crops the
                // image and can cut it off, so credit it in the caption as well.
                record: AutoPhotoRecord(kind: .satellite, credit: HikePhotoCredit(text: "Imagery © Apple Maps", url: nil), attemptedAt: Date()),
                for: planID
            )
        }
    }

    // MARK: - Wikipedia

    /// nil means the lookup completed and there's no usable photo; a thrown error means it
    /// couldn't be completed (offline, throttled) and should be retried later.
    static func wikipediaPhoto(forMountainNamed name: String, latitude: Double, longitude: Double) async throws -> (data: Data, credit: HikePhotoCredit)? {
        let articles = try await nearbyArticles(latitude: latitude, longitude: longitude)
        guard let article = bestArticle(in: articles, matching: coreNames(forMountainNamed: name)),
              let imageName = article.imageName, let thumbnailURL = article.thumbnailURL,
              let file = try await commonsFileInfo(named: imageName),
              isAcceptableLicense(file.license) else {
            return nil
        }

        let data = try await download(thumbnailURL)
        guard UIImage(data: data) != nil else { return nil }

        return (data, HikePhotoCredit(text: creditText(artist: file.artist, license: file.license ?? ""), url: file.pageURL))
    }

    private static func nearbyArticles(latitude: Double, longitude: Double) async throws -> [WikipediaArticle] {
        let response: GeoSearchResponse = try await fetchJSON(host: "en.wikipedia.org", items: [
            "action": "query", "generator": "geosearch", "ggscoord": "\(latitude)|\(longitude)",
            "ggsradius": "10000", "ggslimit": "25", "prop": "pageimages", "piprop": "name|thumbnail",
            "pithumbsize": "1200", "format": "json", "formatversion": "2"
        ])

        return (response.query?.pages ?? [])
            .sorted { ($0.index ?? .max) < ($1.index ?? .max) }
            .map { WikipediaArticle(title: $0.title, imageName: $0.pageimage, thumbnailURL: $0.thumbnail.flatMap { URL(string: $0.source) }) }
    }

    private struct CommonsFile {
        let license: String?
        let artist: String?
        let pageURL: URL?
    }

    /// nil when the file isn't on Commons (a locally uploaded, possibly non-free, image).
    private static func commonsFileInfo(named fileName: String) async throws -> CommonsFile? {
        let response: ImageInfoResponse = try await fetchJSON(host: "commons.wikimedia.org", items: [
            "action": "query", "titles": "File:\(fileName)", "prop": "imageinfo", "iiprop": "extmetadata|url",
            "iiextmetadatafilter": "LicenseShortName|Artist", "format": "json", "formatversion": "2"
        ])

        guard let page = response.query?.pages.first, page.missing != true, let info = page.imageinfo?.first else {
            return nil
        }
        return CommonsFile(
            license: info.extmetadata?["LicenseShortName"]?.value,
            artist: info.extmetadata?["Artist"]?.value,
            pageURL: info.descriptionurl.flatMap { URL(string: $0) }
        )
    }

    private static func fetchJSON<T: Decodable>(host: String, items: [String: String]) async throws -> T {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/w/api.php"
        components.queryItems = items.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components.url else { throw HikePhotoServiceError.requestFailed }

        let data = try await download(url)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw HikePhotoServiceError.requestFailed
        }
    }

    private static func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 25

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw HikePhotoServiceError.requestFailed }
            return data
        } catch {
            throw HikePhotoServiceError.requestFailed
        }
    }

    // MARK: - Satellite

    static func satelliteImageData(latitude: Double, longitude: Double) async -> Data? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: 0.04, longitudeDelta: 0.06)
        )
        options.size = CGSize(width: 900, height: 600)
        options.preferredConfiguration = MKImageryMapConfiguration()

        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        return normalizedJPEG(from: snapshot.image)
    }

    // MARK: - The user's own photo

    /// Scales a picked photo down (long edge at most `maxDimension`) and re-encodes it as JPEG,
    /// so a 48-megapixel original isn't stored to be drawn in a 300-point header.
    static func normalizedJPEG(from data: Data, maxDimension: CGFloat = 1600) -> Data? {
        UIImage(data: data).flatMap { normalizedJPEG(from: $0, maxDimension: maxDimension) }
    }

    static func normalizedJPEG(from image: UIImage, maxDimension: CGFloat = 1600) -> Data? {
        guard image.size.width > 0, image.size.height > 0 else { return nil }

        let longEdge = max(image.size.width, image.size.height)
        let scale = min(1, maxDimension / longEdge)
        let target = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format)
            .jpegData(withCompressionQuality: 0.85) { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    }

    // MARK: - Pure helpers (tested)

    /// The name a mountain is matched on: lowercase, accents folded, "Mount"/"Gunung"/… and
    /// "(volcano)"/"Summit"/… stripped, so "Mount Rinjani Summit" and the article "Mount Rinjani"
    /// both become "rinjani".
    static func coreName(_ raw: String) -> String {
        var text = raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        text = text.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)

        for prefix in ["mount ", "mt. ", "mt ", "gunung ", "gunong ", "mont ", "monte ", "kawah ", "doi "] where text.hasPrefix(prefix) {
            text.removeFirst(prefix.count)
            break
        }
        for suffix in [" volcano", " mountain", " peak", " summit"] where text.hasSuffix(suffix) {
            text.removeLast(suffix.count)
            break
        }
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The plan's name plus, when it's a known mountain, its canonical name and aliases
    /// (Wikipedia calls Halla Mountain "Hallasan").
    static func coreNames(forMountainNamed name: String) -> Set<String> {
        var names = [name]
        if let known = MountainDatabase.mountain(named: name) {
            names += [known.name] + known.aliases
        }
        return Set(names.map(coreName).filter { $0.count >= 3 })
    }

    /// The nearby article that *is* this mountain, not merely mentions it. Requires the article's
    /// core name to equal one of the mountain's, rather than "contains": a photo of "Agung Rai
    /// Museum" captioned as Mount Agung is worse than showing no photo.
    static func bestArticle(in articles: [WikipediaArticle], matching cores: Set<String>) -> WikipediaArticle? {
        articles.first { article in
            article.imageName != nil && article.thumbnailURL != nil && cores.contains(coreName(article.title))
        }
    }

    /// Permissive licences only. NonCommercial and NoDerivatives are rejected: the header crops
    /// and darkens the photo, which is an adaptation.
    static func isAcceptableLicense(_ license: String?) -> Bool {
        guard let name = license?.trimmingCharacters(in: .whitespaces).lowercased(), !name.isEmpty else { return false }
        if name.contains("-nc") || name.contains("-nd") || name.contains(" nc") || name.contains(" nd") { return false }
        return name.hasPrefix("cc by") || name.hasPrefix("cc-by") || name.hasPrefix("cc0")
            || name.hasPrefix("public domain") || name.hasPrefix("pd")
    }

    /// Commons stores the author as an HTML fragment; reduce it to plain text.
    static func plainText(fromHTML html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'", "&nbsp;": " "]
        for (entity, character) in entities {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func creditText(artist: String?, license: String) -> String {
        var author = plainText(fromHTML: artist ?? "")
        if author.count > 60 { author = String(author.prefix(60)).trimmingCharacters(in: .whitespaces) + "…" }
        let who = author.isEmpty ? "Wikimedia Commons" : author
        return license.isEmpty ? "Photo: \(who)" : "Photo: \(who) · \(license)"
    }

    // MARK: - Response shapes

    private struct GeoSearchResponse: Decodable {
        let query: Query?

        struct Query: Decodable { let pages: [Page] }
        struct Page: Decodable {
            let title: String
            let index: Int?
            let pageimage: String?
            let thumbnail: Thumbnail?
        }
        struct Thumbnail: Decodable { let source: String }
    }

    private struct ImageInfoResponse: Decodable {
        let query: Query?

        struct Query: Decodable { let pages: [Page] }
        struct Page: Decodable {
            let missing: Bool?
            let imageinfo: [Info]?
        }
        struct Info: Decodable {
            let descriptionurl: String?
            let extmetadata: [String: Metadata]?
        }
        /// A metadata value is normally a string; tolerate anything else as "absent".
        struct Metadata: Decodable {
            let value: String?
            enum CodingKeys: String, CodingKey { case value }
            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                value = try? container.decode(String.self, forKey: .value)
            }
        }
    }
}
