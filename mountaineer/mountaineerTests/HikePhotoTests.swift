import Testing
import Foundation
import UIKit
@testable import mountaineer

/// The header photo has to be the right mountain, legally usable, and attributed. A wrong photo
/// under a mountain's name is worse than none, so matching is strict.
struct HikePhotoMatchingTests {
    private func article(_ title: String, image: String? = "File.jpg", thumbnail: String? = "https://upload.wikimedia.org/x.jpg") -> WikipediaArticle {
        WikipediaArticle(title: title, imageName: image, thumbnailURL: thumbnail.flatMap { URL(string: $0) })
    }

    @Test func coreNamesStripPrefixesSuffixesAndDisambiguation() {
        #expect(HikePhotoService.coreName("Mount Rinjani Summit") == "rinjani")
        #expect(HikePhotoService.coreName("Gunung Merbabu") == "merbabu")
        #expect(HikePhotoService.coreName("Semeru (volcano)") == "semeru")
        #expect(HikePhotoService.coreName("Halla Mountain") == "halla")
        #expect(HikePhotoService.coreName("Half Dome") == "half dome")
    }

    @Test func theArticleForThisMountainIsChosen() {
        let cores = HikePhotoService.coreNames(forMountainNamed: "Mount Rinjani Summit")
        let chosen = HikePhotoService.bestArticle(in: [article("Lombok"), article("Mount Rinjani"), article("Segara Anak")], matching: cores)

        #expect(chosen?.title == "Mount Rinjani")
    }

    @Test func aNeighbouringPeaksArticleIsNotUsed() {
        let cores = HikePhotoService.coreNames(forMountainNamed: "Mount Rinjani")
        #expect(HikePhotoService.bestArticle(in: [article("Gunung Timanuk"), article("Mount Kondo")], matching: cores) == nil)
    }

    @Test func anArticleThatOnlyMentionsTheNameIsNotUsed() {
        let cores = HikePhotoService.coreNames(forMountainNamed: "Mount Agung")
        #expect(HikePhotoService.bestArticle(in: [article("Agung Rai Museum"), article("Besakih Temple")], matching: cores) == nil)
    }

    @Test func anArticleWithoutAPhotoIsSkipped() {
        let cores = HikePhotoService.coreNames(forMountainNamed: "Mount Merbabu")
        #expect(HikePhotoService.bestArticle(in: [article("Mount Merbabu", image: nil, thumbnail: nil)], matching: cores) == nil)
    }

    @Test func aKnownAliasFindsTheArticleWikipediaTitlesDifferently() {
        // The curated entry is "Halla Mountain" (aliases include "Hallasan"), Wikipedia's title is "Hallasan".
        let cores = HikePhotoService.coreNames(forMountainNamed: "Halla Mountain")
        #expect(HikePhotoService.bestArticle(in: [article("Hallasan")], matching: cores)?.title == "Hallasan")
    }
}

struct HikePhotoLicenseAndCreditTests {
    @Test func permissiveLicensesAreAccepted() {
        for license in ["CC BY-SA 4.0", "CC BY 2.0", "CC BY-SA 3.0", "CC0", "Public domain", "PD-self"] {
            #expect(HikePhotoService.isAcceptableLicense(license), "\(license) should be accepted")
        }
    }

    @Test func restrictiveOrMissingLicensesAreRejected() {
        // NonCommercial and NoDerivatives are out: the header crops and darkens the photo.
        for license in ["CC BY-NC 4.0", "CC BY-ND 2.0", "CC BY-NC-SA 3.0", "Fair use", "All rights reserved", ""] {
            #expect(!HikePhotoService.isAcceptableLicense(license), "\(license) should be rejected")
        }
        #expect(!HikePhotoService.isAcceptableLicense(nil))
    }

    @Test func htmlInTheAuthorFieldIsReducedToPlainText() {
        #expect(HikePhotoService.plainText(fromHTML: #"<a href="//commons.wikimedia.org/wiki/User:Kondephy" title="User:Kondephy">Kondephy</a>"#) == "Kondephy")
        #expect(HikePhotoService.plainText(fromHTML: "<span>Tom &amp; Jerry</span>") == "Tom & Jerry")
    }

    @Test func theCreditNamesTheAuthorAndTheLicense() {
        #expect(HikePhotoService.creditText(artist: #"<a href="x">Kondephy</a>"#, license: "CC BY-SA 4.0") == "Photo: Kondephy · CC BY-SA 4.0")
    }

