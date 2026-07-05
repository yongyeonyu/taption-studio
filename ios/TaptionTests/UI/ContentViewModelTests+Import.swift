import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

@MainActor
struct ContentViewModelClearCacheTests {
    @Test func clearTemporaryWorkspaceAlsoClearsRecentProjects() throws {
        let suiteName = "ContentViewModelClearCacheTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .notDirectory)
            .appendingPathExtension("aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        _ = recentStore.recordProject(url: projectURL)
        var clearEventFields: [String: AutomationLogValue] = [:]
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            automationLogger: { event, fields in
                if event == "temporary_workspace_cleared" {
                    clearEventFields = fields
                }
            }
        )

        #expect(model.recentProjects.isEmpty == false)

        model.clearTemporaryWorkspace()

        #expect(model.recentProjects.isEmpty)
        #expect(recentStore.load().isEmpty)
        #expect(model.statusMessage.contains("recent projects cleared"))
        #expect(clearEventFields["recent_projects_cleared"] == .bool(true))
        #expect(clearEventFields["recent_project_count"] == .int(0))
    }
}

extension ContentViewModelTests {
    @Test func manualAIReviewBundleUsesCurrentSubtitlesAndValidatesTextOnlyImport() throws {
        let firstID = UUID(uuidString: "00000000-0000-0000-0000-000000000301")!
        let secondID = UUID(uuidString: "00000000-0000-0000-0000-000000000302")!
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 180,
            currentFrame: 0,
            totalFrames: 5400,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "review.mp4"
        )
        model.subtitles = [
            SubtitleSegment(id: firstID, index: 1, start: 0, end: 1.5, text: "helo wrld"),
            SubtitleSegment(id: secondID, index: 2, start: 2, end: 3.5, text: "Taption 100")
        ]
        model.unsavedSubtitleChanges = SubtitleUnsavedChangeSet(
            timingChangedIDs: [],
            timingHighlightedIDs: [],
            textChangedIDs: [secondID],
            metadataChangedIDs: []
        )

        let bundle = try model.makeManualAIReviewBundle(sourceRuntime: "WhisperKit Small")
        let corrected = """
        1
        00:00:00,000 --> 00:00:01,500
        hello world

        2
        00:00:02,000 --> 00:00:03,500
        Taption 100
        """

        let result = model.validateManualAIReviewSRTImport(
            corrected,
            projectChecksum: bundle.manifest.projectChecksum,
            manifest: bundle.manifest
        )

