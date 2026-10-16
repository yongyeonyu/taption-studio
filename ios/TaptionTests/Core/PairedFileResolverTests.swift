import Foundation
import Testing
@testable import Taption

struct PairedFileResolverTests {
    @Test func selectingVideoAlsoFindsMatchingSRT() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "sample.mp4")
        let srtURL = directory.appending(path: "sample.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingVideoKeepsCompanionBridgeMappedToSelectedVideo() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "sample.mp4")
        let srtURL = directory.appending(path: "sample.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolution = PairedFileResolver.expandedImportResolution(for: [videoURL])

        #expect(resolution.urls == [videoURL, srtURL])
        #expect(
            resolution.accessBridgeURLByFileKey[PairedFileResolver.normalizedFileKey(for: videoURL)] == videoURL
        )
        #expect(
            resolution.accessBridgeURLByFileKey[PairedFileResolver.normalizedFileKey(for: srtURL)] == videoURL
        )
    }

    @Test func selectingSRTAlsoFindsMatchingVideo() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "clip.MP4")
        let srtURL = directory.appending(path: "clip.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [srtURL])

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingSRTPrefersDesktopMediaExtensionPriority() throws {
        let directory = try temporaryDirectory()
        let srtURL = directory.appending(path: "scene.srt")
        let movURL = directory.appending(path: "scene.mov")
        let mp4URL = directory.appending(path: "scene.mp4")
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())
        FileManager.default.createFile(atPath: movURL.path, contents: Data())
        FileManager.default.createFile(atPath: mp4URL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [srtURL])

        #expect(resolved == [srtURL, mp4URL])
    }

    @Test func selectingVideoAlsoFindsUppercaseSRT() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "recording.mov")
        let srtURL = directory.appending(path: "recording.SRT")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingSRTFindsUppercaseVideoWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "camera_clip.MP4")
        let srtURL = directory.appending(path: "camera_clip.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [srtURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingSRTFindsDirectSiblingWithoutFileCoordination() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "camera_clip.mp4")
        let srtURL = directory.appending(path: "camera_clip.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [srtURL],
            fileManager: DirectoryListingBlockedFileManager(),
            allowsFileCoordination: false
        )

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingSRTFindsVideoWhenPathExistenceAndDirectoryListingAreUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "ipad_pair.mp4")
        let srtURL = directory.appending(path: "ipad_pair.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [srtURL],
            fileManager: PathExistenceAndDirectoryListingBlockedFileManager()
        )

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingVideoFindsUppercaseSRTWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "camera_clip.mov")
        let srtURL = directory.appending(path: "camera_clip.SRT")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [videoURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingVideoFindsSRTWhenPathExistenceAndDirectoryListingAreUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "ipad_video_pair.MP4")
        let srtURL = directory.appending(path: "ipad_video_pair.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [videoURL],
            fileManager: PathExistenceAndDirectoryListingBlockedFileManager()
        )

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingDecoratedSRTAlsoFindsCanonicalVideo() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [srtURL])

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingDecoratedSRTFindsCanonicalVideoWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [srtURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [srtURL, videoURL])
    }

    @Test func selectingDecoratedSRTPrefersPlainCanonicalVideoOverDecoratedDerivedVideos() throws {
        let directory = try temporaryDirectory()
        let rawVideoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let burnedVideoURL = directory.appending(path: "DJI_20260217224203_0075_D_자막입힘.mp4")
        let sourceVideoURL = directory.appending(path: "DJI_20260217224203_0075_D.srt_자막소스.mov")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: rawVideoURL.path, contents: Data())
        FileManager.default.createFile(atPath: burnedVideoURL.path, contents: Data())
        FileManager.default.createFile(atPath: sourceVideoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [srtURL])

        #expect(resolved == [srtURL, rawVideoURL])
    }

    @Test func selectingDecoratedSRTPreservesListedCompanionURLForSecurityScopedAccess() {
        let selectedSRTURL = URL(string: "file:///var/mobile/Containers/Shared/AppGroup/DJI_20260217224203_0075_D_%EC%98%81%EC%96%B4_%ED%99%94%EC%9E%90.srt")!
        let listedVideoURL = URL(string: "file:///private/var/mobile/Containers/Shared/AppGroup/DJI_20260217224203_0075_D.MP4")!

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [selectedSRTURL],
            fileManager: FixedDirectoryContentsFileManager(contents: [listedVideoURL])
        )

        #expect(resolved == [selectedSRTURL, listedVideoURL])
    }

    @Test func selectingCanonicalVideoAndDecoratedSRTKeepsExplicitSubtitleURLObject() {
        let selectedVideoURL = URL(string: "file:///var/mobile/Containers/Shared/AppGroup/DJI_20260217224203_0075_D.MP4")!
        let selectedSRTURL = URL(string: "file:///var/mobile/Containers/Shared/AppGroup/DJI_20260217224203_0075_D_%EC%98%81%EC%96%B4_%ED%99%94%EC%9E%90.srt")!
        let listedSRTURL = URL(string: "file:///private/var/mobile/Containers/Shared/AppGroup/DJI_20260217224203_0075_D_%EC%98%81%EC%96%B4_%ED%99%94%EC%9E%90.srt")!

        let resolution = PairedFileResolver.expandedImportResolution(
            for: [selectedVideoURL, selectedSRTURL],
            fileManager: FixedDirectoryContentsFileManager(contents: [listedSRTURL])
        )

        #expect(resolution.urls == [selectedVideoURL, selectedSRTURL])
        #expect(
            resolution.accessBridgeURLByFileKey[PairedFileResolver.normalizedFileKey(for: selectedSRTURL)] == selectedSRTURL
        )
    }

    @Test func decoratedSRTAndCanonicalVideoShareCompanionGroupKey() {
        let srtURL = URL(fileURLWithPath: "/tmp/DJI_20260217224203_0075_D_영어_화자.srt")
        let videoURL = URL(fileURLWithPath: "/tmp/DJI_20260217224203_0075_D.MP4")

        #expect(PairedFileResolver.companionGroupKey(for: srtURL) == "dji_20260217224203_0075_d")
        #expect(PairedFileResolver.companionGroupKey(for: videoURL) == "dji_20260217224203_0075_d")
    }

    @Test func selectingVideoAlsoFindsDecoratedFinalSRTWhenExactSubtitleIsMissing() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "X5_시승기_전반.MP4")
        let srtURL = directory.appending(path: "X5_시승기_전반_완성.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingVideoFindsDecoratedSRTWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "X5_시승기_전반.MP4")
        let srtURL = directory.appending(path: "X5_시승기_전반_완성.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(
            for: [videoURL],
            fileManager: DirectoryListingBlockedFileManager()
        )

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func selectingVideoFindsTwoTokenDecoratedSRTWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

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
        FileManager.default.createFile(atPath: textURL.path, contents: Data())
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [textURL])

        #expect(resolved == [textURL, videoURL])
    }

    @Test func selectingTextFileFindsUppercaseVideoWhenDirectoryListingIsUnavailable() throws {
        let directory = try temporaryDirectory()
        let textURL = directory.appending(path: "scene.txt")
        let videoURL = directory.appending(path: "scene.MP4")
        FileManager.default.createFile(atPath: textURL.path, contents: Data())
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())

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
        FileManager.default.createFile(atPath: textURL.path, contents: Data())
        FileManager.default.createFile(atPath: movURL.path, contents: Data())
        FileManager.default.createFile(atPath: mp4URL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [textURL])

        #expect(resolved == [textURL, mp4URL])
    }

    @Test func selectingDesktopVideoExtensionAlsoFindsMatchingSRTByTitle() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "lecture.mkv")
        let srtURL = directory.appending(path: "lecture.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL, srtURL])
    }

    @Test func doesNotDuplicateWhenBothFilesAreAlreadySelected() throws {
        let directory = try temporaryDirectory()
        let videoURL = directory.appending(path: "pair.mov")
        let srtURL = directory.appending(path: "pair.srt")
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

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
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [videoURL])

        #expect(resolved == [videoURL])
    }

    @Test func projectFileIsNotTreatedAsVideoCompanion() throws {
        let directory = try temporaryDirectory()
        let projectURL = directory.appending(path: "sample.finalier")
        let srtURL = directory.appending(path: "sample.srt")
        FileManager.default.createFile(atPath: projectURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())

        let resolved = PairedFileResolver.expandedImportURLs(for: [projectURL])

        #expect(PairedFileResolver.isFinalierPackageFile(projectURL))
        #expect(!PairedFileResolver.isVideoFile(projectURL))
        #expect(resolved == [projectURL])
    }

    @Test func fcpxmlFileIsClassifiedAsProjectNotVideoOrText() throws {
        let directory = try temporaryDirectory()
        let fcpxmlURL = directory.appending(path: "sample.fcpxml")
        FileManager.default.createFile(atPath: fcpxmlURL.path, contents: Data())

        // A Taption-authored .fcpxml opens as a project — it must not be
        // misrouted as a video companion or (since fcpxml conforms to XML→text)
        // as a plain-text document.
        #expect(PairedFileResolver.isFCPXMLFile(fcpxmlURL))
        #expect(!PairedFileResolver.isFinalierPackageFile(fcpxmlURL))
        #expect(!PairedFileResolver.isVideoFile(fcpxmlURL))
        #expect(!PairedFileResolver.isPlainTextFile(fcpxmlURL))
        #expect(!PairedFileResolver.isSRTFile(fcpxmlURL))
    }

    @Test func plainTextDetectionIncludesTxtButExcludesSrtAndVideo() throws {
        let directory = try temporaryDirectory()
        let textURL = directory.appending(path: "script.txt")
        let srtURL = directory.appending(path: "script.srt")
        let videoURL = directory.appending(path: "script.mp4")
        FileManager.default.createFile(atPath: textURL.path, contents: Data())
        FileManager.default.createFile(atPath: srtURL.path, contents: Data())
        FileManager.default.createFile(atPath: videoURL.path, contents: Data())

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

private final class PathExistenceAndDirectoryListingBlockedFileManager: FileManager {
    override func fileExists(atPath path: String) -> Bool {
        false
    }

    override func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        throw CocoaError(.fileReadNoPermission)
    }
}

private final class FixedDirectoryContentsFileManager: FileManager {
    private let contents: [URL]

    init(contents: [URL]) {
        self.contents = contents
        super.init()
    }

    override func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        contents
    }
}
