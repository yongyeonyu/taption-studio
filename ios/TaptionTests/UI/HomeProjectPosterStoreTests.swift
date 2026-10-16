import AVFoundation
import Foundation
import Testing
@testable import Taption

private final class HomePosterFixtureBundleToken {}

/// Owner (build 670) Home thumbnail defects:
/// 1. Cold start — Photos-backed media is only restored while the project is
///    open, so the Home poster silently fell to the placeholder after a full
///    app restart.
/// 2. Stale edit point — "프로젝트 저장하면 바뀜. 그냥 나오면 안바뀜": a playhead
///    move is not an edit, so a clean editor exit never rewrote
///    `last_playhead_frame` and the thumbnail kept the old frame.
///
/// Both close through `HomeProjectPosterStore`: a poster JPEG + frame record
/// committed into the project's Derived cache directory (`Caches`, never inside
/// the `.finalier` package) at save / editor exit / app background, read by the
/// Home row without touching the media.
@Suite struct HomeProjectPosterStoreTests {

    private func makeProjectFixture(
        mediaURL: URL? = nil,
        playheadFrame: Int? = nil
    ) throws -> (root: URL, projectURL: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let projectURL = root.appendingPathComponent("Poster Project.finalier", isDirectory: true)
        try FinalierTestSupport.publishProject(
            at: projectURL, mediaURL: mediaURL, playheadFrame: playheadFrame
        )
        return (root, projectURL)
    }