        #expect(bundle.manifest.mediaDuration == 180)
        #expect(bundle.segmentsJSON.contains(secondID.uuidString))
        #expect(bundle.segmentsJSON.contains("\"userEdited\" : true"))
        #expect(result.accepted)
        #expect(result.changeCount == 1)
        #expect(result.reviewedSegments[0].id == firstID)
        #expect(result.reviewedSegments[0].text == "hello world")
    }

    @Test func loadingPhotoLibraryVideoUsesDirectPhotoSourceWithoutSelectedFileURL() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/photos-source.mov"))
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "photos-local-id",
            displayName: "Camera Roll.mov",
            asset: asset
        )

        model.loadPhotoLibraryVideo(video)

        #expect(model.selectedVideoURL == nil)
        #expect(model.selectedPhotoLibraryVideoIdentifier == "photos-local-id")
        #expect(model.isVideoLoaded == true)
        #expect(model.isHomeScreen == false)
        #expect(model.videoState.sourceName == "Camera Roll.mov")
        #expect(model.statusMessage == AppUIStrings.photoVideoLoadedMessage("Camera Roll.mov"))
        #expect(recorder.events.contains { event, fields in
            event == "photo_video_loaded"
                && fields["source"] == .string("photo_library")
                && fields["filename"] == .string("Camera Roll.mov")
        })
        model.exitEditorSession()
    }

    @Test func nleTimelinePresentationKeepsPlaybackTransportEnabledWithoutSingleSourceSelection() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.isVideoLoaded == false)
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/first.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            )
        ]

        #expect(model.selectedVideoURL == nil)
        #expect(model.selectedPhotoLibraryVideoIdentifier == nil)
        #expect(model.player == nil)
        #expect(model.isVideoLoaded == false)
        #expect(model.isHomeScreen == false)

        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )

        #expect(model.isVideoLoaded == false)

        model.nleTimelineClips.append(
            makeNLESaveClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/second.mov",
                startFrame: 90,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 60,
                sourceMediaFrameCount: 60
            )
        )

        #expect(model.isVideoLoaded == true)

        model.videoState = .empty

        #expect(model.isVideoLoaded == true)

        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))

        #expect(model.isVideoLoaded == true)

        model.closeCurrentVideo(source: "test_nle_timeline_video_loaded")

        #expect(model.nleTimelineClips.isEmpty)
        #expect(model.isVideoLoaded == false)
    }

    @Test func av1PromptBypassDoesNotTreatFixturePreloadAsImplicitSkip() {
        #expect(
            ContentViewModel.shouldBypassAV1Prompt(
                environment: ["AISS_PRELOAD_LOCAL_FIXTURE": "1"]
            ) == false
        )
        #expect(
            ContentViewModel.shouldBypassAV1Prompt(
                environment: ["XCTestConfigurationFilePath": "/tmp/test.xctestconfiguration"]
            ) == true
        )
        #expect(
            ContentViewModel.shouldBypassAV1Prompt(
                environment: ["AISS_DISABLE_PLAYER_FOR_UI_TESTS": "1"]
            ) == true
        )
        #expect(
            ContentViewModel.shouldBypassAV1Prompt(
                environment: ["AISS_SKIP_AV1_TRANSCODE_PROMPT": "1"]
            ) == true
        )
    }

    @Test func missingPhotoLibraryIdentifierReportsOpenFailureWithoutImportingFile() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        await model.handlePhotoLibraryVideoSelection(localIdentifier: nil)

        #expect(model.selectedVideoURL == nil)
        #expect(model.selectedPhotoLibraryVideoIdentifier == nil)
        #expect(model.isVideoLoaded == false)
        #expect(model.statusMessage.contains("Photo video open failed"))
        #expect(recorder.events.contains { event, fields in
            event == "photo_video_open_failed"
                && fields["source"] == .string("photo_library")
                && fields["status"] == .string("error")
        })
    }

    @Test func openFileTypesIncludeMovieSrtTextAndAISSProject() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.openFileTypes.contains(.movie))
        #expect(model.openFileTypes.contains(.plainText))
        if let srtType = UTType(filenameExtension: "srt") {
            #expect(model.openFileTypes.contains(srtType))
        }
        if let projectType = UTType(filenameExtension: "aissproj") {
            #expect(model.openFileTypes.contains(projectType))
        }
    }

    @Test func projectPickerUsesProjectOnlySingleSelectionMode() {
        let model = ContentViewModel(previewMode: false)

        model.presentProjectFilePicker()

        #expect(model.isImportPickerPresented)
        #expect(model.isProjectBrowserPresented == false)
        #expect(model.importPickerAllowsMultipleSelection == false)
        if let projectType = UTType(filenameExtension: "aissproj") {
            #expect(model.importPickerAllowedContentTypes == [projectType])
        }
    }

    @Test func projectButtonOpensManagedProjectBrowserWithoutFileImporter() throws {
        let localProject = makeLocalProjectStore()
        let projectURL = localProject.directory.appendingPathComponent("Managed Project.aissproj")
        try FileManager.default.createDirectory(at: localProject.directory, withIntermediateDirectories: true)
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let externalProjectURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .notDirectory)
            .appendingPathExtension("aissproj")
        try "{}".write(to: externalProjectURL, atomically: true, encoding: .utf8)
        _ = recentStore.recordProject(url: externalProjectURL)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store
        )

        model.presentProjectBrowser()

        #expect(model.isProjectBrowserPresented)
        #expect(model.isImportPickerPresented == false)
        #expect(model.projectBrowserEntries.map(\.displayName) == ["Managed Project"])
        #expect(model.projectBrowserEntries.allSatisfy { $0.sourceKind == .aissProject })
    }

    @Test func projectBrowserDeleteRemovesManagedProjectAndAssets() throws {
        let localProject = makeLocalProjectStore()
        let projectURL = localProject.directory.appendingPathComponent("Delete Me.aissproj")
        let assetsURL = localProject.directory.appendingPathComponent("Delete Me.assets", isDirectory: true)
        try FileManager.default.createDirectory(
            at: assetsURL.appendingPathComponent("subtitles", isDirectory: true),
            withIntermediateDirectories: true
        )
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let defaults = try #require(UserDefaults(suiteName: "ContentViewModelTests.\(UUID().uuidString)"))
        let recentStore = RecentProjectStore(defaults: defaults)
        _ = recentStore.recordProject(url: projectURL)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store
        )

        let entry = try #require(model.projectBrowserEntries.first)
        model.deleteProjectBrowserEntry(entry)

        #expect(!FileManager.default.fileExists(atPath: projectURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(model.projectBrowserEntries.isEmpty)
        #expect(model.recentProjects.isEmpty)
        #expect(model.statusMessage == AppUIStrings.projectDeletedMessage("Delete Me.aissproj"))
    }

    @Test func importingPlainTextBuildsTwoSecondSubtitleSeedsAndSkipsBlankLines() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeTextFixture(stem: "script_lines")

        model.handleImportResult(.success([fixture.textURL]))

        #expect(model.selectedSrtURL == nil)
        #expect(model.subtitles.count == 3)
        #expect(model.subtitles.map(\.text) == ["Line one", "Line two", "Line three"])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].start - 2.0) < 0.0001)
        #expect(abs(model.subtitles[1].end - 4.0) < 0.0001)
        #expect(abs(model.subtitles[2].start - 4.0) < 0.0001)
        #expect(abs(model.subtitles[2].end - 6.0) < 0.0001)
        #expect(model.statusMessage == AppUIStrings.loadedTextMessage(1))
    }

    @Test func importingSingleSRTLoadsSameNamedVideoCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_srt")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingSingleVideoLoadsSameNamedSRTCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video")

        model.handleImportResult(.success([fixture.videoURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingSingleVideoWithoutSubtitlePermissionOpensCompanionFolderAccess() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_permission_prompt")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }
        #expect((try? Data(contentsOf: fixture.srtURL)) == nil)

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL == nil)
        #expect(model.isCompanionFolderPickerPresented == true)
        #expect(model.companionAccessInitialDirectoryURL?.standardizedFileURL.path == fixture.directory.standardizedFileURL.path)
        #expect(
            model.statusMessage ==
                AppUIStrings.matchingSubtitleFolderAccessMessage(fixture.srtURL.lastPathComponent)
        )
    }

    @Test func generalFilePickerClearsPendingCompanionPrompt() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_prompt_reset")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)

        model.presentFilePicker()
        await waitForViewModelTasks()

        #expect(model.isImportPickerPresented == true)
        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.importPickerAllowedContentTypes == model.openFileTypes)
    }

    @Test func companionFolderImportCompletesPendingVideoPairLoad() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_folder_retry")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        #expect((try? Data(contentsOf: fixture.srtURL)) == nil)

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o644))],
            ofItemAtPath: fixture.srtURL.path
        )

        model.handleCompanionFolderImportResult(.success([fixture.directory]))

        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func companionSubtitleImportCompletesPendingVideoPairLoad() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_srt_retry")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        #expect((try? Data(contentsOf: fixture.srtURL)) == nil)

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o644))],
            ofItemAtPath: fixture.srtURL.path
        )

        model.handleCompanionFolderImportResult(.success([fixture.srtURL]))

        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func exitEditorSessionClearsPendingCompanionPromptState() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "single_video_exit_reset")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }

        model.handleImportResult(.success([fixture.videoURL]))
        await waitForViewModelTasks(until: { model.isCompanionFolderPickerPresented })
        #expect(model.isCompanionFolderPickerPresented == true)

        model.exitEditorSession()
        await waitForViewModelTasks()

        #expect(model.isImportPickerPresented == false)
        #expect(model.isCompanionFolderPickerPresented == false)

        model.presentFilePicker()
        await waitForViewModelTasks()

        #expect(model.isImportPickerPresented == true)
        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.importPickerAllowedContentTypes == model.openFileTypes)
    }

    @Test func importingPairedVideoAndSrtTogetherLoadsBoth() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "simultaneous_pair")

        model.handleImportResult(.success([fixture.videoURL, fixture.srtURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.count == 1)
        #expect(model.subtitles.first?.text == "Hello from SRT")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingMultipleVideosWithCompanionSubtitlesUsesSingleMulticlipBatch() async throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let firstFixture = try makePairedFixture(stem: "multiselect_first")
        let secondFixture = try makePairedFixture(stem: "multiselect_second")

        model.handleImportResult(.success([
            firstFixture.videoURL,
            firstFixture.srtURL,
            secondFixture.videoURL,
            secondFixture.srtURL
        ]))
        await waitForViewModelTasks(until: { model.nleTimelineClips.count == 2 })

        #expect(model.isImportPickerPresented == false)
        #expect(model.isCompanionFolderPickerPresented == false)
        #expect(model.companionImportSession.pendingImport == nil)
        #expect(model.nleTimelineClips.map(\.displayName) == [
            firstFixture.videoURL.lastPathComponent,
            secondFixture.videoURL.lastPathComponent
        ])
        #expect(model.videoState.sourceName == "2 clips")
        #expect(recorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["source"] == .string("file_picker_batch")
                && fields["mode"] == .string("replace_batch")
                && fields["clip_count"] == .int(2)
                && fields["source_names"] == .string([
                    firstFixture.videoURL.lastPathComponent,
                    secondFixture.videoURL.lastPathComponent
                ].joined(separator: ","))
        })
        #expect(!recorder.events.contains { event, _ in
            event == "companion_access_picker_presented"
        })
    }

    @Test func importingPairedVideoAndUnreadableSrtDoesNotReportPairedSuccess() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "simultaneous_pair_unreadable")
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: Int16(0o000))],
            ofItemAtPath: fixture.srtURL.path
        )
        defer {
            try? FileManager.default.setAttributes(
                [.posixPermissions: NSNumber(value: Int16(0o644))],
                ofItemAtPath: fixture.srtURL.path
            )
        }

        model.handleImportResult(.success([fixture.videoURL, fixture.srtURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL == nil)
        #expect(model.statusMessage == AppUIStrings.loadedVideoMessage(1))
    }

    @Test func importingSingleSRTLoadsSameNamedUppercaseVideoCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "camera_file", videoExtension: "MP4")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == fixture.videoURL.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingDecoratedSRTLoadsCanonicalVideoCompanion() throws {
        let model = ContentViewModel(previewMode: false)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Decorated subtitle
        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.handleImportResult(.success([srtURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == videoURL.standardizedFileURL.path)
        #expect(model.subtitles.first?.text == "Decorated subtitle")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func importingCanonicalVideoAndDecoratedSRTTogetherLoadsAsPair() throws {
        let model = ContentViewModel(previewMode: false)
        let directory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appending(path: "DJI_20260217224203_0075_D.MP4")
        let srtURL = directory.appending(path: "DJI_20260217224203_0075_D_영어_화자.srt")
        FileManager.default.createFile(atPath: videoURL.path(), contents: Data())
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Decorated subtitle
        """.write(to: srtURL, atomically: true, encoding: .utf8)

        model.handleImportResult(.success([videoURL, srtURL]))

        #expect(model.selectedVideoURL?.standardizedFileURL.path == videoURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtURL.standardizedFileURL.path)
        #expect(model.subtitles.first?.text == "Decorated subtitle")
        #expect(model.statusMessage == AppUIStrings.pairedFilesMessage(1))
    }

    @Test func launchReacquiresStoredCompanionFolderAccessSilently() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let folder = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let store = CompanionFolderAccessStore(defaults: defaults)
        _ = store.recordFolder(url: folder)
        let model = ContentViewModel(
            previewMode: false,
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            companionFolderAccessStore: store
        )

        model.onAppear()
        await waitForViewModelTasks()

        #expect(model.isHomeScreen == true)
        #expect(store.load().map(\.path) == [folder.standardizedFileURL.path])
    }

    @Test func importingSelectedFileRecordsParentFolderForCompanionReuse() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = CompanionFolderAccessStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            removeAdsTransactionUpdates: { AsyncStream { $0.finish() } },
            companionFolderAccessStore: store
        )
        let fixture = try makePairedFixture(stem: "remember_folder")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(store.load().map(\.path).contains(fixture.directory.standardizedFileURL.path))
    }

    @Test func importingAISSProjectLoadsEditableFinalSRTTrack() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeAISSProjectFixture()

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.finalSRTURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL == nil)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.projectReferenceTracks.map(\.source) == ["STT1", "STT2"])
        #expect(model.projectReferenceTracks.map(\.isReadable) == [true, true])
        #expect(model.projectReferenceTracks.map(\.preservedSegmentCount) == [1, 1])
        #expect(model.projectReferenceTracks.compactMap { $0.subtitles.first?.text } == ["Project STT1 candidate", "Project STT2 candidate"])
        #expect(model.projectReferenceTracks[0].rawContent?.contains("Project STT1 candidate") == true)
        #expect(model.videoState.totalFrames == 60)
        #expect(model.videoState.currentFrame == 15)
        #expect(model.videoState.sourceName == "project_video.mp4")
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
    }

    @Test func photoLibraryProjectURLParsesBackToLocalIdentifier() throws {
        let url = try #require(URL(string: "ph://C44AF739-127D-572D-AD83-417C7E879045/L0/001"))

        #expect(ContentViewModel.photoLibraryIdentifier(from: url) == "C44AF739-127D-572D-AD83-417C7E879045/L0/001")
    }

    @Test func denseTimelineCacheUsesSubtitleRevisionForHotPathSignature() throws {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 120,
            currentFrame: 0,
            totalFrames: 3_600,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "dense.mov"
        )
        model.subtitles = (0..<500).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index) * 0.2,
                end: Double(index) * 0.2 + 0.1,
                text: "Segment \(index)"
            )
        }

        let first = model.timelineDerivedState()
        let revision = model.subtitleSourceRevision
        #expect(first.signature.sourceFingerprint == revision)

        for _ in 0..<25 {
            #expect(model.timelineDerivedState().signature == first.signature)
        }

        var updatedSubtitles = model.subtitles
        updatedSubtitles[0] = SubtitleSegment(
            index: 1,
            start: 0,
            end: 0.1,
            text: "Updated segment"
        )
        model.subtitles = updatedSubtitles

        let updated = model.timelineDerivedState()
        #expect(updated.signature.sourceFingerprint == model.subtitleSourceRevision)
        #expect(updated.signature.sourceFingerprint != revision)
    }

    @Test func importingPhotoLibraryAISSProjectRestoresVideoRuntimeWithoutReplacingProjectState() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(identifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"media_files\": [\"project_video.mp4\"]",
            with: "\"media_files\": [\"ph://\(identifier)\"]"
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "photo-project-restore.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 12)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Photo Project Restore.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.selectedVideoURL == nil)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.videoState.currentFrame == 15)
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
        #expect(!recorder.events.contains { event, _ in event == "photo_video_open_requested" })
        #expect(recorder.events.contains { event, fields in
            event == "project_photo_video_restore_requested"
                && fields["source"] == .string("photo_library_project")
                && fields["status"] == .string("requested")
        })

        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.videoState.currentFrame == 15)
        #expect(recorder.events.contains { event, fields in
            event == "project_photo_video_loaded"
                && fields["playback_source"] == .string("photos_project_restore")
                && fields["source"] == .string("photo_library")
        })
    }

    @Test func importingAISSProjectRestoresPhotoRuntimeFromTimelineClipSource() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_photo",
                            "type": "video",
                            "source_path": "ph://\(encodedIdentifier)",
                            "timeline_start": 0,
                            "timeline_end": 2,
                            "timeline_start_frame": 0,
                            "timeline_end_frame": 60,
                            "source_start_frame": 0,
                            "source_end_frame": 60,
                            "source_duration": 2,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 60
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "photo-clip-source-restore.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 12)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Photo Clip Source Restore.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.selectedVideoURL == nil)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(recorder.events.contains { event, fields in
            event == "project_photo_video_restore_requested"
                && fields["source"] == .string("photo_library_project")
                && fields["status"] == .string("requested")
        })
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })

        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        await waitForViewModelTasks()
        #expect(model.videoState.totalFrames == 60)
        #expect(model.videoState.currentFrame == 15)
        #expect(model.videoState.sourceName == "Project Fixture")
    }

    @Test func importingMulticlipPhotoLibraryAISSProjectDefersDirectRuntimeRestoreToNLE() throws {
        let firstIdentifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let secondIdentifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/002"
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        let encodedFirst = firstIdentifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? firstIdentifier
        let encodedSecond = secondIdentifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? secondIdentifier
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_photo",
                            "type": "video",
                            "source_path": "ph://\(encodedFirst)",
                            "timeline_start": 0,
                            "timeline_end": 1,
                            "timeline_start_frame": 0,
                            "timeline_end_frame": 30,
                            "source_start_frame": 0,
                            "source_end_frame": 30,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 30
                          },
                          {
                            "id": "clip_1_photo",
                            "type": "video",
                            "source_path": "ph://\(encodedSecond)",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 0,
                            "source_end_frame": 30,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 30
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { _ in
                #expect(Bool(false), "Multiclip photo-library projects should defer direct restore to NLE")
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: firstIdentifier,
                    displayName: "Unexpected Direct Restore.mov",
                    asset: AVURLAsset(url: URL(fileURLWithPath: "/tmp/unexpected-direct-restore.mov"))
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == firstIdentifier)
        #expect(model.selectedVideoURL == nil)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_photo", "clip_1_photo"])
        #expect(recorder.events.contains { event, fields in
            event == "project_photo_video_restore_deferred_to_nle"
                && fields["source"] == .string("photo_library_project")
                && fields["status"] == .string("deferred")
                && fields["clip_count"] == .int(2)
        })
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_requested"
                || event == "project_photo_video_restored"
        })
    }

    @Test func importingAISSProjectAppliesFinalTrackSpeakerMetadataSidecar() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeAISSProjectFixture()
        let finalContent = try String(contentsOf: fixture.finalSRTURL, encoding: .utf8)
        var segments = SRTParser.parse(finalContent)
        segments[0] = segments[0].updatingSpeaker("01")
        let style = SubtitleStyleSettings(
            speakerS2Prefix: "[Lead]",
            speakerS2Image: "mic.fill"
        )
        let snapshot = try #require(
            SubtitleMetadataSidecar.snapshot(
                for: segments,
                styleSettings: style
            )
        )
        try SubtitleMetadataSidecar.sync(
            snapshot: snapshot,
            alongside: fixture.finalSRTURL
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.subtitleStyleSettings.speakerS2Prefix == "[Lead]")
        #expect(model.subtitleStyleSettings.speakerS2Image == "mic.fill")
        #expect(model.subtitles.first?.speaker == "01")
    }

    @Test func importingAISSProjectRecordsRecentProjectAndReopensFromHome() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let fixture = try makeAISSProjectFixture()

        model.handleImportResult(.success([fixture.projectURL]))

        let recent = try #require(model.recentProjects.first)
        #expect(recent.displayName == "Project Fixture")
        #expect(recent.path == fixture.projectURL.standardizedFileURL.path)

        model.exitEditorSession()
        #expect(model.isHomeScreen == true)

        model.openRecentProject(recent)

        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
        #expect(recorder.events.contains { $0.0 == "recent_project_recorded" })
        #expect(recorder.events.contains { $0.0 == "recent_project_opened" })
    }

    @Test func loadingPhotoVideoThenSRTRecordsMixedMediaSessionAsRecent() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults)
        )
        let fixture = try makePairedFixture(stem: "photos_then_srt")
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "photos-first-id",
            displayName: "Camera Roll.mov",
            asset: AVURLAsset(url: URL(fileURLWithPath: "/tmp/photos-first.mov"))
        )

        model.loadPhotoLibraryVideo(video)
        await waitForViewModelTasks()
        #expect(model.recentProjects.isEmpty == false)

        #expect(model.loadSrt(from: fixture.srtURL))

        let recent = try #require(model.recentProjects.first)
        #expect(recent.sourceKind == .mediaSession)
        #expect(recent.path == fixture.srtURL.standardizedFileURL.path)
        #expect(recent.subtitlePath == fixture.srtURL.standardizedFileURL.path)
        #expect(recent.photoLibraryVideoIdentifier == "photos-first-id")
    }

    @Test func loadingSRTThenPhotoVideoRecordsMixedMediaSessionAsRecent() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults)
        )
        let fixture = try makePairedFixture(stem: "srt_then_photos")
        let video = PhotoLibraryVideoPlaybackAsset(
            localIdentifier: "photos-second-id",
            displayName: "Album Clip.mov",
            asset: AVURLAsset(url: URL(fileURLWithPath: "/tmp/photos-second.mov"))
        )

        #expect(model.loadSrt(from: fixture.srtURL))
        #expect(model.recentProjects.isEmpty)

        model.loadPhotoLibraryVideo(video)
        await waitForViewModelTasks()

        let recent = try #require(model.recentProjects.first)
        #expect(recent.sourceKind == .mediaSession)
        #expect(recent.subtitlePath == fixture.srtURL.standardizedFileURL.path)
        #expect(recent.photoLibraryVideoIdentifier == "photos-second-id")
    }

    @Test func openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let oldProject = try makeAISSProjectFixture()
        let mixedFixture = try makePairedFixture(stem: "mixed_recent")
        _ = store.recordProject(
            url: oldProject.projectURL,
            now: Date(timeIntervalSince1970: 1)
        )
        _ = store.recordMediaSession(
            subtitleURL: mixedFixture.srtURL,
            videoURL: nil,
            photoLibraryVideoIdentifier: "photos-recent-id",
            displayName: "Mixed Recent",
            autosaveContext: SubtitleAutosaveBackupContext(
                displayStem: "Mixed Recent",
                rawIdentity: "mixed-recent"
            ),
            now: Date(timeIntervalSince1970: 2)
        )
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store
        )

        let recent = try #require(model.recentProjects.first)
        #expect(recent.sourceKind == .mediaSession)

        model.openRecentProject(recent)
        await waitForViewModelTasks()

        #expect(model.loadedAISSProjectURL == nil)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == mixedFixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedPhotoLibraryVideoIdentifier == "photos-recent-id")
        #expect(model.subtitles.map(\.text) == ["Hello from SRT"])
    }

    @Test func missingRecentProjectIsRemovedAndReportsEnglishStatus() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
            .appending(path: "Missing.aissproj")
        let entry = try #require(store.recordProject(url: projectURL).first)

        model.openRecentProject(entry)
        await waitForViewModelTasks()

        #expect(model.recentProjects.isEmpty)
        #expect(model.statusMessage == AppUIStrings.recentProjectUnavailableMessage)
        #expect(recorder.events.contains { event, fields in
            event == "recent_project_unavailable" && fields["status"] == .string("missing")
        })
    }

    @Test func localProjectFolderEntriesAppearInRecentProjectsOnLaunch() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: localProject.directory, withIntermediateDirectories: true)
        let projectURL = localProject.directory.appending(path: "Folder Managed.aissproj")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)

        let store = RecentProjectStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store,
            localProjectStore: localProject.store
        )

        let recent = try #require(model.recentProjects.first)
        #expect(recent.displayName == "Folder Managed")
        #expect(recent.path == projectURL.standardizedFileURL.path)
        #expect(recent.sourceKind == .aissProject)
        #expect(store.load().first == recent)
    }

    @Test func openRecentProjectUsesBookmarkResolvedURLWhenStoredPathIsOutdated() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = RecentProjectStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store
        )
        let fixture = try makeAISSProjectFixture()

        let recordedEntry = try #require(store.recordProject(url: fixture.projectURL).first)
        let mismatchedEntry = RecentProjectEntry(
            id: recordedEntry.id,
            displayName: recordedEntry.displayName,
            path: fixture.projectURL.deletingLastPathComponent().appending(path: "Missing.aissproj").path,
            bookmarkData: recordedEntry.bookmarkData,
            lastOpenedAt: recordedEntry.lastOpenedAt
        )

        model.openRecentProject(mismatchedEntry)

        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.lastPathComponent == "final.srt")
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
    }

    @Test func openingSRTAfterAISSProjectClearsReferenceTracks() throws {
        let model = ContentViewModel(previewMode: false)
        let projectFixture = try makeAISSProjectFixture()
        let srtFixture = try makePairedFixture(stem: "replacement_srt")

        model.handleImportResult(.success([projectFixture.projectURL]))
        #expect(model.projectReferenceTracks.count == 2)

        model.handleImportResult(.success([srtFixture.srtURL]))

        #expect(model.projectReferenceTracks.isEmpty)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtFixture.srtURL.standardizedFileURL.path)
        #expect(model.subtitles.map(\.text) == ["Hello from SRT"])
    }

    @Test func mediaMetadataOpenAppendsNLETimelineManifestAndFocusesNewClip() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        let firstRequestID = UUID()
        model.metadataRequestID = firstRequestID
        model.beginPendingNLETimelineMediaOpen(
            requestID: firstRequestID,
            source: .file(URL(fileURLWithPath: "/tmp/First.mov")),
            sourceName: "First.mov"
        )
        model.applyVideoMetadata(
            VideoFileMetadata(
                duration: 3,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                details: .empty,
                sourceTimecode: nil
            ),
            sourceName: "First.mov"
        )

        #expect(model.nleTimelinePrimaryFPS == 30)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.totalFrames == 90)

        let secondRequestID = UUID()
        model.metadataRequestID = secondRequestID
        model.beginPendingNLETimelineMediaOpen(
            requestID: secondRequestID,
            source: .file(URL(fileURLWithPath: "/tmp/Second.mov")),
            sourceName: "Second.mov"
        )
        model.applyVideoMetadata(
            VideoFileMetadata(
                duration: 2,
                fps: 24,
                resolution: CGSize(width: 1280, height: 720),
                details: .empty,
                sourceTimecode: nil
            ),
            sourceName: "Second.mov"
        )

        #expect(model.nleTimelinePrimaryFPS == 30)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.nleTimelineClips[1].sourceFrameCount == 48)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.totalFrames == 150)
        #expect(model.videoState.currentFrame == 90)
        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.timelineCutBoundaryCandidates.count > 0)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["mode"] == .string("append")
                && fields["clip_count"] == .int(2)
                && fields["selected_clip_id"] == .string("clip_1_second")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("multiclip_import_elapsed_ms", in: fields)
        })

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.currentFrame == 0)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_focus_changed"
                && fields["clip_id"] == .string("clip_0_first")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_focus_elapsed_ms", in: fields)
        })
        #expect(model.moveSelectedNLEClipFocus(.next))
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.currentFrame == 90)
        #expect(model.moveSelectedNLEClipFocus(.next))
        #expect(model.selectedNLEClipID == "clip_1_second")

        model.selectedNLEClipID = "missing_clip"
        model.videoState.currentFrame = 10_000
        model.closeVideoOrDeleteFocusedNLEClip()
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_delete_ignored"
                && fields["status"] == .string("no_selected_or_playhead_synced_clip")
                && fields["target_resolution"] == .string("none")
                && fields["clip_count"] == .int(2)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })

        model.selectedNLEClipID = "missing_clip"
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.closeVideoOrDeleteFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first"])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.videoState.totalFrames == 90)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.videoState.sourceName == "First.mov")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["deleted_clip_id"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("playhead_synced_clip")
                && fields["clip_count_after"] == .int(1)
                && fields["focus_frame"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })
    }

    @Test func videoCloseButtonDeletesSelectedClipBeforePlayheadSyncedClip() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )

        model.selectedNLEClipID = "clip_0_first"
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.closeVideoOrDeleteFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_close_button")
                && fields["deleted_clip_id"] == .string("clip_0_first")
                && fields["selected_clip_id_after"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("selected_clip")
                && fields["clip_count_after"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })
    }

    @Test func videoCloseButtonDeletesPlayheadSyncedClipWhenNoClipIsSelected() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )

        model.selectedNLEClipID = nil
        model.seek(toFrame: 100, exact: true, clearsSelection: false)
        model.closeVideoOrDeleteFocusedNLEClip()

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90])
        #expect(model.selectedNLEClipID == "clip_0_first")
        #expect(model.player != nil)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_close_button")
                && fields["deleted_clip_id"] == .string("clip_1_second")
                && fields["playhead_synced_clip_id"] == .string("clip_1_second")
                && fields["target_resolution"] == .string("playhead_synced_clip")
                && fields["clip_count_after"] == .int(1)
                && fields["focus_frame"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_delete_elapsed_ms", in: fields)
        })
        #expect(!recorder.events.contains { event, _ in
            event == "video_closed"
        })
    }

    @Test func videoPlayerClipDeleteCleansSubtitlesSpeechRangesAndUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let firstSubtitleID = UUID()
        let shiftedSubtitleID = UUID()
        model.subtitles = [
            SubtitleSegment(id: firstSubtitleID, index: 1, start: 0.2, end: 0.8, text: "first one"),
            SubtitleSegment(index: 2, start: 2.4, end: 2.9, text: "first two"),
            SubtitleSegment(id: shiftedSubtitleID, index: 3, start: 3.2, end: 3.8, text: "second one"),
            SubtitleSegment(index: 4, start: 4.1, end: 4.8, text: "second two")
        ]
        model.selectedSubtitleID = firstSubtitleID
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.3, end: 1.0),
            WaveformSpeechRange(start: 2.9, end: 3.1),
            WaveformSpeechRange(start: 3.3, end: 3.7),
            WaveformSpeechRange(start: 4.0, end: 4.4)
        ]

        model.selectedNLEClipID = "clip_0_first"
        let confirmation = try #require(model.currentNLEClipDeletionConfirmation())
        #expect(confirmation.clipName == "First.mov")
        #expect(confirmation.subtitleCleanupCount == 2)
        #expect(confirmation.speechRangeCleanupCount == 2)

        #expect(model.deleteFocusedNLEClipFromVideoPlayer())

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.selectedSubtitleID == nil)
        #expect(model.subtitles.map(\.text) == ["second one", "second two"])
        #expect(model.subtitles.map(\.index) == [1, 2])
        #expect(model.subtitles.first?.id == shiftedSubtitleID)
        #expect(abs(model.subtitles[0].start - 0.2) < 0.0001)
        #expect(abs(model.subtitles[0].end - 0.8) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.1) < 0.0001)
        #expect(abs(model.subtitles[1].end - 1.8) < 0.0001)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[0].start - 0.3) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[0].end - 0.7) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].start - 1.0) < 0.0001)
        #expect(abs(model.waveformSpeechRanges[1].end - 1.4) < 0.0001)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_deleted"
                && fields["source"] == .string("video_player_clip_delete_button")
                && fields["deleted_clip_id"] == .string("clip_0_first")
                && fields["deleted_subtitle_count"] == .int(2)
                && fields["shifted_subtitle_count"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(2)
                && fields["shifted_speech_range_count"] == .int(2)
                && fields["removed_duration_ms"] == .int(3000)
                && hasNonnegativeOperationElapsed(fields)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.3, end: 1.0),
            WaveformSpeechRange(start: 2.9, end: 3.1),
            WaveformSpeechRange(start: 3.3, end: 3.7),
            WaveformSpeechRange(start: 4.0, end: 4.4)
        ])
        #expect(model.subtitles.map(\.text) == ["first one", "first two", "second one", "second two"])
    }

    @Test func videoPlayerClipDeleteExportSourceMatchesGapClosedTimeline() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "delete-export-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "delete-export-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        ))
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.8, text: "removed"),
            SubtitleSegment(index: 2, start: 1.2, end: 1.7, text: "export one"),
            SubtitleSegment(index: 3, start: 1.75, end: 1.95, text: "export two")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.6),
            WaveformSpeechRange(start: 1.2, end: 1.9)
        ]

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.deleteFocusedNLEClipFromVideoPlayer())
        #expect(await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        ))

        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("clip_delete")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(1))
        #expect(rebuildEvent?.1["timeline_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_segment_count"] == .int(1))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))

        guard case .runtimeAsset(let runtimeAsset)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected gap-closed runtime composition as export source after clip delete.")
            return
        }
        let exportVideoTracks = try await runtimeAsset.asset.loadTracks(withMediaType: .video)
        let exportVideoTrack = try #require(exportVideoTracks.first)
        let exportSegments = try await exportVideoTrack.load(.segments)
        #expect(exportSegments.count == 1)
        let exportDuration = try await runtimeAsset.asset.load(.duration).seconds
        #expect(abs(exportDuration - 1.0) < 0.05)
        #expect(runtimeAsset.displayName == "1 clip")
        #expect(!runtimeAsset.sourceID.contains("clip_0_first"))
        #expect(runtimeAsset.sourceID.contains("clip_1_second"))

        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        #expect(exportSubtitles.map(\.text) == ["export one", "export two"])
        #expect(abs((exportSubtitles.first?.start ?? -1) - 0.2) < 0.0001)
        #expect(abs((exportSubtitles.first?.end ?? -1) - 0.7) < 0.0001)
        let exportPlan = try SubtitleVideoExportRenderer.makePlan(
            subtitles: exportSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            widthMode: .matchLoadedVideo,
            customWidth: nil,
            loadedVideoWidth: model.subtitleVideoExportLoadedVideoWidth,
            sourceDisplayName: runtimeAsset.displayName,
            fallbackBaseName: model.subtitleVideoExportBaseName,
            fps: model.videoState.normalizedFPS
        )
        #expect(exportPlan.totalFrames >= 28)
        #expect(exportPlan.outputFilename == "1 clip_자막.mov")
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.2, end: 0.9)])
    }

    @Test func videoPlayerClipDeleteBurnedExportRendersGapClosedTimelineFile() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "burned-delete-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "burned-delete-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        ))
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.1, end: 0.8, text: "removed"),
            SubtitleSegment(index: 2, start: 1.2, end: 1.7, text: "burned one"),
            SubtitleSegment(index: 3, start: 1.75, end: 1.95, text: "burned two")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.6),
            WaveformSpeechRange(start: 1.2, end: 1.9)
        ]

        model.selectedNLEClipID = "clip_0_first"
        #expect(model.deleteFocusedNLEClipFromVideoPlayer())
        #expect(await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        ))

        let exportSource = try #require(model.burnedSubtitleVideoExportSource)
        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        #expect(exportSubtitles.map(\.text) == ["burned one", "burned two"])
        #expect(abs((exportSubtitles.first?.start ?? -1) - 0.2) < 0.0001)

        let progressRecorder = BurnedExportProgressRecorder()
        let (outputURL, plan) = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
            source: exportSource,
            subtitles: exportSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            fallbackBaseName: model.subtitleVideoExportBaseName,
            fps: model.videoState.normalizedFPS,
            reportProgress: { progress in
                await progressRecorder.append(progress)
            }
        )
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        let fileSize = try #require(
            FileManager.default.attributesOfItem(atPath: outputURL.path)[.size] as? NSNumber
        )
        #expect(fileSize.int64Value > 0)
        let renderedAsset = AVURLAsset(url: outputURL)
        let renderedDuration = try await renderedAsset.load(.duration).seconds
        let renderedVideoTracks = try await renderedAsset.loadTracks(withMediaType: .video)
        #expect(renderedVideoTracks.count == 1)
        #expect(abs(renderedDuration - 1.0) < 0.25)
        #expect(abs(plan.duration - 1.0) < 0.05)
        #expect(plan.outputFilename == "1 clip_자막입힘.mov")
        #expect(await progressRecorder.hasSamples())
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.2, end: 0.9)])
    }

    @Test func nleMultisourceWaveformReloadSkipsAutomaticVAD() async throws {
        let recorder = AutomationEventRecorder()
        var combinedLoaderCallCount = 0
        let model = ContentViewModel(
            previewMode: false,
            speechRegionAssetLoader: { request in
                return Task {
                    WaveformSpeechRegionLoadResult(
                        requestID: request.requestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [],
                            duration: request.durationHint ?? 0,
                            detectorLabel: "unexpected",
                            detectorSource: "unexpected"
                        ),
                        elapsedMilliseconds: 0,
                        isCancelled: false
                    )
                }
            },
            waveformSpeechRegionCombinedAssetLoader: { request in
                combinedLoaderCallCount += 1
                return Task {
                    let waveform = WaveformAsyncLoader.makeResult(
                        requestID: request.waveformRequestID,
                        sourceID: request.sourceID,
                        durationHint: request.durationHint,
                        fps: request.fps,
                        waveform: WaveformPeakResult(waveform: [0.2, 0.8, 0.4], duration: 2),
                        elapsedMilliseconds: 6
                    )
                    let speechRegion = WaveformSpeechRegionLoadResult(
                        requestID: request.speechRegionRequestID,
                        extraction: AudioSpeechRegionExtractionResult(
                            speechRanges: [WaveformSpeechRange(start: 0.2, end: 0.9)],
                            duration: 2,
                            detectorLabel: "WebRTC VAD (BSD)",
                            detectorSource: "webrtc_vad_bsd"
                        ),
                        elapsedMilliseconds: 6,
                        isCancelled: false
                    )
                    return WaveformSpeechRegionCombinedLoadResult(
                        waveform: waveform,
                        speechRegion: speechRegion,
                        usedCombinedReader: true,
                        cacheHit: false
                    )
                }
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 2,
            currentFrame: 0,
            totalFrames: 60,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: "nle|unit-test-cache"
        )

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "unit_test",
            cacheKey: "nle|unit-test-cache"
        )

        #expect(combinedLoaderCallCount == 0)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.waveformSpeechRegionLoadState == .idle)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_requested"
                && fields["load_mode"] == .string("waveform_only")
                && fields["cache_key"] == .string("nle|unit-test-cache")
                && fields["vad_enabled"] == .bool(false)
                && fields["speech_range_count"] == .int(0)
        })
    }

    @Test func nleMultisourceWaveformReloadCanPreserveExistingSpeechRangesWithoutVADReload() throws {
        let recorder = AutomationEventRecorder()
        var combinedLoaderCallCount = 0
        let model = ContentViewModel(
            previewMode: false,
            waveformSpeechRegionCombinedAssetLoader: { request in
                combinedLoaderCallCount += 1
                return Task {
                    WaveformSpeechRegionCombinedLoadResult(
                        waveform: WaveformAsyncLoader.makeResult(
                            requestID: request.waveformRequestID,
                            sourceID: request.sourceID,
                            durationHint: request.durationHint,
                            fps: request.fps,
                            waveform: WaveformPeakResult(waveform: [], duration: 0),
                            elapsedMilliseconds: 0
                        ),
                        speechRegion: WaveformSpeechRegionLoadResult(
                            requestID: request.speechRegionRequestID,
                            extraction: AudioSpeechRegionExtractionResult(
                                speechRanges: [],
                                duration: 0,
                                detectorLabel: "unexpected",
                                detectorSource: "unexpected"
                            ),
                            elapsedMilliseconds: 0,
                            isCancelled: false
                        ),
                        usedCombinedReader: true,
                        cacheHit: false
                    )
                }
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let preservedRanges = [WaveformSpeechRange(start: 0.3, end: 1.4)]
        model.waveformSpeechRanges = preservedRanges
        model.player = AVPlayer(playerItem: AVPlayerItem(asset: AVMutableComposition()))
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: nil,
            waveformSourceID: "nle_multisource_composition",
            waveformCacheKey: "nle|preserve-vad"
        )

        model.reloadWaveformAndSpeechRegionsForNLEMultisourceComposition(
            reason: "clip_split",
            cacheKey: "nle|preserve-vad",
            preservesExistingSpeechRanges: true
        )

        #expect(combinedLoaderCallCount == 0)
        #expect(model.waveformSpeechRanges == preservedRanges)
        #expect(model.waveformSpeechRegionLoadState.accessibilityValue == "loaded 1 ranges Reused VAD")
        #expect(recorder.events.contains { event, fields in
            event == "nle_multisource_waveform_reload_requested"
                && fields["load_mode"] == .string("waveform_only_preserving_speech_region")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count"] == .int(1)
                && fields["vad_enabled"] == .bool(false)
        })
    }

    @Test func selectedNLEClipMoveReordersAdjacentClipAndLogsLatency() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Third.mov",
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 960, height: 540)
        )
        #expect(model.focusNLEClip("clip_1_second"))
        let initialAvailability = try #require(model.selectedNLEClipMoveAvailability())
        #expect(initialAvailability.canMovePrevious == true)
        #expect(initialAvailability.canMoveNext == true)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.2, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.6)
        ]

        #expect(model.moveSelectedNLEClip(.previous))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_1_second", "clip_0_first", "clip_2_third"])
        #expect(model.nleTimelineClips.map(\.order) == [0, 1, 2])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60, 150])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150, 180])
        #expect(model.nleTimelineClips[0].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 48)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 90)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.totalFrames == 180)
        #expect(model.videoState.currentFrame == 0)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.2, end: 0.6),
            WaveformSpeechRange(start: 2.5, end: 3.0),
            WaveformSpeechRange(start: 5.2, end: 5.6)
        ])
        let movedAvailability = try #require(model.selectedNLEClipMoveAvailability())
        #expect(movedAvailability.canMovePrevious == false)
        #expect(movedAvailability.canMoveNext == true)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_moved"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["moved_clip_id"] == .string("clip_1_second")
                && fields["displaced_clip_id"] == .string("clip_0_first")
                && fields["direction"] == .string("previous")
                && fields["from_index"] == .int(1)
                && fields["to_index"] == .int(0)
                && fields["timeline_start_frame"] == .int(0)
                && fields["timeline_end_frame"] == .int(60)
                && fields["timeline_total_frames"] == .int(180)
                && fields["clip_count_after"] == .int(3)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(3)
                && fields["speech_range_count_after"] == .int(3)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(2)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_move_elapsed_ms", in: fields)
        })

        #expect(model.moveSelectedNLEClip(.previous) == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_move_ignored"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["direction"] == .string("previous")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_move_elapsed_ms", in: fields)
        })
    }

    @Test func selectedNLEClipGapSnapRipplesSubtitlesSpeechRangesAndUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let removedSubtitleID = UUID()
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.4, end: 0.9, text: "first"),
            SubtitleSegment(id: removedSubtitleID, index: 2, start: 2.2, end: 2.8, text: "gap"),
            SubtitleSegment(index: 3, start: 3.2, end: 3.8, text: "selected"),
            SubtitleSegment(index: 4, start: 5.1, end: 5.5, text: "after selected")
        ]
        model.selectedSubtitleID = removedSubtitleID
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.2, end: 2.6),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ]

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 30))
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150])
        #expect(model.focusNLEClip("clip_1_second"))

        #expect(model.closeSelectedNLEClipPreviousGap(source: "test_gap_snap"))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 60)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.selectedSubtitleID == nil)
        #expect(model.subtitles.map(\.text) == ["first", "selected", "after selected"])
        #expect(model.subtitles.map(\.index) == [1, 2, 3])
        #expect(abs(model.subtitles[1].start - 2.2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.8) < 0.0001)
        #expect(abs(model.subtitles[2].start - 5.1) < 0.0001)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.1, end: 2.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_gap_snapped"
                && fields["source"] == .string("test_gap_snap")
                && fields["clip_id"] == .string("clip_1_second")
                && fields["previous_clip_id"] == .string("clip_0_first")
                && fields["removed_gap_start_frame"] == .int(60)
                && fields["removed_gap_end_frame"] == .int(90)
                && fields["removed_gap_frame_count"] == .int(30)
                && fields["deleted_subtitle_count"] == .int(1)
                && fields["shifted_subtitle_count"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(1)
                && fields["vad_reused"] == .bool(true)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_gap_snap_elapsed_ms", in: fields)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150])
        #expect(model.subtitles.map(\.text) == ["first", "gap", "selected", "after selected"])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.2, end: 2.6),
            WaveformSpeechRange(start: 3.1, end: 3.6),
            WaveformSpeechRange(start: 5.2, end: 5.5)
        ])
    }

    @Test func selectedNLEClipGapSnapSaveReopenAndBurnedExportMatchClosedTimeline() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "gap-snap-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "gap-snap-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0.2, end: 0.5, text: "first"),
            SubtitleSegment(index: 2, start: 0.75, end: 0.85, text: "gap"),
            SubtitleSegment(index: 3, start: 1.1, end: 1.4, text: "selected")
        ]
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.2, end: 0.5),
            WaveformSpeechRange(start: 0.75, end: 0.85),
            WaveformSpeechRange(start: 1.1, end: 1.4)
        ]

        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.adjustSelectedNLEClip(edge: .trailing, direction: .shorten, frameDelta: 10))
        #expect(model.focusNLEClip("clip_1_second"))
        #expect(model.closeSelectedNLEClipPreviousGap(source: "test_gap_snap_export"))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("clip_gap_snap")
            }
        ))

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 20])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [20, 50])
        #expect(model.nleTimelineClips.map(\.sourceStartFrame) == [0, 0])
        #expect(model.nleTimelineClips.map(\.sourceEndFrame) == [20, 30])
        #expect(model.subtitles.map(\.text) == ["first", "selected"])
        #expect(abs(model.subtitles[1].start - (23.0 / 30.0)) < 0.001)
        #expect(abs(model.subtitles[1].end - (32.0 / 30.0)) < 0.001)
        #expect(model.waveformSpeechRanges.count == 2)
        #expect(abs(model.waveformSpeechRanges[1].start - (23.0 / 30.0)) < 0.001)
        #expect(abs(model.waveformSpeechRanges[1].end - (32.0 / 30.0)) < 0.001)

        guard case .runtimeAsset(let runtimeAsset)? = model.burnedSubtitleVideoExportSource else {
            Issue.record("Expected gap-snapped runtime composition as export source.")
            return
        }
        let exportDuration = try await runtimeAsset.asset.load(.duration).seconds
        #expect(abs(exportDuration - (50.0 / 30.0)) < 0.05)
        let exportVideoTracks = try await runtimeAsset.asset.loadTracks(withMediaType: .video)
        let exportVideoTrack = try #require(exportVideoTracks.first)
        let exportSegments = try await exportVideoTrack.load(.segments)
        #expect(exportSegments.count == 2)
        #expect(runtimeAsset.sourceID.contains("clip_0_first:0-20:0-20:30"))
        #expect(runtimeAsset.sourceID.contains("clip_1_second:20-50:0-30:30"))

        let exportSubtitles = model.correctedSubtitlesForCurrentFPS().filter { !$0.isGap }
        let progressRecorder = BurnedExportProgressRecorder()
        let (outputURL, plan) = try await BurnedSubtitleVideoExportRenderer.prepareAndRender(
            source: .runtimeAsset(runtimeAsset),
            subtitles: exportSubtitles,
            settings: .desktopDefault,
            outputFormat: .mov,
            fallbackBaseName: model.subtitleVideoExportBaseName,
            fps: model.videoState.normalizedFPS,
            reportProgress: { progress in
                await progressRecorder.append(progress)
            }
        )
        defer { try? FileManager.default.removeItem(at: outputURL.deletingLastPathComponent()) }

        #expect(BurnedSubtitleVideoExportRenderer.outputFileIsUsable(outputURL))
        let renderedAsset = AVURLAsset(url: outputURL)
        let renderedDuration = try await renderedAsset.load(.duration).seconds
        let renderedVideoTracks = try await renderedAsset.loadTracks(withMediaType: .video)
        #expect(renderedVideoTracks.count == 1)
        #expect(abs(renderedDuration - (50.0 / 30.0)) < 0.25)
        #expect(abs(plan.duration - (50.0 / 30.0)) < 0.05)
        #expect(await progressRecorder.hasSamples())

        let result = try #require(
            model.saveCurrentLocalProjectSnapshot(reason: "nle_gap_snap_roundtrip_test", updatesStatus: false)
        )
        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: result.projectURL)
        #expect(loaded.mappedFields.clips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(loaded.mappedFields.clips.map(\.timelineStartFrame) == [0, 20])
        #expect(loaded.mappedFields.clips.map(\.timelineEndFrame) == [20, 50])
        #expect(loaded.mappedFields.clips.map(\.sourceStartFrame) == [0, 0])
        #expect(loaded.mappedFields.clips.map(\.sourceEndFrame) == [20, 30])
        #expect(loaded.mappedFields.selectedNLEClipID == "clip_1_second")

        let reopenedRecorder = AutomationEventRecorder()
        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                reopenedRecorder.append(event, fields: fields)
            }
        )
        reopened.loadAISSProject(from: result.projectURL)
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 20])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [20, 50])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [20, 30])
        #expect(reopened.selectedNLEClipID == "clip_1_second")
        #expect(reopened.subtitles.map(\.text) == ["first", "selected"])
        #expect(await waitForAutomationEvent(
            reopenedRecorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("project_metadata")
            }
        ))
    }

    @Test func selectedNLEClipSplitCutsSingleManifestClipAtPlayhead() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "Single.mov",
            duration: 4,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )

        let originalClipID = try #require(model.nleTimelineClips.first?.id)
        let rightClipID = "\(originalClipID)_cut_60"

        #expect(model.splitNLEClip(originalClipID, atFrame: 60))

        #expect(model.nleTimelineClips.map(\.id) == [originalClipID, rightClipID])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 120])
        #expect(model.selectedNLEClipID == rightClipID)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["clip_id"] == .string(originalClipID)
                && fields["right_clip_id"] == .string(rightClipID)
                && fields["split_frame"] == .int(60)
                && fields["clip_count_after"] == .int(2)
        })
    }

    @Test func selectedNLEClipSplitCutsManifestClipAtPlayhead() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 150])
        #expect(model.nleTimelineClips.map(\.order) == [0, 1, 2])
        #expect(model.nleTimelineClips[1].sourceFrameCount == 24)
        #expect(model.nleTimelineClips[2].sourceFrameCount == 24)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 24)
        #expect(model.nleTimelineClips[2].sourceStartFrame == 24)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 48)
        #expect(model.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(model.videoState.totalFrames == 150)
        #expect(model.videoState.currentFrame == 120)
        #expect(model.videoState.sourceName == "3 clips")
        #expect(model.timelineCutBoundaryCandidates.count > 0)
        let availability = try #require(model.selectedNLEClipAdjustmentAvailability(minimumFrameCount: 2))
        #expect(availability.clipID == "clip_1_second_cut_120")
        #expect(availability.canShortenLeading == true)
        #expect(availability.canShortenTrailing == true)
        #expect(availability.canLengthenLeading == true)
        #expect(availability.canLengthenTrailing == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["right_clip_id"] == .string("clip_1_second_cut_120")
                && fields["split_frame"] == .int(120)
                && fields["clip_count_after"] == .int(3)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_split_elapsed_ms", in: fields)
        })

        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 10,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 140])
        #expect(model.videoState.totalFrames == 140)
        #expect(model.videoState.currentFrame == 120)

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .shorten,
                frameDelta: 10,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 130])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 140])
        #expect(model.videoState.currentFrame == 130)
        #expect(model.selectedNLEClipAdjustmentAvailability(minimumFrameCount: 2)?.canLengthenLeading == true)

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .lengthen,
                frameDelta: 50,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 170])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 40)
        #expect(model.videoState.currentFrame == 130)
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .lengthen,
                frameDelta: 1,
                minimumFrameCount: 2
            )
        )
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 171])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["applied_frame_delta"] == .int(10)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_trim_adjust_elapsed_ms", in: fields)
        })
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("lengthen")
                && fields["applied_frame_delta"] == .int(1)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_trim_adjust_elapsed_ms", in: fields)
        })

        #expect(model.splitNLEClip("clip_1_second", atFrame: 90) == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split_ignored"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["split_frame"] == .int(90)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_split_elapsed_ms", in: fields)
        })
    }

    @Test func selectedNLEClipSplitReusesVADRangesAndRecordsUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )
        let originalRanges = [
            WaveformSpeechRange(start: 0.2, end: 4.6),
            WaveformSpeechRange(start: 4.8, end: 5.0)
        ]
        model.waveformSpeechRanges = originalRanges

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))

        let splitRanges = [
            WaveformSpeechRange(start: 0.2, end: 4.0),
            WaveformSpeechRange(start: 4.0, end: 4.6),
            WaveformSpeechRange(start: 4.8, end: 5.0)
        ]
        #expect(model.waveformSpeechRanges == splitRanges)
        #expect(model.waveformSpeechRegionLoadState.accessibilityValue == "loaded 3 ranges Reused VAD")
        #expect(model.canUndoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_split"
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(3)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.waveformSpeechRanges == originalRanges)
        #expect(model.canRedoSubtitleEdit == true)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_edit_undone"
                && fields["restored_nle_snapshot"] == .bool(true)
                && fields["nle_clip_count"] == .int(2)
        })

        #expect(model.redoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        #expect(model.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(model.waveformSpeechRanges == splitRanges)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_edit_redone"
                && fields["restored_nle_snapshot"] == .bool(true)
                && fields["nle_clip_count"] == .int(3)
        })
    }

    @Test func selectedNLEClipAdjustmentTrimsVADRangesAndRecordsUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        let originalRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 2.4, end: 2.8),
            WaveformSpeechRange(start: 3.2, end: 3.8)
        ]
        model.waveformSpeechRanges = originalRanges
        model.selectedNLEClipID = "clip_0_first"

        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 30,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [60, 150])
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.2, end: 3.8)
        ])
        #expect(model.waveformSpeechRegionLoadState.accessibilityValue == "loaded 2 ranges Reused VAD")
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_0_first")
                && fields["edge"] == .string("trailing")
                && fields["direction"] == .string("shorten")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(3)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(0)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.waveformSpeechRanges == originalRanges)
    }

    @Test func selectedNLEClipLeadingLengthenRemapsVADRangesAndRecordsUndoSnapshot() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 1280, height: 720)
        )
        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))
        let originalRanges = [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.2, end: 4.6)
        ]
        model.waveformSpeechRanges = originalRanges

        #expect(
            model.adjustSelectedNLEClip(
                edge: .leading,
                direction: .lengthen,
                frameDelta: 15,
                minimumFrameCount: 2
            )
        )

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second", "clip_1_second_cut_120"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90, 120])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 165])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 15)
        #expect(model.nleTimelineClips[2].sourceEndFrame == 60)
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.7, end: 5.1)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_adjusted"
                && fields["clip_id"] == .string("clip_1_second_cut_120")
                && fields["edge"] == .string("leading")
                && fields["direction"] == .string("lengthen")
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(1)
        })

        #expect(model.undoSubtitleEdit())
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 120, 150])
        #expect(model.nleTimelineClips[2].sourceStartFrame == 30)
        #expect(model.waveformSpeechRanges == originalRanges)
    }

    @Test func selectedNLEClipOverwriteProposalAppliesAndLogsLatency() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_a",
                    order: 0,
                    sourcePath: "/tmp/A.mov",
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 180
                ),
                makeNLESaveClip(
                    id: "clip_b",
                    order: 1,
                    sourcePath: "/tmp/B.mov",
                    startFrame: 100,
                    endFrame: 150,
                    sourceStartFrame: 0,
                    sourceEndFrame: 50,
                    sourceMediaFrameCount: 50
                )
            ],
            selectedClipID: "clip_a",
            primaryFPS: 30
        )

        let proposal = try #require(
            model.selectedNLEClipMergeProposal(
                edge: .trailing,
                requestedFrameDelta: 11
            )
        )
        #expect(proposal.allowsOverwrite)
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.5, end: 4.0)
        ]

        #expect(model.overwriteNLEClipProposal(proposal))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_a"])
        #expect(model.nleTimelineClips[0].timelineStartFrame == 0)
        #expect(model.nleTimelineClips[0].timelineEndFrame == 150)
        #expect(model.nleTimelineClips[0].sourceEndFrame == 150)
        #expect(model.selectedNLEClipID == "clip_a")
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.5, end: 1.0)])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_overwrite_applied"
                && fields["clip_id"] == .string("clip_a")
                && fields["covered_clip_id"] == .string("clip_b")
                && fields["kept_clip_id"] == .string("clip_a")
                && fields["removed_clip_id"] == .string("clip_b")
                && fields["action"] == .string("overwrite")
                && fields["status"] == .string("ok")
                && fields["timeline_total_frames"] == .int(150)
                && fields["clip_count_after"] == .int(1)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_merge_proposal_elapsed_ms", in: fields)
        })
    }

    @Test func selectedNLEClipMergeProposalDeleteRemovesCoveredClipAndLogsLatency() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_a",
                    order: 0,
                    sourcePath: "/tmp/A.mov",
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 180
                ),
                makeNLESaveClip(
                    id: "clip_b",
                    order: 1,
                    sourcePath: "/tmp/B.mov",
                    startFrame: 100,
                    endFrame: 150,
                    sourceStartFrame: 0,
                    sourceEndFrame: 50,
                    sourceMediaFrameCount: 50
                )
            ],
            selectedClipID: "clip_a",
            primaryFPS: 30
        )

        let proposal = try #require(
            model.selectedNLEClipMergeProposal(
                edge: .trailing,
                requestedFrameDelta: 11
            )
        )
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 0.5, end: 1.0),
            WaveformSpeechRange(start: 3.5, end: 4.0)
        ]

        #expect(model.deleteNLEClipMergeProposal(proposal))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_a"])
        #expect(model.nleTimelineClips[0].timelineStartFrame == 0)
        #expect(model.nleTimelineClips[0].timelineEndFrame == 90)
        #expect(model.selectedNLEClipID == "clip_a")
        #expect(model.waveformSpeechRanges == [WaveformSpeechRange(start: 0.5, end: 1.0)])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_merge_proposal_deleted"
                && fields["clip_id"] == .string("clip_a")
                && fields["covered_clip_id"] == .string("clip_b")
                && fields["deleted_clip_id"] == .string("clip_b")
                && fields["selected_clip_id_after"] == .string("clip_a")
                && fields["action"] == .string("delete")
                && fields["status"] == .string("ok")
                && fields["timeline_total_frames"] == .int(90)
                && fields["clip_count_after"] == .int(1)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(1)
                && fields["deleted_speech_range_count"] == .int(1)
                && fields["shifted_speech_range_count"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_merge_proposal_elapsed_ms", in: fields)
        })
    }

    @Test func nleMultisourceCompositionRebuildsPlayerAfterSecondClipMetadata() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = await MainActor.run {
            ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
        }

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let event = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("media_open")
        }
        #expect(event?.1["clip_count"] == .int(2))
        #expect(event?.1["timeline_track_count"] == .int(1))
        #expect(event?.1["composition_video_track_count"] == .int(1))
        #expect(event?.1["composition_video_segment_count"] == .int(2))
        #expect(event?.1["is_player_ready"] == .bool(true))
        #expect(hasNonnegativeIntegerField("composition_rebuild_elapsed_ms", in: event?.1 ?? [:]))
        let waveformReloadEvent = recorder.events.last { event, fields in
            event == "nle_multisource_waveform_reload_requested" &&
                fields["reason"] == .string("media_open")
        }
        #expect(waveformReloadEvent?.1["source_id"] == .string("nle_multisource_composition"))
        guard case .string(let waveformCacheKey)? = waveformReloadEvent?.1["cache_key"] else {
            Issue.record("Expected NLE waveform cache key.")
            return
        }
        #expect(waveformCacheKey.hasPrefix("nle|v2|timeline_fps=30000|"))
        #expect(waveformCacheKey.contains("id=clip_0_first"))
        #expect(waveformCacheKey.contains("id=clip_1_second"))
        #expect(waveformCacheKey.contains("timeline=0-30"))
        #expect(waveformCacheKey.contains("timeline=30-60"))
        #expect(waveformReloadEvent?.1["status"] == .string("starting_on_composition"))

        await MainActor.run {
            let playerAsset = model.player?.currentItem?.asset
            #expect(playerAsset is AVMutableComposition)
            if case .runtimeAsset(let runtimeAsset)? = model.burnedSubtitleVideoExportSource {
                if let playerAsset {
                    #expect(runtimeAsset.asset === playerAsset)
                } else {
                    Issue.record("Expected prepared player asset for NLE export source.")
                }
                #expect(runtimeAsset.asset is AVMutableComposition)
                #expect(runtimeAsset.displayName == "2 clips")
                #expect(runtimeAsset.sourceID.contains("clip_0_first"))
                #expect(runtimeAsset.sourceID.contains("clip_1_second"))
            } else {
                Issue.record("Expected NLE runtime asset export source after composition rebuild.")
            }
            #expect(model.videoState.totalFrames == 60)
            #expect(model.videoState.currentFrame == 30)

            model.selectedVideoURL = firstURL
            model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
                exportSource: nil,
                waveformSourceID: "nle_multisource_composition",
                waveformCacheKey: waveformCacheKey
            )
            #expect(model.burnedSubtitleVideoExportSource == nil)
        }
    }

    @Test func nleMultisourceCompositionSkipsRebuildWhenCurrentSignatureIsReady() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "ready-signature-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "ready-signature-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))

        let rebuildStartCountBefore = recorder.events.filter { event, _ in
            event == "nle_multisource_composition_rebuild_started"
        }.count
        let snapshot = model.currentNLETimelineEditSnapshot()
        model.restoreNLETimelineEditSnapshot(snapshot, reason: "unit_same_signature_restore")

        let skippedEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["reason"] == .string("unit_same_signature_restore") &&
                fields["status"] == .string("current_signature_ready")
        }
        #expect(skippedEvent?.1["clip_count"] == .int(2))
        #expect(skippedEvent?.1["is_player_ready"] == .bool(true))
        #expect(skippedEvent?.1["target_frame"] == .int(model.videoState.currentFrame))
        #expect(skippedEvent?.1["preserves_existing_speech_ranges"] == .bool(true))
        if case .string(let cacheKey)? = skippedEvent?.1["cache_key"] {
            #expect(cacheKey.hasPrefix("nle|v2|timeline_fps=30000|"))
            #expect(cacheKey.contains("id=clip_0_ready-signature-first"))
            #expect(cacheKey.contains("id=clip_1_ready-signature-second"))
        } else {
            Issue.record("Expected ready-signature skip cache key.")
        }
        let rebuildStartCountAfter = recorder.events.filter { event, _ in
            event == "nle_multisource_composition_rebuild_started"
        }.count
        #expect(rebuildStartCountAfter == rebuildStartCountBefore)
        #expect(model.player != nil)
    }

    @Test func nlePlaybackToggleRebuildsMissingMultisourcePlayerAndStartsPlayback() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "playback-rebuild-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "playback-rebuild-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = await MainActor.run {
            ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
        }

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))

        await MainActor.run {
            #expect(model.player != nil)
            model.playbackController.clear()
            model.player = nil
            model.setPlaybackActive(false)
            #expect(model.isVideoLoaded)
            model.togglePlayback()
            model.seek(toFrame: 12, exact: true, clearsSelection: false)
            model.togglePlayback()
        }

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_playback_request_reused" &&
                    fields["reason"] == .string("playback_toggle_missing_player") &&
                    fields["status"] == .string("pending")
            }
        ))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("playback_toggle_missing_player") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["target_frame"] == .int(12) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "video_playback_toggled" &&
                    fields["deferred_nle_player_rebuild"] == .bool(true) &&
                    fields["is_playing"] == .bool(true)
            }
        ))
        await MainActor.run {
            #expect(model.player != nil)
            #expect(model.isPlaying)
        }
        let playbackRebuildStartCount = recorder.events.filter { event, fields in
            event == "nle_multisource_composition_rebuild_started" &&
                fields["reason"] == .string("playback_toggle_missing_player")
        }.count
        #expect(playbackRebuildStartCount == 1)
    }

    @Test func nlePlaybackToggleRebuildsMissingMultisourcePlayerWhenVideoStateIsEmpty() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "playback-rebuild-empty-state-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "playback-rebuild-empty-state-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = await MainActor.run {
            ContentViewModel(previewMode: false, automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            })
        }

        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("media_open")
            }
        ))

        await MainActor.run {
            model.playbackController.clear()
            model.player = nil
            model.videoState = .empty
            model.setPlaybackActive(false)
            #expect(model.isVideoLoaded)
            model.togglePlayback()
        }

        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("playback_toggle_missing_player") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        await MainActor.run {
            #expect(model.player != nil)
            #expect(model.isPlaying)
            #expect(model.videoState.totalFrames == 60)
            #expect(model.silentVideoState.totalFrames == 60)
            #expect(model.timelineTotalFrames == 60)
        }
    }

    @Test func replaceNLETimelineRestoresPresentationBeforeProjectMetadataRebuild() {
        let model = ContentViewModel(previewMode: false)
        let firstClip = AISSProjectMappedClip(
            id: "clip_restore_first",
            order: 0,
            kind: .video,
            sourceURL: nil,
            displayName: "Restore First.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            timelineStart: 0,
            timelineEnd: 1,
            sourceFrameCount: 30,
            sourceDuration: 1,
            fps: 30,
            sourceSize: CGSize(width: 1280, height: 720)
        )
        let secondClip = AISSProjectMappedClip(
            id: "clip_restore_second",
            order: 1,
            kind: .video,
            sourceURL: nil,
            displayName: "Restore Second.mov",
            timelineStartFrame: 30,
            timelineEndFrame: 75,
            timelineStart: 1,
            timelineEnd: 2.5,
            sourceFrameCount: 45,
            sourceDuration: 1.5,
            fps: 30,
            sourceSize: CGSize(width: 1920, height: 1080)
        )

        model.videoState = .empty
        model.replaceNLETimeline(
            with: [firstClip, secondClip],
            selectedClipID: secondClip.id,
            primaryFPS: 30
        )

        #expect(model.selectedNLEClipID == secondClip.id)
        #expect(model.videoState.totalFrames == 75)
        #expect(model.videoState.currentFrame == secondClip.timelineStartFrame)
        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.videoState.resolution == CGSize(width: 1920, height: 1080))
        #expect(model.silentVideoState.totalFrames == 75)
        #expect(model.isVideoLoaded)
    }

    @Test func photoLibraryNLEMetadataOpenPersistsClipSourceIdentity() throws {
        let model = ContentViewModel(previewMode: false)
        let requestID = UUID()
        model.metadataRequestID = requestID
        model.beginPendingNLETimelineMediaOpen(
            requestID: requestID,
            source: .photoLibrary("photos-local-id/L0/001"),
            sourceName: "Camera Roll.mov",
            runtimeAsset: AVMutableComposition()
        )
        model.applyVideoMetadata(
            VideoFileMetadata(
                duration: 2,
                fps: 30,
                resolution: CGSize(width: 1920, height: 1080),
                details: .empty,
                sourceTimecode: nil
            ),
            sourceName: "Camera Roll.mov"
        )

        let clip = try #require(model.nleTimelineClips.first)
        #expect(model.nleTimelineClips.count == 1)
        #expect(clip.sourceURL?.scheme?.lowercased() == "ph")
        #expect(ContentViewModel.photoLibraryIdentifier(from: try #require(clip.sourceURL)) == "photos-local-id/L0/001")
        #expect(model.nleRuntimeAssetByClipID[clip.id] != nil)
    }

    @Test func restoredFileBackedNLETimelineReattachesRuntimeAssetsForComposition() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "restored-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "restored-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstURL.path,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                ),
                makeNLESaveClip(
                    id: "clip_1_second",
                    order: 1,
                    sourcePath: secondURL.path,
                    startFrame: 30,
                    endFrame: 60,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
            ],
            selectedClipID: "clip_0_first",
            primaryFPS: 30
        )

        #expect(model.nleRuntimeAssetByClipID["clip_0_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_second"] != nil)
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })
        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let event = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(event?.1["clip_count"] == .int(2))
        #expect(event?.1["is_player_ready"] == .bool(true))
    }

    @Test func restoredParallelTrackNLETimelineRebuildsSeparateCompositionTracks() async throws {
        let recorder = AutomationEventRecorder()
        let baseURL = temporaryNLEVideoURL(filename: "parallel-base.mov")
        let overlayURL = temporaryNLEVideoURL(filename: "parallel-overlay.mov")
        try await makeTinyNLEVideo(at: baseURL, frameCount: 30)
        try await makeTinyNLEVideo(at: overlayURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_base",
                    order: 0,
                    sourcePath: baseURL.path,
                    timelineTrackID: "video_track_0",
                    timelineTrackOrder: 0,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                ),
                makeNLESaveClip(
                    id: "clip_overlay",
                    order: 1,
                    sourcePath: overlayURL.path,
                    timelineTrackID: "video_track_1",
                    timelineTrackOrder: 1,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
            ],
            selectedClipID: "clip_overlay",
            primaryFPS: 30
        )

        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let event = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(event?.1["clip_count"] == .int(2))
        #expect(event?.1["timeline_track_count"] == .int(2))
        #expect(event?.1["composition_video_track_count"] == .int(2))
        #expect(event?.1["composition_video_segment_count"] == .int(2))
        #expect(event?.1["is_player_ready"] == .bool(true))
    }

    @Test func fileMediaOpenRecordsNLESourceAccess() throws {
        let suiteName = "ContentViewModelNLESourceAccessTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sourceAccessStore = NLESourceAccessStore(defaults: defaults)
        let sourceURL = temporaryNLEVideoURL(filename: "source-access-open.mov")
        try FileManager.default.createDirectory(
            at: sourceURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("source-access-open".utf8).write(to: sourceURL)

        let model = ContentViewModel(
            previewMode: false,
            nleSourceAccessStore: sourceAccessStore
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: sourceURL.lastPathComponent,
            sourceURL: sourceURL,
            duration: 1,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )

        let sourceKey = NLESourceAccessStore.sourceKey(for: sourceURL)
        #expect(sourceAccessStore.entry(forSourceKey: sourceKey)?.path == sourceURL.standardizedFileURL.path)
        #expect(model.nleClipSourceKeyByID.values.contains(sourceKey))
        #expect(model.nleResolvedSourceURLByKey[sourceKey]?.standardizedFileURL.path == sourceURL.standardizedFileURL.path)
    }

    @Test func staleFileBackedNLETimelineUsesStoredSourceAccess() async throws {
        let suiteName = "ContentViewModelNLESourceAccessTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sourceAccessStore = NLESourceAccessStore(defaults: defaults)
        let recorder = AutomationEventRecorder()
        let firstLiveURL = temporaryNLEVideoURL(filename: "live-first.mov")
        let secondLiveURL = temporaryNLEVideoURL(filename: "live-second.mov")
        try await makeTinyNLEVideo(at: firstLiveURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondLiveURL, frameCount: 30)
        let firstStaleURL = firstLiveURL.deletingLastPathComponent().appendingPathComponent("stale-first.mov")
        let secondStaleURL = secondLiveURL.deletingLastPathComponent().appendingPathComponent("stale-second.mov")
        let firstSourceKey = NLESourceAccessStore.sourceKey(for: firstStaleURL)
        let secondSourceKey = NLESourceAccessStore.sourceKey(for: secondStaleURL)
        _ = sourceAccessStore.recordSource(url: firstLiveURL, sourceKey: firstSourceKey)
        _ = sourceAccessStore.recordSource(url: secondLiveURL, sourceKey: secondSourceKey)

        let model = ContentViewModel(
            previewMode: false,
            nleSourceAccessStore: sourceAccessStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.replaceNLETimeline(
            with: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstStaleURL.path,
                    startFrame: 0,
                    endFrame: 30,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                ),
                makeNLESaveClip(
                    id: "clip_1_second",
                    order: 1,
                    sourcePath: secondStaleURL.path,
                    startFrame: 30,
                    endFrame: 60,
                    sourceStartFrame: 0,
                    sourceEndFrame: 30,
                    sourceMediaFrameCount: 30
                )
            ],
            selectedClipID: "clip_0_first",
            primaryFPS: 30
        )

        #expect(model.nleRuntimeAssetByClipID["clip_0_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_second"] != nil)
        #expect(model.nleResolvedSourceURLByKey[firstSourceKey]?.standardizedFileURL.path == firstLiveURL.standardizedFileURL.path)
        #expect(model.nleResolvedSourceURLByKey[secondSourceKey]?.standardizedFileURL.path == secondLiveURL.standardizedFileURL.path)
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })
        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
    }

    @Test func openingRecentMediaSessionRestoresStaleFileBackedNLETimelineUsingStoredSourceAccess() async throws {
        let recentSuiteName = "ContentViewModelRecentMediaNLESourceAccessTests.\(UUID().uuidString)"
        let recentDefaults = try #require(UserDefaults(suiteName: recentSuiteName))
        defer { recentDefaults.removePersistentDomain(forName: recentSuiteName) }
        let sourceSuiteName = "ContentViewModelRecentMediaNLESourceAccessSources.\(UUID().uuidString)"
        let sourceDefaults = try #require(UserDefaults(suiteName: sourceSuiteName))
        defer { sourceDefaults.removePersistentDomain(forName: sourceSuiteName) }
        let recentStore = RecentProjectStore(defaults: recentDefaults)
        let sourceAccessStore = NLESourceAccessStore(defaults: sourceDefaults)
        let autosaveStore = SubtitleAutosaveBackupStore(baseDirectoryURL: makeAutosaveDirectory())
        let recorder = AutomationEventRecorder()
        let srtFixture = try makePairedFixture(stem: "recent_media_nle_source_access")
        let firstLiveURL = temporaryNLEVideoURL(filename: "recent-live-first.mov")
        let secondLiveURL = temporaryNLEVideoURL(filename: "recent-live-second.mov")
        try await makeTinyNLEVideo(at: firstLiveURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondLiveURL, frameCount: 30)
        let firstStaleURL = firstLiveURL.deletingLastPathComponent().appendingPathComponent("recent-stale-first.mov")
        let secondStaleURL = secondLiveURL.deletingLastPathComponent().appendingPathComponent("recent-stale-second.mov")
        let firstSourceKey = NLESourceAccessStore.sourceKey(for: firstStaleURL)
        let secondSourceKey = NLESourceAccessStore.sourceKey(for: secondStaleURL)
        _ = sourceAccessStore.recordSource(url: firstLiveURL, sourceKey: firstSourceKey)
        _ = sourceAccessStore.recordSource(url: secondLiveURL, sourceKey: secondSourceKey)

        let context = SubtitleAutosaveBackupContext(
            displayStem: "Recent NLE Source Access",
            rawIdentity: "recent-nle-source-access-\(UUID().uuidString)"
        )
        let autosavedClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: firstStaleURL.path,
                startFrame: 0,
                endFrame: 30,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            ),
            makeNLESaveClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: secondStaleURL.path,
                startFrame: 30,
                endFrame: 60,
                sourceStartFrame: 0,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        let savedAt = Date(timeIntervalSince1970: 1_987_654_321)
        _ = try autosaveStore.writeBackup(
            for: context,
            metadata: SubtitleAutosaveBackupMetadata(
                savedAt: savedAt,
                trigger: "recent_media_nle_source_access_test",
                sourceDisplayName: "Recent NLE Source Access",
                subtitleCount: 1,
                changedSegmentCount: 0,
                projectPath: nil,
                subtitlePath: srtFixture.srtURL.standardizedFileURL.path,
                videoPath: firstLiveURL.standardizedFileURL.path,
                photoLibraryVideoIdentifier: nil,
                subtitleMetadata: nil
            ),
            srtContent: "",
            env: SubtitleAutosaveBackupEnvironment(
                playheadFrame: 30,
                zoomScale: 1,
                editHistory: nil,
                nleTimelineClips: autosavedClips,
                selectedNLEClipID: "clip_1_second",
                nleTimelinePrimaryFPS: 30
            )
        )
        _ = recentStore.recordMediaSession(
            subtitleURL: srtFixture.srtURL,
            videoURL: firstLiveURL,
            photoLibraryVideoIdentifier: nil,
            displayName: "Recent NLE Source Access",
            autosaveContext: context,
            lastTemporarySaveAt: savedAt,
            now: Date(timeIntervalSince1970: 1_987_654_322)
        )

        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            nleSourceAccessStore: sourceAccessStore,
            subtitleAutosaveBackupStore: autosaveStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let entry = try #require(model.recentProjects.first)
        #expect(entry.sourceKind == RecentProjectSourceKind.mediaSession)

        model.openRecentProject(entry)
        await waitForViewModelTasks(until: {
            recorder.events.contains { event, fields in
                event == "nle_multisource_composition_rebuild_completed"
                    && fields["reason"] == .string("project_metadata")
            }
        })
        await waitForViewModelTasks()

        #expect(model.loadedAISSProjectURL == nil)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == srtFixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == firstLiveURL.standardizedFileURL.path)
        #expect(model.nleTimelineClips.map { $0.id } == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map { $0.timelineStartFrame } == [0, 30])
        #expect(model.nleTimelineClips.map { $0.timelineEndFrame } == [30, 60])
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.nleRuntimeAssetByClipID["clip_0_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_second"] != nil)
        #expect(model.nleResolvedSourceURLByKey[firstSourceKey]?.standardizedFileURL.path == firstLiveURL.standardizedFileURL.path)
        #expect(model.nleResolvedSourceURLByKey[secondSourceKey]?.standardizedFileURL.path == secondLiveURL.standardizedFileURL.path)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multiclip_autosave_restored"
                && fields["source_kind"] == .string("media_session")
                && fields["clip_count"] == .int(2)
                && fields["selected_clip_id"] == .string("clip_1_second")
                && hasNonnegativeIntegerField("nle_multiclip_autosave_restore_elapsed_ms", in: fields)
        })
        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(2))
        #expect(rebuildEvent?.1["timeline_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_segment_count"] == .int(2))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })
        #expect(!recorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated" &&
                fields["source"] == .string("media_open")
        })
        #expect(!recorder.events.contains { event, _ in
            event == "video_loaded"
        })
    }

    @Test func photoLibraryProjectRuntimeReattachmentDoesNotAppendDuplicateClip() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "photo-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "photo-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLEPhotoClip(
                    id: "clip_photo_first",
                    order: 0,
                    identifier: "photo-local-first",
                    startFrame: 0,
                    endFrame: 30
                ),
                makeNLEPhotoClip(
                    id: "clip_photo_second",
                    order: 1,
                    identifier: "photo-local-second",
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedClipID: "clip_photo_first",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "unit_test"
        ) { identifier in
            let assetURL = identifier == "photo-local-first" ? firstURL : secondURL
            return PhotoLibraryVideoPlaybackAsset(
                localIdentifier: identifier,
                displayName: "\(identifier).mov",
                asset: AVURLAsset(url: assetURL)
            )
        }

        #expect(reattachedCount == 2)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_photo_first", "clip_photo_second"])
        #expect(model.nleRuntimeAssetByClipID["clip_photo_first"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_photo_second"] != nil)
        let reattachEvent = recorder.events.last { $0.0 == "nle_photo_library_runtime_reattachment_completed" }
        #expect(reattachEvent?.1["reason"] == .string("unit_test"))
        #expect(reattachEvent?.1["requested_clip_count"] == .int(2))
        #expect(reattachEvent?.1["reattached_clip_count"] == .int(2))
        #expect(reattachEvent?.1["failed_clip_count"] == .int(0))
        #expect(reattachEvent?.1["status"] == .string("ok"))
        #expect(hasNonnegativeIntegerField("photo_library_reattach_elapsed_ms", in: reattachEvent?.1 ?? [:]))

        let completed = await waitForAutomationEvent(
            recorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let rebuildEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("photo_library_runtime_reattached")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(2))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))
    }

    @Test func photoLibraryRuntimeReattachmentHonorsPendingPlaybackTap() async throws {
        let recorder = AutomationEventRecorder()
        let firstURL = temporaryNLEVideoURL(filename: "photo-pending-playback-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "photo-pending-playback-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 30)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 30)

        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.replaceNLETimeline(
            with: [
                makeNLEPhotoClip(
                    id: "clip_photo_first",
                    order: 0,
                    identifier: "photo-local-first",
                    startFrame: 0,
                    endFrame: 30
                ),
                makeNLEPhotoClip(
                    id: "clip_photo_second",
                    order: 1,
                    identifier: "photo-local-second",
                    startFrame: 30,
                    endFrame: 60
                )
            ],
            selectedClipID: "clip_photo_first",
            primaryFPS: 30
        )
        model.nlePhotoLibraryRuntimeReattachmentTask?.cancel()
        model.nlePhotoLibraryRuntimeReattachmentTask = nil

        #expect(model.isVideoLoaded)
        model.togglePlayback()

        let skippedEvent = recorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["reason"] == .string("playback_toggle_missing_player")
        }
        #expect(skippedEvent?.1["pending_playback_after_runtime_reattach"] == .bool(true))

        let reattachedCount = await model.reattachNLEPhotoLibraryRuntimeAssets(
            reason: "unit_test"
        ) { identifier in
            let assetURL = identifier == "photo-local-first" ? firstURL : secondURL
            return PhotoLibraryVideoPlaybackAsset(
                localIdentifier: identifier,
                displayName: "\(identifier).mov",
                asset: AVURLAsset(url: assetURL)
            )
        }

        #expect(reattachedCount == 2)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_runtime_reattached") &&
                    fields["starts_playback_when_ready"] == .bool(true) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "video_playback_toggled" &&
                    fields["deferred_nle_player_rebuild"] == .bool(true) &&
                    fields["is_playing"] == .bool(true)
            }
        ))
        #expect(model.isPlaying)
    }

    @Test func nleMultisourceWaveformCacheKeyTracksSourceAndTimelineFingerprint() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("NLEWaveformCacheKeyTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: root)
        }
        let firstURL = root.appendingPathComponent("first.mov")
        let secondURL = root.appendingPathComponent("second.mov")
        try Data("first-video".utf8).write(to: firstURL)
        try Data("second-video".utf8).write(to: secondURL)

        let firstClip = makeNLESaveClip(
            id: "clip_0_first",
            order: 0,
            sourcePath: firstURL.path,
            startFrame: 0,
            endFrame: 90,
            sourceStartFrame: 0,
            sourceEndFrame: 90,
            sourceMediaFrameCount: 120
        )
        let secondClip = makeNLESaveClip(
            id: "clip_1_second",
            order: 1,
            sourcePath: secondURL.path,
            startFrame: 90,
            endFrame: 150,
            sourceStartFrame: 0,
            sourceEndFrame: 60,
            sourceMediaFrameCount: 120,
            fps: 24
        )
        let clips = [firstClip, secondClip]
        let baseKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: 30
        )

        #expect(baseKey == ContentViewModel.nleMultisourceWaveformCacheKey(clips: clips, timelineFPS: 30))
        #expect(baseKey.hasPrefix("nle|v2|timeline_fps=30000|"))
        #expect(baseKey.contains("id=clip_0_first"))
        #expect(baseKey.contains("timeline=0-90"))
        #expect(baseKey.contains("source=0-90-120"))
        #expect(baseKey.contains("source_fps=30000"))
        #expect(baseKey.contains("first.mov"))

        let sourceTrimmedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstURL.path,
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 10,
                    sourceEndFrame: 100,
                    sourceMediaFrameCount: 120
                ),
                secondClip
            ],
            timelineFPS: 30
        )
        let timelineMovedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: firstURL.path,
                    startFrame: 15,
                    endFrame: 105,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 120
                ),
                secondClip
            ],
            timelineFPS: 30
        )
        let fileChangedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: [
                makeNLESaveClip(
                    id: "clip_0_first",
                    order: 0,
                    sourcePath: secondURL.path,
                    startFrame: 0,
                    endFrame: 90,
                    sourceStartFrame: 0,
                    sourceEndFrame: 90,
                    sourceMediaFrameCount: 120
                ),
                secondClip
            ],
            timelineFPS: 30
        )
        let timelineFPSChangedKey = ContentViewModel.nleMultisourceWaveformCacheKey(
            clips: clips,
            timelineFPS: 24
        )

        #expect(sourceTrimmedKey != baseKey)
        #expect(timelineMovedKey != baseKey)
        #expect(fileChangedKey != baseKey)
        #expect(timelineFPSChangedKey != baseKey)
    }

    @Test func selectedNLEClipJoinHealsAdjacentSplitPiecesOnly() throws {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )

        #expect(model.splitNLEClip("clip_1_second", atFrame: 120))
        #expect(model.selectedNLEClipID == "clip_1_second_cut_120")
        model.waveformSpeechRanges = [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.2, end: 4.6)
        ]
        #expect(model.joinSelectedNLEClip(.previous))

        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(model.nleTimelineClips.map(\.order) == [0, 1])
        #expect(model.nleTimelineClips[1].sourceFrameCount == 48)
        #expect(model.nleTimelineClips[1].sourceStartFrame == 0)
        #expect(model.nleTimelineClips[1].sourceEndFrame == 48)
        #expect(model.selectedNLEClipID == "clip_1_second")
        #expect(model.videoState.totalFrames == 150)
        #expect(model.videoState.currentFrame == 120)
        #expect(model.videoState.sourceName == "2 clips")
        #expect(model.waveformSpeechRanges == [
            WaveformSpeechRange(start: 3.2, end: 3.5),
            WaveformSpeechRange(start: 4.2, end: 4.6)
        ])
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_joined"
                && fields["kept_clip_id"] == .string("clip_1_second")
                && fields["removed_clip_id"] == .string("clip_1_second_cut_120")
                && fields["direction"] == .string("previous")
                && fields["timeline_total_frames"] == .int(150)
                && fields["vad_reused"] == .bool(true)
                && fields["speech_range_count_before"] == .int(2)
                && fields["speech_range_count_after"] == .int(2)
                && fields["deleted_speech_range_count"] == .int(0)
                && fields["shifted_speech_range_count"] == .int(0)
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_join_elapsed_ms", in: fields)
        })

        #expect(model.joinSelectedNLEClip(.previous) == false)
        #expect(recorder.events.contains { event, fields in
            event == "nle_clip_join_ignored"
                && fields["clip_id"] == .string("clip_1_second")
                && fields["direction"] == .string("previous")
                && hasNonnegativeOperationElapsed(fields)
                && hasNonnegativeIntegerField("clip_join_elapsed_ms", in: fields)
        })
    }

    @Test func localProjectSavePersistsCurrentNLETimelineManifest() throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.5, text: "Saved multiclip")
        ]
        model.videoState = VideoPresentationState(
            currentTime: 4,
            duration: 5,
            currentFrame: 120,
            totalFrames: 150,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "2 clips"
        )
        model.nleTimelinePrimaryFPS = 30
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLESaveClip(
                id: "clip_1_second_cut_120",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 120,
                sourceStartFrame: 24,
                sourceEndFrame: 54,
                sourceMediaFrameCount: 120,
                fps: 24
            )
        ]
        model.selectedNLEClipID = "clip_1_second_cut_120"
        model.updateVideoCanvasDisplaySettings(
            VideoCanvasDisplaySettings(
                resolutionPreset: .socialVertical1080x1920,
                aspectRatioPreset: .ratio9x16,
                fitMethod: .custom,
                linkedScale: 1.1,
                scaleX: 0.95,
                scaleY: 1.05,
                positionX: 18,
                positionY: -6
            )
        )

        let result = try #require(
            model.saveCurrentLocalProjectSnapshot(reason: "nle_multiclip_test", updatesStatus: false)
        )
        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: result.projectURL)

        #expect(loaded.mappedFields.mode == "multiclip")
        #expect(loaded.mappedFields.clips.map(\.id) == ["clip_0_first", "clip_1_second_cut_120"])
        #expect(loaded.mappedFields.clips.map(\.timelineStartFrame) == [0, 90])
        #expect(loaded.mappedFields.clips.map(\.timelineEndFrame) == [90, 120])
        #expect(loaded.mappedFields.clips.map(\.sourceStartFrame) == [0, 24])
        #expect(loaded.mappedFields.clips.map(\.sourceEndFrame) == [90, 54])
        #expect(loaded.mappedFields.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.resolutionPreset == .socialVertical1080x1920)
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.aspectRatioPreset == .ratio9x16)
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.fitMethod == .custom)
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.linkedScale == 1.1)
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.positionX == 18)
        #expect(loaded.mappedFields.videoCanvasDisplaySettings.positionY == -6)

        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        reopened.loadAISSProject(from: result.projectURL)
        #expect(reopened.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second_cut_120"])
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [90, 120])
        #expect(reopened.nleTimelineClips.map(\.sourceStartFrame) == [0, 24])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [90, 54])
        #expect(reopened.selectedNLEClipID == "clip_1_second_cut_120")
        #expect(reopened.videoCanvasDisplaySettings == loaded.mappedFields.videoCanvasDisplaySettings)
    }

    @Test func localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let firstURL = temporaryNLEVideoURL(filename: "roundtrip-first.mov")
        let secondURL = temporaryNLEVideoURL(filename: "roundtrip-second.mov")
        try await makeTinyNLEVideo(at: firstURL, frameCount: 60)
        try await makeTinyNLEVideo(at: secondURL, frameCount: 60)

        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.5, text: "Round trip subtitle")
        ]
        appendNLEMetadataClip(
            to: model,
            sourceName: firstURL.lastPathComponent,
            sourceURL: firstURL,
            runtimeAsset: AVURLAsset(url: firstURL),
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: secondURL.lastPathComponent,
            sourceURL: secondURL,
            runtimeAsset: AVURLAsset(url: secondURL),
            duration: 2,
            fps: 30,
            resolution: CGSize(width: 160, height: 90)
        )
        #expect(model.focusNLEClip("clip_0_first"))
        #expect(model.splitNLEClip("clip_0_first", atFrame: 30))
        #expect(model.selectedNLEClipID == "clip_0_first_cut_30")
        #expect(
            model.adjustSelectedNLEClip(
                edge: .trailing,
                direction: .shorten,
                frameDelta: 5,
                minimumFrameCount: 2
            )
        )

        let expectedIDs = ["clip_0_first", "clip_0_first_cut_30", "clip_1_second"]
        #expect(model.nleTimelineClips.map(\.id) == expectedIDs)
        #expect(model.nleTimelineClips.map(\.timelineStartFrame) == [0, 30, 60])
        #expect(model.nleTimelineClips.map(\.timelineEndFrame) == [30, 55, 120])
        #expect(model.nleTimelineClips.map(\.sourceStartFrame) == [0, 30, 0])
        #expect(model.nleTimelineClips.map(\.sourceEndFrame) == [30, 55, 60])

        let result = try #require(
            model.saveCurrentLocalProjectSnapshot(reason: "nle_roundtrip_test", updatesStatus: false)
        )
        let loaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: result.projectURL)
        #expect(loaded.mappedFields.clips.map(\.id) == expectedIDs)
        #expect(loaded.mappedFields.selectedNLEClipID == "clip_0_first_cut_30")

        let reopenedRecorder = AutomationEventRecorder()
        let reopened = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                reopenedRecorder.append(event, fields: fields)
            }
        )
        reopened.loadAISSProject(from: result.projectURL)

        #expect(reopened.nleTimelineClips.map(\.id) == expectedIDs)
        #expect(reopened.nleTimelineClips.map(\.timelineStartFrame) == [0, 30, 60])
        #expect(reopened.nleTimelineClips.map(\.timelineEndFrame) == [30, 55, 120])
        #expect(reopened.nleTimelineClips.map(\.sourceStartFrame) == [0, 30, 0])
        #expect(reopened.nleTimelineClips.map(\.sourceEndFrame) == [30, 55, 60])
        #expect(reopened.selectedNLEClipID == "clip_0_first_cut_30")
        #expect(reopened.selectedVideoURL?.standardizedFileURL == firstURL.standardizedFileURL)
        #expect(reopened.nleRuntimeAssetByClipID.keys.sorted() == expectedIDs)
        #expect(reopenedRecorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["source"] == .string("project_metadata")
                && fields["mode"] == .string("replace_project_timeline")
                && fields["clip_count"] == .int(3)
                && fields["selected_clip_id"] == .string("clip_0_first_cut_30")
        })
        #expect(!reopenedRecorder.events.contains { event, fields in
            event == "nle_multiclip_timeline_updated"
                && fields["source"] == .string("media_open")
        })
        #expect(!reopenedRecorder.events.contains { event, _ in
            event == "video_loaded"
        })
        #expect(!reopenedRecorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_skipped" &&
                fields["status"] == .string("missing_runtime_asset")
        })

        let completed = await waitForAutomationEvent(
            reopenedRecorder,
            named: "nle_multisource_composition_rebuild_completed"
        )
        #expect(completed)
        let rebuildEvent = reopenedRecorder.events.last { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(rebuildEvent?.1["clip_count"] == .int(3))
        #expect(rebuildEvent?.1["timeline_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_track_count"] == .int(1))
        #expect(rebuildEvent?.1["composition_video_segment_count"] == .int(4))
        #expect(rebuildEvent?.1["is_player_ready"] == .bool(true))
        #expect(hasNonnegativeIntegerField("composition_rebuild_elapsed_ms", in: rebuildEvent?.1 ?? [:]))
        #expect(!reopenedRecorder.events.contains { event, fields in
            event == "nle_multisource_composition_rebuild_completed" &&
                fields["reason"] == .string("media_open")
        })

        let waveformReloadEvent = reopenedRecorder.events.last { event, fields in
            event == "nle_multisource_waveform_reload_requested" &&
                fields["reason"] == .string("project_metadata")
        }
        #expect(waveformReloadEvent?.1["source_id"] == .string("nle_multisource_composition"))
    }

    @Test func nleTimelineChangesWriteAutosaveEnvironmentWithoutSubtitleEdits() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        appendNLEMetadataClip(
            to: model,
            sourceName: "First.mov",
            duration: 3,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080)
        )
        appendNLEMetadataClip(
            to: model,
            sourceName: "Second.mov",
            duration: 2,
            fps: 24,
            resolution: CGSize(width: 1280, height: 720)
        )

        await waitForViewModelTasks(until: {
            recorder.events.contains { event, fields in
                event == "subtitle_autosave_backup_saved"
                    && fields["nle_clip_count"] == .int(2)
                    && fields["selected_nle_clip_id"] == .string("clip_1_second")
            }
        })

        var files = autosaveFiles(in: backupDirectory)
        var envURL = try #require(files.envURL)
        var metadataURL = try #require(files.metadataURL)
        var env = try loadAutosaveEnvironment(from: envURL)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(metadata.subtitleCount == 0)
        #expect(metadata.changedSegmentCount == 0)
        #expect(env.nleTimelinePrimaryFPS == 30)
        #expect(env.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(env.nleTimelineClips.map(\.timelineStartFrame) == [0, 90])
        #expect(env.nleTimelineClips.map(\.timelineEndFrame) == [90, 150])
        #expect(env.selectedNLEClipID == "clip_1_second")
        #expect(env.videoCanvasDisplaySettings == .default)
        #expect(env.hasVideoCanvasDisplaySettingsPayload)

        #expect(model.focusNLEClip("clip_0_first"))
        await waitForViewModelTasks(until: {
            guard let envURL = autosaveFiles(in: backupDirectory).envURL,
                  let focusedEnv = try? loadAutosaveEnvironment(from: envURL) else {
                return false
            }
            return focusedEnv.selectedNLEClipID == "clip_0_first"
        })

        files = autosaveFiles(in: backupDirectory)
        envURL = try #require(files.envURL)
        metadataURL = try #require(files.metadataURL)
        env = try loadAutosaveEnvironment(from: envURL)
        _ = try loadAutosaveMetadata(from: metadataURL)
        #expect(env.nleTimelineClips.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(env.selectedNLEClipID == "clip_0_first")
    }

    @Test func cutBoundaryChangesWriteAutosaveEnvironmentWithoutSubtitleEdits() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "BoundaryAutosave.mov"
        )
        model.resetSubtitleSaveBaseline()

        model.timelineCutBoundaryCandidates = TimelineCutBoundaryCandidateStore(
            candidates: [
                TimelineCutBoundaryCandidate(frame: 45, kind: .exact),
                TimelineCutBoundaryCandidate(frame: 90, kind: .detected)
            ],
            totalFrames: 120
        )
        model.refreshCutBoundaryUnsavedChanges()

        await waitForViewModelTasks(until: {
            recorder.events.contains { event, fields in
                event == "subtitle_autosave_backup_saved"
                    && fields["cut_boundary_count"] == .int(2)
            }
        })

        let envURL = try #require(autosaveFiles(in: backupDirectory).envURL)
        let env = try loadAutosaveEnvironment(from: envURL)
        #expect(env.hasCutBoundaryPayload)
        #expect(env.cutBoundaries.map(\.frame) == [45, 90])
        #expect(env.cutBoundaries.map(\.kind) == [.exact, .detected])
        #expect(env.cutBoundaries.map(\.status) == ["confirmed", "provisional"])
    }

    @Test func autosaveEnvironmentDecodesLegacyPayloadWithoutNLEFields() throws {
        let data = Data(
            """
            {
              "playheadFrame" : 42,
              "zoomScale" : 1.5
            }
            """.utf8
        )
        let env = try JSONDecoder().decode(SubtitleAutosaveBackupEnvironment.self, from: data)

        #expect(env.playheadFrame == 42)
        #expect(env.zoomScale == 1.5)
        #expect(env.editHistory == nil)
        #expect(env.nleTimelineClips.isEmpty)
        #expect(env.selectedNLEClipID == nil)
        #expect(env.nleTimelinePrimaryFPS == nil)
        #expect(env.cutBoundaries.isEmpty)
        #expect(!env.hasCutBoundaryPayload)
        #expect(env.videoCanvasDisplaySettings == .default)
        #expect(!env.hasVideoCanvasDisplaySettingsPayload)
    }

    @Test func openingRecentProjectAppliesAutosavedNLETimelineOverSavedManifest() throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let backupDirectory = makeAutosaveDirectory()
        let autosaveStore = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let recentSuiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let recentDefaults = try #require(UserDefaults(suiteName: recentSuiteName))
        defer { recentDefaults.removePersistentDomain(forName: recentSuiteName) }
        let recentStore = RecentProjectStore(defaults: recentDefaults)
        let savedModel = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store
        )
        savedModel.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.5, text: "Saved manifest clip")
        ]
        savedModel.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "First.mov"
        )
        savedModel.nleTimelinePrimaryFPS = 30
        savedModel.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            )
        ]
        savedModel.selectedNLEClipID = "clip_0_first"

        let result = try #require(
            savedModel.saveCurrentLocalProjectSnapshot(reason: "recent_autosave_baseline", updatesStatus: false)
        )
        let context = SubtitleAutosaveBackupStore.projectContext(for: result.projectURL)
        let autosavedClips = [
            makeNLESaveClip(
                id: "clip_0_first",
                order: 0,
                sourcePath: "/tmp/First.mov",
                startFrame: 0,
                endFrame: 90,
                sourceStartFrame: 0,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            ),
            makeNLESaveClip(
                id: "clip_1_second",
                order: 1,
                sourcePath: "/tmp/Second.mov",
                startFrame: 90,
                endFrame: 150,
                sourceStartFrame: 0,
                sourceEndFrame: 48,
                sourceMediaFrameCount: 48,
                fps: 24
            )
        ]
        let savedAt = Date(timeIntervalSince1970: 1_234)
        _ = try autosaveStore.writeBackup(
            for: context,
            metadata: SubtitleAutosaveBackupMetadata(
                savedAt: savedAt,
                trigger: "recent_autosave_test",
                sourceDisplayName: result.projectURL.lastPathComponent,
                subtitleCount: 1,
                changedSegmentCount: 0,
                projectPath: result.projectURL.standardizedFileURL.path,
                subtitlePath: result.finalSRTURL.standardizedFileURL.path,
                videoPath: nil,
                photoLibraryVideoIdentifier: nil,
                subtitleMetadata: nil
            ),
            srtContent: "",
            env: SubtitleAutosaveBackupEnvironment(
                playheadFrame: 90,
                zoomScale: 1,
                editHistory: nil,
                nleTimelineClips: autosavedClips,
                selectedNLEClipID: "clip_1_second",
                nleTimelinePrimaryFPS: 30
            )
        )
        _ = recentStore.recordProject(
            url: result.projectURL,
            autosaveContext: context,
            lastTemporarySaveAt: savedAt
        )

        let recorder = AutomationEventRecorder()
        let reopened = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store,
            subtitleAutosaveBackupStore: autosaveStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let entry = try #require(recentStore.load().first)
        reopened.openRecentProject(entry)

        #expect(reopened.nleTimelineClips.map { $0.id } == ["clip_0_first", "clip_1_second"])
        #expect(reopened.nleTimelineClips.map { $0.timelineStartFrame } == [0, 90])
        #expect(reopened.nleTimelineClips.map { $0.timelineEndFrame } == [90, 150])
        #expect(reopened.selectedNLEClipID == "clip_1_second")
        #expect(reopened.hasUnsavedNLETimelineChanges)
        #expect(recorder.events.contains { event, fields in
            event == "nle_multiclip_autosave_restored"
                && fields["clip_count"] == .int(2)
                && fields["selected_clip_id"] == .string("clip_1_second")
                && hasNonnegativeIntegerField("nle_multiclip_autosave_restore_elapsed_ms", in: fields)
        })
    }

    @Test func savingImportedAISSProjectAfterAdGateUpdatesOnlyFinalTrack() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let fixture = try makeAISSProjectFixture()
        let beforeSTT1 = try String(contentsOf: fixture.stt1URL, encoding: .utf8)
        let beforeSTT2 = try String(contentsOf: fixture.stt2URL, encoding: .utf8)

        model.handleImportResult(.success([fixture.projectURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Mobile final saved")

        model.requestSRTExport()
        #expect(model.srtExportAdGatePresentation?.placement == .srtExport)
        model.continueSRTExportAfterAdGate()
        await waitForViewModelTasks()

        let savedFinal = try String(contentsOf: fixture.finalSRTURL, encoding: .utf8)
        let afterSTT1 = try String(contentsOf: fixture.stt1URL, encoding: .utf8)
        let afterSTT2 = try String(contentsOf: fixture.stt2URL, encoding: .utf8)
        #expect(savedFinal.contains("Mobile final saved"))
        #expect(savedFinal.contains("Project final one") == false)
        #expect(afterSTT1 == beforeSTT1)
        #expect(afterSTT2 == beforeSTT2)
        #expect(model.isSRTExportPresented == false)
        #expect(model.srtExportAdGatePresentation == nil)
        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        #expect(localProjectURL.deletingLastPathComponent().standardizedFileURL.path == localProject.directory.standardizedFileURL.path)
        #expect(localProjectURL.lastPathComponent == "Project Fixture.aissproj")
        #expect(localFinalURL.lastPathComponent == "final.srt")
        #expect(model.selectedSrtURL?.standardizedFileURL.path == localFinalURL.standardizedFileURL.path)
        #expect(model.recentProjects.first?.path == localProjectURL.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.localProjectSavedMessage("Project Fixture.aissproj"))
        let localLoaded = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: localProjectURL)
        #expect(localLoaded.subtitles.map(\.text) == ["Mobile final saved", "Project final two"])
        #expect(localLoaded.referenceTracks.map(\.source) == ["STT1", "STT2"])
        #expect(model.unsavedSubtitleChanges.isEmpty)
        #expect(model.projectReferenceTracks.map(\.source) == ["STT1", "STT2"])
        let saveEvent = recorder.events.first { $0.0 == "aiss_project_final_srt_saved" }
        #expect(saveEvent?.1["filename"] == .string("final.srt"))
        #expect(saveEvent?.1["subtitle_count"] == .int(2))
        #expect(saveEvent?.1["reference_track_count"] == .int(2))
        #expect(saveEvent?.1["status"] == .string("ok"))
        let localSaveEvent = recorder.events.first { $0.0 == "local_project_saved" }
        #expect(localSaveEvent?.1["reason"] == .string("project_final_track_save"))
    }
}

private func hasNonnegativeOperationElapsed(_ fields: [String: AutomationLogValue]) -> Bool {
    hasNonnegativeIntegerField("operation_elapsed_ms", in: fields)
}

private func makeNLESaveClip(
    id: String,
    order: Int,
    sourcePath: String,
    timelineTrackID: String = "video_track_0",
    timelineTrackOrder: Int = 0,
    startFrame: Int,
    endFrame: Int,
    sourceStartFrame: Int,
    sourceEndFrame: Int,
    sourceMediaFrameCount: Int,
    fps: Double = 30
) -> AISSProjectMappedClip {
    let timelineFPS = 30.0
    let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
    return AISSProjectMappedClip(
        id: id,
        timelineTrackID: timelineTrackID,
        timelineTrackType: "video",
        timelineTrackOrder: timelineTrackOrder,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: sourcePath),
        displayName: URL(fileURLWithPath: sourcePath).lastPathComponent,
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: timelineFPS),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: timelineFPS),
        sourceFrameCount: sourceFrameCount,
        sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
        sourceStartFrame: sourceStartFrame,
        sourceEndFrame: sourceEndFrame,
        sourceMediaFrameCount: sourceMediaFrameCount,
        sourceMediaDuration: FrameClockSync.time(for: sourceMediaFrameCount, fps: fps),
        fps: fps,
        sourceSize: CGSize(width: 1920, height: 1080)
    )
}

private func makeNLEPhotoClip(
    id: String,
    order: Int,
    identifier: String,
    startFrame: Int,
    endFrame: Int,
    sourceStartFrame: Int = 0,
    sourceEndFrame: Int = 30,
    sourceMediaFrameCount: Int = 30,
    fps: Double = 30
) -> AISSProjectMappedClip {
    let timelineFPS = 30.0
    let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? identifier
    let sourceURL = URL(string: "ph://\(encodedIdentifier)")!
    let sourceFrameCount = max(1, sourceEndFrame - sourceStartFrame)
    return AISSProjectMappedClip(
        id: id,
        timelineTrackID: "video_track_0",
        timelineTrackType: "video",
        timelineTrackOrder: 0,
        order: order,
        kind: .video,
        sourceURL: sourceURL,
        displayName: "\(identifier).mov",
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: timelineFPS),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: timelineFPS),
        sourceFrameCount: sourceFrameCount,
        sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
        sourceStartFrame: sourceStartFrame,
        sourceEndFrame: sourceEndFrame,
        sourceMediaFrameCount: sourceMediaFrameCount,
        sourceMediaDuration: FrameClockSync.time(for: sourceMediaFrameCount, fps: fps),
        fps: fps,
        sourceSize: CGSize(width: 1920, height: 1080)
    )
}

private func hasNonnegativeIntegerField(
    _ key: String,
    in fields: [String: AutomationLogValue]
) -> Bool {
    guard case .int(let elapsedMS)? = fields[key] else {
        return false
    }
    return elapsedMS >= 0
}

@MainActor
private func appendNLEMetadataClip(
    to model: ContentViewModel,
    sourceName: String,
    sourceURL: URL? = nil,
    runtimeAsset: AVAsset? = nil,
    duration: TimeInterval,
    fps: Double,
    resolution: CGSize
) {
    let requestID = UUID()
    model.metadataRequestID = requestID
    model.beginPendingNLETimelineMediaOpen(
        requestID: requestID,
        source: .file(sourceURL ?? URL(fileURLWithPath: "/tmp/\(sourceName)")),
        sourceName: sourceName,
        runtimeAsset: runtimeAsset
    )
    model.applyVideoMetadata(
        VideoFileMetadata(
            duration: duration,
            fps: fps,
            resolution: resolution,
            details: .empty,
            sourceTimecode: nil
        ),
        sourceName: sourceName
    )
}

private func waitForAutomationEvent(
    _ recorder: AutomationEventRecorder,
    named eventName: String,
    attempts: Int = 80
) async -> Bool {
    await waitForAutomationEvent(
        recorder,
        matching: { event, _ in event == eventName },
        attempts: attempts
    )
}

private func waitForAutomationEvent(
    _ recorder: AutomationEventRecorder,
    matching predicate: @escaping (String, [String: AutomationLogValue]) -> Bool,
    attempts: Int = 80
) async -> Bool {
    for _ in 0..<attempts {
        if recorder.events.contains(where: { event, fields in
            predicate(event, fields)
        }) {
            return true
        }
        try? await Task.sleep(nanoseconds: 25_000_000)
    }
    return false
}

private actor BurnedExportProgressRecorder {
    private var samples: [Double] = []

    func append(_ sample: Double) {
        samples.append(sample)
    }

    func hasSamples() -> Bool {
        !samples.isEmpty
    }
}

private func temporaryNLEVideoURL(filename: String) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("ContentViewModelNLEMultisourceTests", isDirectory: true)
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
        .appendingPathComponent(filename)
}

private func makeTinyNLEVideo(
    at url: URL,
    width: Int = 160,
    height: Int = 90,
    frameRate: Int32 = 30,
    frameCount: Int
) async throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try? FileManager.default.removeItem(at: url)

    let videoWriter = try TinyVideoFixtureWriter(
        outputURL: url,
        width: width,
        height: height
    )

    #expect(videoWriter.canAddInput)
    videoWriter.addInput()
    #expect(videoWriter.startWriting())
    videoWriter.startSession()

    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
        let queue = DispatchQueue(label: "ContentViewModelNLEMultisourceTests.writer")
        videoWriter.requestMediaDataWhenReady(on: queue) {
            guard !videoWriter.hasFinished else { return }

            while videoWriter.canAppendMoreFrames(until: frameCount) {
                do {
                    let currentFrame = videoWriter.currentFrame
                    let pixelBuffer = try makeNLEPixelBuffer(width: width, height: height, frame: currentFrame)
                    try videoWriter.append(
                        pixelBuffer,
                        frame: currentFrame,
                        frameRate: frameRate,
                        appendFailure: ContentViewModelNLEVideoError.appendFailed
                    )
                    videoWriter.advanceFrame()
                } catch {
                    videoWriter.markDidFinish()
                    videoWriter.markAsFinished()
                    videoWriter.cancelWriting()
                    continuation.resume(throwing: error)
                    return
                }
            }

            guard videoWriter.hasWrittenAllFrames(frameCount) else { return }
            videoWriter.markDidFinish()
            videoWriter.markAsFinished()
            videoWriter.finishWriting {
                if videoWriter.status == .completed {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: videoWriter.error ?? ContentViewModelNLEVideoError.finishFailed)
                }
            }
        }
    }
}

private func makeNLEPixelBuffer(width: Int, height: Int, frame: Int) throws -> CVPixelBuffer {
    var pixelBuffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(
        kCFAllocatorDefault,
        width,
        height,
        kCVPixelFormatType_32BGRA,
        [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ] as CFDictionary,
        &pixelBuffer
    )
    guard status == kCVReturnSuccess, let pixelBuffer else {
        throw ContentViewModelNLEVideoError.pixelBufferFailed
    }

    CVPixelBufferLockBaseAddress(pixelBuffer, [])
    defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
    guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
        throw ContentViewModelNLEVideoError.pixelBufferFailed
    }
    let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
    let byteCount = bytesPerRow * height
    memset(baseAddress, Int32((frame * 23) % 255), byteCount)
    return pixelBuffer
}

private enum ContentViewModelNLEVideoError: Error {
    case appendFailed
    case finishFailed
    case pixelBufferFailed
}
