import Foundation
import Testing
@testable import Taption

/// Export-source resolution table for the LumaFusion package: which media a
/// package embeds, under which packaged filename, and which selections are
/// blocked with a message instead of a silent failure.
struct LumaProjectExportSourcePolicyTests {
    private func fileURL(_ path: String) -> URL {
        URL(fileURLWithPath: path)
    }

    // MARK: - Resolution table

    @Test func noMediaLoadedIsBlocked() {
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: nil,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: []
        )
        #expect(resolution == .blocked(.noVideoLoaded))
    }

    @Test func photoLibraryOnlyVideoIsBlocked() {
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: nil,
            photoLibraryVideoIdentifier: "ABCD-1234/L0/001",
            clipSourceURLs: []
        )
        #expect(resolution == .blocked(.photoLibraryOnly))
    }

    @Test func fileImportedVideoWithoutEditClipsPackagesTheSelectedFile() {
        let videoURL = fileURL("/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs/Trip.mov")
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: videoURL,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: []
        )
        #expect(
            resolution == .sources([
                LumaProjectExportMediaSource(packagedFilename: "Trip.mov", url: videoURL)
            ])
        )
    }

    @Test func sameSourceCutsPackageTheFileOnce() {
        let videoURL = fileURL("/Files/Imported/Trip.mov")
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: videoURL,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: [videoURL, videoURL, videoURL]
        )
        guard case .sources(let sources) = resolution else {
            Issue.record("expected resolved sources")
            return
        }
        #expect(sources.count == 1)
        #expect(sources[0].packagedFilename == "Trip.mov")
    }

    @Test func multiSourceTimelinePackagesEveryDistinctFile() {
        let first = fileURL("/Files/A/one.mov")
        let second = fileURL("/Files/B/two.mov")
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: first,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: [first, second, first]
        )
        guard case .sources(let sources) = resolution else {
            Issue.record("expected resolved sources")
            return
        }
        #expect(sources.map(\.packagedFilename) == ["one.mov", "two.mov"])
        #expect(sources.map(\.url) == [first, second])
    }

    @Test func twoDifferentFilesWithTheSameNameKeepDistinctPackagedNames() {
        let first = fileURL("/Files/A/clip.mov")
        let second = fileURL("/Files/B/clip.mov")
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: first,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: [first, second]
        )
        guard case .sources(let sources) = resolution else {
            Issue.record("expected resolved sources")
            return
        }
        #expect(sources.map(\.packagedFilename) == ["clip.mov", "clip-2.mov"])
        #expect(
            LumaProjectExportSourcePolicy.packagedFilename(
                forClipSource: second,
                primaryVideoURL: first,
                in: sources
            ) == "clip-2.mov"
        )
    }

    @Test func photoLibraryClipOnTheTimelineIsBlocked() {
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: fileURL("/Files/A/one.mov"),
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: [
                fileURL("/Files/A/one.mov"),
                URL(string: "ph://ABCD-1234/L0/001")
            ]
        )
        #expect(resolution == .blocked(.photoLibraryClipInTimeline))
    }

    @Test func nilClipSourcesFallBackToThePrimaryVideo() {
        let videoURL = fileURL("/Files/A/one.mov")
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: videoURL,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: [nil, nil]
        )
        guard case .sources(let sources) = resolution else {
            Issue.record("expected resolved sources")
            return
        }
        #expect(sources.count == 1)
        #expect(
            LumaProjectExportSourcePolicy.packagedFilename(
                forClipSource: nil,
                primaryVideoURL: videoURL,
                in: sources
            ) == "one.mov"
        )
    }

    /// The security scope of a Files import lives on the URL object the app
    /// still holds; a re-derived equal-path URL cannot take it. The policy must
    /// hand the exporter the held object.
    @Test func resolutionPrefersTheHeldScopeCarryingURLObject() {
        let heldURL = fileURL("/Files/A/one.mov")
        let rederivedURL = fileURL("/Files/A/./one.mov")
        let resolution = LumaProjectExportSourcePolicy.resolve(
            primaryVideoURL: rederivedURL,
            photoLibraryVideoIdentifier: nil,
            clipSourceURLs: [],
            scopeCarryingURLs: [heldURL]
        )
        guard case .sources(let sources) = resolution else {
            Issue.record("expected resolved sources")
            return
        }
        #expect(sources[0].url == heldURL)
    }

    // MARK: - Preflight

    private func source(_ name: String) -> LumaProjectExportMediaSource {
        LumaProjectExportMediaSource(
            packagedFilename: name,
            url: URL(fileURLWithPath: "/Files/\(name)")
        )
    }

    @Test func preflightPassesWhenEveryMediaFileIsReadableAndSpaceIsFree() {
        let failure = LumaProjectExportPreflight.evaluate(
            sources: [source("one.mov"), source("two.mov")],
            byteCount: { _ in 10_000_000 },
            availableByteCount: 10_000_000_000
        )
        #expect(failure == nil)
    }

    @Test func preflightBlocksAnUnreadableSource() {
        let failure = LumaProjectExportPreflight.evaluate(
            sources: [source("one.mov")],
            byteCount: { _ in nil },
            availableByteCount: 10_000_000_000
        )
        #expect(failure == .unreadableSource(filename: "one.mov"))
    }

    @Test func preflightBlocksMediaOverTheStoreZipEntryLimit() {
        let failure = LumaProjectExportPreflight.evaluate(
            sources: [source("huge.mov")],
            byteCount: { _ in LumaProjectExportPreflight.maximumEntryByteCount + 1 },
            availableByteCount: 100_000_000_000
        )
        #expect(failure == .mediaTooLarge(filename: "huge.mov"))
    }

    @Test func preflightBlocksACombinedPackageOverTheStoreZipLimit() {
        let half = LumaProjectExportPreflight.maximumEntryByteCount / 2 + 1
        let failure = LumaProjectExportPreflight.evaluate(
            sources: [source("one.mov"), source("two.mov")],
            byteCount: { _ in half },
            availableByteCount: 100_000_000_000
        )
        #expect(failure == .packageTooLarge)
    }

    @Test func preflightBlocksWhenFreeSpaceCannotHoldThePackage() {
        let failure = LumaProjectExportPreflight.evaluate(
            sources: [source("one.mov")],
            byteCount: { _ in 4_000_000_000 },
            availableByteCount: 1_000_000_000
        )
        #expect(
            failure == .insufficientFreeSpace(
                requiredByteCount: 4_000_000_000 + LumaProjectExportPreflight.freeSpaceHeadroomByteCount,
                availableByteCount: 1_000_000_000
            )
        )
    }

    @Test func preflightProceedsWhenTheFreeSpaceSampleIsUnavailable() {
        let failure = LumaProjectExportPreflight.evaluate(
            sources: [source("one.mov")],
            byteCount: { _ in 4_000_000_000 },
            availableByteCount: nil
        )
        #expect(failure == nil)
    }

    @Test func readableByteCountReportsNilForAMissingFile() {
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("luma-missing-\(UUID().uuidString).mov")
        #expect(LumaProjectExportPreflight.readableByteCount(at: missingURL) == nil)
    }

    @Test func readableByteCountReportsTheFileSize() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("luma-readable-\(UUID().uuidString).mov")
        try Data(repeating: 7, count: 2048).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(LumaProjectExportPreflight.readableByteCount(at: url) == 2048)
    }
}
