import Foundation
import Testing
@testable import Taption

struct BatchCaptionQueueSourceResolverTests {
    @Test func extensionChoicesGroupCanonicalNamesAndKeepIncomingOrder() throws {
        let conflicts = BatchCaptionQueueSourceResolver.extensionConflicts(
            in: ["clip2.LRF", "clip2.mp4", "가.MOV", "가.lrf", "plain.mp4"],
            existingFilenames: ["CLIP2.MOV", "old-only.lrf", "old-only.mp4"])
        #expect(conflicts.map(\.displayName) == ["clip2", "가"])
        #expect(conflicts[0].options.map(\.fileExtension) == ["lrf", "mp4", "mov"])
        #expect(conflicts[0].options[0].selectedCount == 1 && conflicts[0].options[0].queuedCount == 0)
        #expect(conflicts[0].options[2].selectedCount == 0 && conflicts[0].options[2].queuedCount == 1)
        #expect(conflicts[1].options.map(\.fileExtension) == ["mov", "lrf"])
        #expect(BatchCaptionQueueSourceResolver.extensionConflicts(
            in: ["clip.mp4", "CLIP.MP4"], existingFilenames: ["clip.mp4"]).isEmpty)
    }

    @Test func includesCameraProxyInputsWithoutTreatingUnrelatedFilesAsVideos() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let first = try fixture.add("DJI_0074_D.LRF")
        let second = try fixture.add("nested/DJI_0075_D.lrv")
        let unrelated = try fixture.add("notes.json")
        let discovered = try BatchCaptionQueueSourceResolver.videoURLs(in: fixture.root)
        #expect(discovered == [first, second].map { $0.resolvingSymlinksInPath().standardizedFileURL })
        #expect(BatchCaptionQueueSourceResolver.uniqueVideoURLs([second, unrelated, first]) == [second, first])
        #expect(!PairedFileResolver.isVideoFile(unrelated))
    }

    @Test func recursivelyFindsMoviesInNaturalRelativePathOrderAndSkipsExcludedEntries() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }

        try fixture.add("clip10.mov")
        try fixture.add("clip2.mov")
        try fixture.add("nested/clip1.mp4")
        try fixture.add("nested/clip3.mkv")
        try fixture.add("nested/take_자막.mov")
        try fixture.add("nested/take_자막 (2).mov")
        try fixture.add("nested/take_자막소스.mov")
        try fixture.add("nested/readme.txt")
        try fixture.add(".hidden/secret.mov")
        try fixture.add(".Hidden.mov")
        try fixture.add("Bundle.app/inside.mov")

        let urls = try BatchCaptionQueueSourceResolver.videoURLs(in: fixture.root)

        #expect(urls.map { relativePath($0, root: fixture.root) } == [
            "clip2.mov", "clip10.mov", "nested/clip1.mp4", "nested/clip3.mkv"
        ])
    }

    @Test func acceptsInternalFileSymlinksButSkipsEscapesAndDeduplicatesResolvedSources() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let outside = fixture.root.deletingLastPathComponent()
            .appendingPathComponent("outside-\(UUID().uuidString).mov")
        defer { try? FileManager.default.removeItem(at: outside) }
        try Data().write(to: outside)
        let original = try fixture.add("inside.mov")
        let alias = fixture.root.appendingPathComponent("alias.mov")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: original)
        let escape = fixture.root.appendingPathComponent("escape.mov")
        try FileManager.default.createSymbolicLink(at: escape, withDestinationURL: outside)
        let directoryLink = fixture.root.appendingPathComponent("linked-folder", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: directoryLink, withDestinationURL: fixture.root)

        let scanned = try BatchCaptionQueueSourceResolver.videoURLs(in: fixture.root)
        let selected = BatchCaptionQueueSourceResolver.uniqueVideoURLs([alias, original, outside])

        #expect(scanned == [original.resolvingSymlinksInPath().standardizedFileURL])
        // A directly selected file has its own access grant, so a file outside
        // the recursively scanned folder remains a distinct valid selection.
        #expect(selected.count == 2)
        #expect(selected[0] == alias)
        #expect(selected[1] == outside)
    }

    @Test func folderAccessMatchesAliasesAndNestedInputsButRejectsNeighbouringPrefixAndSymlinkEscape() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let source = try fixture.add("selected/nested/clip.mov")
        let neighbour = try fixture.add("selected-other/clip.mov")
        let selected = fixture.root.appendingPathComponent("selected", isDirectory: true)
        let alias = fixture.root.appendingPathComponent("alias", isDirectory: true)
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: selected)
        let aliasedSource = alias.appendingPathComponent("nested/clip.mov")
        let escape = selected.appendingPathComponent("escape.mov")
        try FileManager.default.createSymbolicLink(at: escape, withDestinationURL: neighbour)

        #expect(BatchCaptionQueueSourceResolver.sameFolder(selected, alias))
        #expect(BatchCaptionQueueSourceResolver.folder(selected, coversSource: aliasedSource))
        #expect(BatchCaptionQueueSourceResolver.folder(alias, coversSource: source))
        #expect(!BatchCaptionQueueSourceResolver.folder(selected, coversSource: neighbour))
        #expect(!BatchCaptionQueueSourceResolver.folder(selected, coversSource: escape))
    }

    @Test func directSelectionPreservesOrderAndExcludesUnsupportedAndGeneratedMovies() throws {
        let fixture = try Fixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let first = try fixture.add("first.MOV")
        let second = try fixture.add("second.mp4")
        let subtitle = try fixture.add("second_자막.MOV")
        let unsupported = try fixture.add("captions.srt")

        #expect(BatchCaptionQueueSourceResolver.uniqueVideoURLs([
            second, subtitle, unsupported, first, second
        ]) == [second, first])
        #expect(BatchCaptionQueueSourceResolver.isGeneratedSubtitleMovie(subtitle))
        #expect(BatchCaptionQueueSourceResolver.isGeneratedSubtitleMovie(
            fixture.root.appendingPathComponent("film_자막 (12).mov")
        ))
        #expect(!BatchCaptionQueueSourceResolver.isGeneratedSubtitleMovie(
            fixture.root.appendingPathComponent("film_자막소스 (2).mov")
        ))
    }

    @Test func persistedSourceFingerprintAcceptsOnlyTheDarwinPrivateVarAlias() {
        let original = "file:/var/mobile/Containers/Data/Application/source/Documents/take.LRF:32392801:1781846660.0"
        let alias = "file:/private/var/mobile/Containers/Data/Application/source/Documents/take.LRF:32392801:1781846660.0"
        #expect(BatchCaptionQueueSourceFingerprint.matches(original, alias))
        #expect(BatchCaptionQueueSourceFingerprint.matches(alias, original))
        #expect(BatchCaptionQueueSourceFingerprint.canonical(alias) == original)
        #expect(!BatchCaptionQueueSourceFingerprint.matches(original, alias.replacingOccurrences(of: "32392801", with: "32392802")))
        #expect(!BatchCaptionQueueSourceFingerprint.matches(original, alias.replacingOccurrences(of: "1781846660.0", with: "1781846661.0")))
        #expect(!BatchCaptionQueueSourceFingerprint.matches(original, alias.replacingOccurrences(of: "take.LRF", with: "other.LRF")))
        #expect(!BatchCaptionQueueSourceFingerprint.matches(original, alias.replacingOccurrences(of: "/source/", with: "/different-source/")))
    }

    @Test func sourceFingerprintAliasNormalizationLeavesPhotosAndOtherPrefixesExact() {
        for value in ["photos:asset:1781846660.0:34.667:1280x720", "file:/private/variant/take.LRF:1:2", "file:/private/various/take.LRF:1:2", "file:/tmp/take.LRF:1:2"] {
            #expect(BatchCaptionQueueSourceFingerprint.canonical(value) == value)
        }
        #expect(!BatchCaptionQueueSourceFingerprint.matches("photos:first:1:2:1280x720", "photos:second:1:2:1280x720"))
        #expect(!BatchCaptionQueueSourceFingerprint.matches("file:/var/take.LRF:1:2", "file:/private/variant/take.LRF:1:2"))
    }

    private struct Fixture {
        let root: URL

        init() throws {
            root = FileManager.default.temporaryDirectory
                .appendingPathComponent("batch-caption-source-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        @discardableResult
        func add(_ relativePath: String) throws -> URL {
            let url = root.appendingPathComponent(relativePath)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if url.lastPathComponent == "Bundle.app" {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            } else {
                try Data().write(to: url)
            }
            return url
        }
    }

    private func relativePath(_ url: URL, root: URL) -> String {
        let resolvedRoot = root.resolvingSymlinksInPath().standardizedFileURL
        let resolvedURL = url.resolvingSymlinksInPath().standardizedFileURL
        return String(resolvedURL.path.dropFirst(resolvedRoot.path.count + 1))
    }
}