    @Test func aMissingAuthorFallsBackToCommonsAndALongOneIsShortened() {
        #expect(HikePhotoService.creditText(artist: nil, license: "CC0") == "Photo: Wikimedia Commons · CC0")

        let long = HikePhotoService.creditText(artist: String(repeating: "A", count: 200), license: "CC BY 2.0")
        #expect(long.count < 100)
        #expect(long.contains("…"))
    }
}

struct HikePhotoStoreTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private let credit = HikePhotoCredit(text: "Photo: Kondephy · CC BY-SA 4.0", url: URL(string: "https://commons.wikimedia.org/wiki/File:X.jpg"))

    private func record(_ kind: AutoPhotoRecord.Kind, at date: Date = Date()) -> AutoPhotoRecord {
        AutoPhotoRecord(kind: kind, credit: kind == .wikipedia ? credit : nil, attemptedAt: date)
    }

    @Test func aHikeWithNoPhotoShowsNone() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        #expect(HikePhotoStore.heroPhoto(for: UUID(), in: dir) == nil)
    }

    @Test func aDownloadedPhotoIsShownWithItsCredit() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        HikePhotoStore.saveAutoPhoto(Data("auto".utf8), record: record(.wikipedia), for: id, in: dir)

        let photo = HikePhotoStore.heroPhoto(for: id, in: dir)
        #expect(photo?.imageData == Data("auto".utf8))
        #expect(photo?.credit == credit)
        #expect(photo?.isUserPhoto == false)
    }

    @Test func theUsersOwnPhotoBeatsADownloadedOneAndOwesNoCredit() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        HikePhotoStore.saveAutoPhoto(Data("auto".utf8), record: record(.wikipedia), for: id, in: dir)
        HikePhotoStore.saveUserPhoto(Data("mine".utf8), for: id, in: dir)

        let photo = HikePhotoStore.heroPhoto(for: id, in: dir)
        #expect(photo?.imageData == Data("mine".utf8))
        #expect(photo?.credit == nil)
        #expect(photo?.isUserPhoto == true)
    }

    @Test func removingTheUsersPhotoFallsBackToTheDownloadedOne() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        HikePhotoStore.saveAutoPhoto(Data("auto".utf8), record: record(.wikipedia), for: id, in: dir)
        HikePhotoStore.saveUserPhoto(Data("mine".utf8), for: id, in: dir)
        HikePhotoStore.removeUserPhoto(for: id, in: dir)

        #expect(HikePhotoStore.heroPhoto(for: id, in: dir)?.imageData == Data("auto".utf8))
    }

    @Test func aRecordWhoseImageFileIsGoneCountsAsMissingSoItIsFetchedAgain() throws {
        let dir = try makeDirectory(); defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID()
        HikePhotoStore.saveAutoPhoto(Data("auto".utf8), record: record(.wikipedia), for: id, in: dir)
        try FileManager.default.removeItem(at: dir.appendingPathComponent("\(id.uuidString)-auto.jpg"))

        #expect(HikePhotoStore.autoRecord(for: id, in: dir) == nil)
        #expect(HikePhotoStore.shouldAttemptAutoPhoto(record: HikePhotoStore.autoRecord(for: id, in: dir)))
    }

    @Test func aWikipediaPhotoIsFinalButASatelliteStandInIsRetriedAfterTwoWeeks() {
        let now = Date()
        #expect(HikePhotoStore.shouldAttemptAutoPhoto(record: nil, now: now))
        #expect(!HikePhotoStore.shouldAttemptAutoPhoto(record: record(.wikipedia, at: now.addingTimeInterval(-365 * 86_400)), now: now))
        #expect(!HikePhotoStore.shouldAttemptAutoPhoto(record: record(.satellite, at: now.addingTimeInterval(-1 * 86_400)), now: now))
        #expect(HikePhotoStore.shouldAttemptAutoPhoto(record: record(.satellite, at: now.addingTimeInterval(-15 * 86_400)), now: now))
    }
}

struct HikePhotoResizingTests {
    private func pngData(width: CGFloat, height: CGFloat) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test func aLargePhotoIsScaledDownKeepingItsShape() throws {
        let jpeg = try #require(HikePhotoService.normalizedJPEG(from: pngData(width: 3200, height: 1600)))
        let image = try #require(UIImage(data: jpeg))

        #expect(image.size == CGSize(width: 1600, height: 800))
    }

    @Test func aSmallPhotoIsNeverScaledUp() throws {
        let jpeg = try #require(HikePhotoService.normalizedJPEG(from: pngData(width: 400, height: 200)))
        #expect(UIImage(data: jpeg)?.size == CGSize(width: 400, height: 200))
    }

    @Test func somethingThatIsNotAnImageGivesNoPhoto() {
        #expect(HikePhotoService.normalizedJPEG(from: Data("not an image".utf8)) == nil)
    }
}
