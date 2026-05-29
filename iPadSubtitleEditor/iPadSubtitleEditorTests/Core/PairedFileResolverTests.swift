import Foundation
import Testing
@testable import iPadSubtitleEditor

struct PairedFileResolverTests {
    @Test func selectingVideoAlsoFindsMatchingSRT() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "sample.mp4")
        let srtURL = directory.appending(path: "sample.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingSRTAlsoFindsMatchingVideo() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "clip.MP4")
        let srtURL = directory.appending(path: "clip.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [srtURL])

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingSRTPrefersDesktopMediaExtensionPriority() throws {
        let directory = try temporaryDirectory()
        let srtURL = directory.appending(path: "scene.srt")
        let movURL = directory.appending(path: "scene.mov")
        let mp4URL = directory.appending(path: "scene.mp4")
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())
        FileManager.default.createFile(atPath: movURL.path(), contents: Data())
        FileManager.default.createFile(atPath: mp4URL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [srtURL])

        #expect(resolved == [srtURL, mp4URL])
    }

    @Test func selectingVideoAlsoFindsUppercaseSRT() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "recording.mov")
        let srtURL = directory.appending(path: "recording.SRT")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingSRTFindsUppercaseVideoWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "camera_clip.MP4")
        let srtURL = directory.appending(path: "camera_clip.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [srtURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingVideoFindsUppercaseSRTWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "camera_clip.mov")
        let srtURL = directory.appending(path: "camera_clip.SRT")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [videoURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingTextFileAlsoFindsMatchingVideo() throws {
        let directory = try temporaryDirectory()
        let textURL = directory.appending(path: "story.txt")
        let videoURL = directory.appending(path: "story.mp4")
        FileManager.default.createFile(atPath: textURL.path(), contents: Data())
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [textURL])

        #expect(resolved == [textURL, videoURL])
    }

    @Test func selectingTextFileFindsUppercaseVideoWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let textURL = directory.appending(path: "scene.txt")
        let videoURL = directory.appending(path: "scene.MP4")
        FileManager.default.createFile(atPath: textURL.path(), contents: Data())
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [textURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [textURL, videoURL])
    }

    @Test func selectingTextFileFindsPreferredVideoExtension() throws {
        let directory = try temporaryDirectory()
        let textURL = directory.appending(path: "lecture.txt")
        let movURL = directory.appending(path: "lecture.mov")
        let mp4URL = directory.appending(path: "lecture.mp4")
        FileManager.default.createFile(atPath: textURL.path(), contents: Data())
        FileManager.default.createFile(atPath: movURL.path(), contents: Data())
        FileManager.default.createFile(atPath: mp4URL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [textURL])

        #expect(resolved == [textURL, mp4URL])
    }

    @Test func selectingDesktopVideoExtensionAlsoFindsMatchingSRTByTitle() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "lecture.mkv")
        let srtURL = directory.appending(path: "lecture.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func doesNotDuplicateWhenBothFilesAreAlreadySelected() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "pair.mov")
        let srtURL = directory.appending(path: "pair.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL, srtURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func securityScopeCandidatesIncludeSelectedFilesAndParentFolders() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "secured_pair.mp4")
        let srtURL = directory.appending(path: "secured_pair.srt")

        let candidates = PairedFileResolver.securityScopeCandidates(for: [videoURL, srtURL])

        #expect(candidates == [videoURL, directory, srtURL])
    }

    @Test func keepsSingleSelectionWhenNoMatchingPairExists() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "solo.mp4")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL])
    }

    @Test func projectFileIsNotTreatedAsVideoCompanion() throws {
        let directory = try temporaryDirectory()
        let projectURL = directory.appending(path: "sample.aissproj")
        let srtURL = directory.appending(path: "sample.srt")
        FileManager.default.createFile(atPath: projectURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [projectURL])

        #expect(PairedFileResolver.isAISSProjectFile(projectURL))
        #expect(!PairedFileResolver.isVideoFile(projectURL))
        #expect(resolved == [projectURL])
    }

    @Test func plainTextDetectionIncludesTxtButExcludesSrtAndVideo() throws {
        let directory = try temporaryDirectory()
        let textURL = directory.appending(path: "script.txt")
        let srtURL = directory.appending(path: "script.srt")
        let videoURL = directory.appending(path: "script.mp4")
        FileManager.default.createFile(atPath: textURL.path(), contents: Data())
        FileManager.default.createFile(atPath: srtURL.path(), contents: Data())
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())

        #expect(PairedFileResolver.isPlainTextFile(textURL))
        #expect(!PairedFileResolver.isPlainTextFile(srtURL))
        #expect(!PairedFileResolver.isPlainTextFile(videoURL))
    }

    private func temporaryDirectory() throws -> URL {
        let base = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
}

private final class DirectoryListingBlockedFileManager: FileManager {
    override func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        throw CocoaError(.fileReadNoPermission)
    }
}