    private func packageBytes(_ package: URL) throws -> [String: Data] {
        var result: [String: Data] = [:]
        let enumerator = try #require(FileManager.default.enumerator(
            at: package, includingPropertiesForKeys: [.isRegularFileKey]
        ))
        for case let url as URL in enumerator
        where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            result[url.path] = try Data(contentsOf: url)
        }
        return result
    }

    // MARK: - Store round trip / fail-closed

    @Test func writeThenReadRoundTripPreservesEditPointFrame() throws {
        let (root, projectURL) = try makeProjectFixture()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        let record = try HomeProjectPosterStore.writePoster(
            jpegData: Data([0xFF, 0xD8, 0xFF, 0xE0, 0x01]),
            frame: 4_321,
            forProjectAt: projectURL.path
        )

        let read = HomeProjectPosterStore.readPosterResolution(forProjectAt: projectURL.path)
        #expect(read.resolution == .posterUsed)
        #expect(read.record?.frame == 4_321)
        #expect(read.record?.imagePath == record.imagePath)
        #expect(FileManager.default.fileExists(atPath: record.imagePath))
    }

    @Test func readFailsClosedWhenMetadataMissingCorruptOrImageAbsent() throws {
        let (root, projectURL) = try makeProjectFixture()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        // No poster at all.
        #expect(
            HomeProjectPosterStore.readPosterResolution(forProjectAt: projectURL.path)
                .resolution == .metadataMissing
        )

        // Corrupt metadata.
        let metadataURL = HomeProjectPosterStore.metadataURL(forProjectAt: projectURL)
        try FileManager.default.createDirectory(
            at: metadataURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("not json".utf8).write(to: metadataURL)
        let corrupt = HomeProjectPosterStore.readPosterResolution(forProjectAt: projectURL.path)
        #expect(corrupt.resolution == .metadataCorrupt)
        #expect(corrupt.record == nil)

        // Valid metadata whose referenced image is gone (torn state).
        let record = try HomeProjectPosterStore.writePoster(
            jpegData: Data([0x01]),
            frame: 7,
            forProjectAt: projectURL.path
        )
        try FileManager.default.removeItem(atPath: record.imagePath)
        let missingImage = HomeProjectPosterStore.readPosterResolution(
            forProjectAt: projectURL.path
        )
        #expect(missingImage.resolution == .imageMissing)
        #expect(missingImage.record == nil)
    }

    /// Exiting the editor without saving must not persist project content: the
    /// poster commit adds only the poster pair, in the Derived directory, and not
    /// one byte inside the package changes.
    @Test func writePosterTouchesOnlyThePosterPairOutsideThePackage() throws {
        let (root, projectURL) = try makeProjectFixture()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        let before = try packageBytes(projectURL)

        try HomeProjectPosterStore.writePoster(
            jpegData: Data([0x02, 0x03]),
            frame: 99,
            forProjectAt: projectURL.path
        )

        #expect(try packageBytes(projectURL) == before)
        let derived = FinalierProjectPaths.derivedDirectory(for: projectURL)
        let names = try FileManager.default.contentsOfDirectory(atPath: derived.path).sorted()
        #expect(names == [
            HomeProjectPosterStore.metadataFilename,
            HomeProjectPosterStore.posterImageFilename(frame: 99)
        ].sorted())
    }

    @Test func recommitAtNewFrameSweepsTheStalePosterImage() throws {
        let (root, projectURL) = try makeProjectFixture()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        try HomeProjectPosterStore.writePoster(
            jpegData: Data([0x0A]),
            frame: 10,
            forProjectAt: projectURL.path
        )
        try HomeProjectPosterStore.writePoster(
            jpegData: Data([0x14]),
            frame: 20,
            forProjectAt: projectURL.path
        )

        let assetsDirectory = FinalierProjectPaths.derivedDirectory(for: projectURL)
        let posterImages = try FileManager.default
            .contentsOfDirectory(atPath: assetsDirectory.path)
            .filter { $0.hasPrefix("home-poster-f") }
        #expect(posterImages == [HomeProjectPosterStore.posterImageFilename(frame: 20)])
        #expect(
            HomeProjectPosterStore.readPoster(forProjectAt: projectURL.path)?.frame == 20
        )
    }

    // MARK: - Home row resolution

    /// The committed poster is fresher than the saved generation (it is also written on
    /// a save-less editor exit), so the row's edit point must come from it —
    /// this is the regression gate for "그냥 나오면 안바뀜".
    @Test func homeRowMetadataPrefersCommittedPosterOverSavedPlayheadFrame() throws {
        let (root, projectURL) = try makeProjectFixture(playheadFrame: 100)
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        let record = try HomeProjectPosterStore.writePoster(
            jpegData: Data([0x05]),
            frame: 250,
            forProjectAt: projectURL.path
        )

        let entry = RecentProjectEntry(
            id: "\(projectURL.path)|opened:1",
            displayName: "Poster Project",
            path: projectURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .finalierProject
        )
        let resolved = HomeRecentProjectMetadataResolver.readMetadataWithPosterResolution(
            for: entry,
            documentsURL: root
        )

        #expect(resolved.posterResolution == .posterUsed)
        #expect(resolved.metadata.posterFrame == 250)
        #expect(resolved.metadata.posterImagePath == record.imagePath)
    }

    /// Cold start: the linked media does not exist on disk (Photos-backed
    /// projects only restore it while open). The row must still resolve the
    /// committed poster image — media presence and permissions are irrelevant.
    @Test func homeRowMetadataResolvesCommittedPosterWithMediaFileAbsent() throws {
        let missingVideoURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("not-restored-yet-\(UUID().uuidString).mp4")
        let (root, projectURL) = try makeProjectFixture(mediaURL: missingVideoURL, playheadFrame: 42)
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }
        let record = try HomeProjectPosterStore.writePoster(
            jpegData: Data([0x06]),
            frame: 42,
            forProjectAt: projectURL.path
        )

        let entry = RecentProjectEntry(
            id: "\(projectURL.path)|opened:2",
            displayName: "Poster Project",
            path: projectURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .finalierProject
        )
        let resolved = HomeRecentProjectMetadataResolver.readMetadataWithPosterResolution(
            for: entry,
            documentsURL: root
        )

        #expect(resolved.metadata.posterImagePath == record.imagePath)
        #expect(resolved.metadata.posterFrame == 42)
        #expect(resolved.metadata.videoPath == nil)
    }

    @Test func homeRowMetadataWithoutPosterKeepsTheSavedChainAndNilImagePath() throws {
        let videoURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("linked-\(UUID().uuidString).mp4")
        try Data([0x00]).write(to: videoURL)
        defer { try? FileManager.default.removeItem(at: videoURL) }
        let (root, projectURL) = try makeProjectFixture(mediaURL: videoURL, playheadFrame: 77)
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        let entry = RecentProjectEntry(
            id: "\(projectURL.path)|opened:3",
            displayName: "Poster Project",
            path: projectURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .finalierProject
        )
        let resolved = HomeRecentProjectMetadataResolver.readMetadataWithPosterResolution(
            for: entry,
            documentsURL: root
        )

        #expect(resolved.posterResolution == .metadataMissing)
        #expect(resolved.metadata.posterImagePath == nil)
        #expect(resolved.metadata.posterFrame == 77)
        #expect(resolved.metadata.videoPath.map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
            == videoURL.resolvingSymlinksInPath().path)
    }

    @Test func homeRowWithoutAnEditPointUsesTheFirstFrame() throws {
        let (root, projectURL) = try makeProjectFixture()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        let entry = RecentProjectEntry(
            id: "\(projectURL.path)|opened:4",
            displayName: "Poster Project",
            path: projectURL.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1),
            sourceKind: .finalierProject
        )
        let resolved = HomeRecentProjectMetadataResolver.readMetadataWithPosterResolution(
            for: entry,
            documentsURL: root
        )

        #expect(resolved.posterResolution == .metadataMissing)
        #expect(resolved.metadata.videoPath == nil)
        #expect(resolved.metadata.posterFrame == nil)
        #expect(
            ProjectThumbnailPosterFramePolicy.requestedSeconds(
                frame: resolved.metadata.posterFrame,
                nominalFPS: 30
            ) == 0
        )
    }

    // MARK: - Capture (end to end against a real media fixture)

    /// The full capture path: decode the requested edit-point frame from real
    /// media, commit the pair, and read it back with the frame intact
    /// (poster frame == requested edit point).
    @Test func captureCommitsPosterAtTheRequestedEditPointFrame() async throws {
        let bundle = Bundle(for: HomePosterFixtureBundleToken.self)
        let fixtureURL = try #require(
            bundle.url(
                forResource: "burned_export_sample_30s",
                withExtension: "mp4",
                subdirectory: "Fixtures/BurnedExport"
            ) ?? bundle.url(
                forResource: "burned_export_sample_30s",
                withExtension: "mp4"
            )
        )
        let (root, projectURL) = try makeProjectFixture()
        defer {
            FinalierProjectPaths.removeState(for: projectURL)
            try? FileManager.default.removeItem(at: root)
        }

        let asset = AVURLAsset(url: fixtureURL)
        await ContentViewModel.captureAndCommitHomePoster(
            asset: asset,
            frame: 300,
            fps: 30,
            projectPath: projectURL.path,
            reason: "unit_test"
        )

        let read = HomeProjectPosterStore.readPosterResolution(forProjectAt: projectURL.path)
        #expect(read.resolution == .posterUsed)
        #expect(read.record?.frame == 300)
        let imagePath = try #require(read.record?.imagePath)
        let jpegData = try Data(contentsOf: URL(fileURLWithPath: imagePath))
        #expect(jpegData.count > 500)
        // JPEG magic — the committed payload is a real encoded image.
        #expect(jpegData.prefix(2) == Data([0xFF, 0xD8]))
    }

    // MARK: - Exit-to-Home full-save contract (owner: "홈을 나갈때 전부 저장")

    /// Leaving the editor for Home must run the FULL durable project save for
    /// any session with a saved project bundle — dirty-flagged or not (the
    /// dirty set excludes playhead moves, which was exactly the stale Home
    /// thumbnail defect: "프로젝트 저장하면 바뀜. 그냥 나오면 안바뀜"). Owner
    /// 2026-08-04: a raw media session (no bundle yet) no longer keeps only the
    /// temporary autosave — Home exit auto-creates its project through the same
    /// save path (`editorHomeExitSaveDecision` routes every session state).
    @Test func exitToHomeRunsTheFullDurableSaveForSavedProjectBundles() throws {
        let source = try sourceText("Taption/UI/Release/ContentViewModel+Playback.swift")
        let exitSave = try #require(
            source.range(of: "func savePendingProjectAndExitEditorSession()")
                .map { String(source[$0.lowerBound...]) }
        )
        // Every exit routes through the pure decision seam — saved bundles
        // re-save, unsaved media sessions auto-create, empty sessions exit.
        #expect(exitSave.contains("Self.editorHomeExitSaveDecision("))
        #expect(exitSave.contains("hasSavedProject: loadedAISSProjectURL != nil"))
        #expect(exitSave.contains("guard decision != .exitWithoutSave else {"))
        // The exit save is the SAME save path as the explicit Save action —
        // never a diverging exit-only variant.
        #expect(
            exitSave.contains(
                "saveCurrentProjectAsFCPXMLForSaveAction(reason: \"exit_session\")"
            )
        )
    }

    /// The three edit-point poster commit hooks must stay wired: explicit/auto
    /// save, editor exit, and app background (the cold-start / force-quit lane).
    @Test func posterCaptureHooksStayWiredAtEveryDurabilityBoundary() throws {
        let save = try sourceText("Taption/UI/Release/ContentViewModel+FCPXMLSave.swift")
        #expect(save.contains("scheduleHomePosterCapture(reason: \"project_saved:\\(reason)\")"))
        let playback = try sourceText("Taption/UI/Release/ContentViewModel+Playback.swift")
        #expect(playback.contains("scheduleHomePosterCapture(reason: \"exit_editor_session\")"))
        #expect(playback.contains("scheduleHomePosterCapture(reason: \"app_background\")"))
    }

    private func sourceText(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try String(
            contentsOf: iosRoot.appendingPathComponent(path),
            encoding: .utf8
        )
    }

    @Test func generateHomePosterJPEGFailsClosedOnUnreadableMedia() async {
        let asset = AVURLAsset(
            url: URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString).mp4")
        )
        let data = await ContentViewModel.generateHomePosterJPEG(
            asset: asset,
            frame: 10,
            fps: 30
        )
        #expect(data == nil)
    }
}
