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

    @Test func openFileTypesIncludeMovieWebMSrtTextAndFCPXMLProject() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.openFileTypes.contains(.movie))
        #expect(model.openFileTypes.contains(.plainText))
        if let webMType = UTType(filenameExtension: "webm") {
            #expect(model.openFileTypes.contains(webMType))
        }
        if let srtType = UTType(filenameExtension: "srt") {
            #expect(model.openFileTypes.contains(srtType))
        }
        if let projectType = UTType(filenameExtension: "fcpxml") {
            #expect(model.openFileTypes.contains(projectType))
        }
    }

    @Test func projectPickerUsesProjectOnlySingleSelectionMode() {
        let model = ContentViewModel(previewMode: false)

        model.presentProjectFilePicker()

        #expect(model.isImportPickerPresented)
        #expect(model.isProjectBrowserPresented == false)
        #expect(model.importPickerAllowsMultipleSelection == false)
        #expect(model.importPickerAllowedContentTypes == model.projectFileTypes)
        if let fcpxmlProjectType = UTType(filenameExtension: "fcpxml") {
            #expect(model.projectFileTypes == [fcpxmlProjectType])
        }
    }

    @Test func projectButtonOpensManagedProjectBrowserWithoutFileImporter() throws {
        let localProject = makeLocalProjectStore()
        let projectFolderURL = localProject.directory.appendingPathComponent("Managed Project", isDirectory: true)
        let projectURL = projectFolderURL.appendingPathComponent("Managed Project.fcpxml")
        try FileManager.default.createDirectory(at: projectFolderURL, withIntermediateDirectories: true)
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let externalProjectURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .notDirectory)
            .appendingPathExtension("fcpxml")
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
        #expect(model.projectBrowserEntries.allSatisfy { $0.sourceKind == .fcpxmlProject })
    }

    @Test func projectBrowserDeleteRemovesManagedProjectAndAssets() throws {
        let localProject = makeLocalProjectStore()
        let projectFolderURL = localProject.directory.appendingPathComponent("Delete Me", isDirectory: true)
        let projectURL = projectFolderURL.appendingPathComponent("Delete Me.fcpxml")
        let assetsURL = projectFolderURL.appendingPathComponent("Delete Me.assets", isDirectory: true)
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
        #expect(model.statusMessage == AppUIStrings.projectDeletedMessage("Delete Me.fcpxml"))
    }

    @Test func importingPlainTextBuildsPacedSubtitleSeedsAndSkipsBlankLines() throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makeTextFixture(stem: "script_lines")

        model.handleImportResult(.success([fixture.textURL]))

        #expect(model.selectedSrtURL == nil)
        #expect(model.subtitles.count == 3)
        #expect(model.subtitles.map(\.text) == ["Line one", "Line two", "Line three"])
        #expect(abs(model.subtitles[0].start - 0.0) < 0.0001)
        #expect(abs(model.subtitles[0].end - 1.2) < 0.0001)
        #expect(abs(model.subtitles[1].start - 1.2) < 0.0001)
        #expect(abs(model.subtitles[1].end - 2.4) < 0.0001)
        #expect(abs(model.subtitles[2].start - 2.4) < 0.0001)
        #expect(abs(model.subtitles[2].end - 3.6) < 0.0001)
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
            companionFolderAccessStore: store
        )
        let fixture = try makePairedFixture(stem: "remember_folder")

        model.handleImportResult(.success([fixture.srtURL]))

        #expect(store.load().map(\.path).contains(fixture.directory.standardizedFileURL.path))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingAISSProjectLoadsEditableFinalSRTTrack() throws {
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
        #expect(model.projectReferenceTracks.first?.rawContent?.contains("Project STT1 candidate") == true)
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

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingPhotoLibraryAISSProjectRestoresVideoRuntimeWithoutReplacingProjectState() async throws {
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
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "project_photo_video_player_ready" &&
                    fields["source"] == .string("photo_library_project") &&
                    fields["item_status"] == .string("ready_to_play") &&
                    fields["player_ready"] == .bool(true)
            }
        ))
        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.videoState.currentFrame == 15)
        #expect(recorder.events.contains { event, fields in
            event == "project_photo_video_loaded"
                && fields["playback_source"] == .string("photos_project_restore")
                && fields["source"] == .string("photo_library")
        })
    }

    @Test func photoLibraryProjectRestoreLimitedMissingAssetPresentsLimitedPicker() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: "Limited Missing Photo Project.aissproj")
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
            },
            photoLibraryAccessOutcomeProvider: { .limited },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.restorePhotoLibraryVideoForProjectLoad(
            localIdentifier: identifier,
            projectURL: projectURL,
            projectDisplayName: "Limited Missing Photo Project"
        )

        #expect(await waitForAutomationEvent(recorder, named: "photo_library_limited_picker_presented"))
        let failedEvent = recorder.events.last { event, _ in event == "project_photo_video_restore_failed" }
        #expect(failedEvent?.1["reason"] == .string("Selected Photos video was not found."))
        let pickerEvent = recorder.events.last { event, _ in event == "photo_library_limited_picker_presented" }
        #expect(pickerEvent?.1["context"] == .string("project_photo_video_restore"))
        #expect(model.statusMessage == AppUIStrings.photoLibraryLimitedSelectionMessage)
        #expect(model.photoLibraryAccessDeniedPromptContext == nil)
    }

    @Test func photoLibraryProjectRestoreAuthorizedMissingAssetKeepsMissingMediaFailure() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: "Authorized Missing Photo Project.aissproj")
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                throw PhotoLibraryVideoPlaybackPipelineError.assetNotFound
            },
            photoLibraryAccessOutcomeProvider: { .granted },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.restorePhotoLibraryVideoForProjectLoad(
            localIdentifier: identifier,
            projectURL: projectURL,
            projectDisplayName: "Authorized Missing Photo Project"
        )

        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restore_failed"))
        await waitForViewModelTasks()
        #expect(!recorder.events.contains { event, _ in event == "photo_library_limited_picker_presented" })
        #expect(model.photoLibraryAccessDeniedPromptContext == nil)
        #expect(model.statusMessage == AppUIStrings.photoVideoOpenFailed("Selected Photos video was not found."))
    }

    @Test func photoLibraryProjectRestoreNotAuthorizedPresentsSettingsPrompt() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let projectURL = FileManager.default.temporaryDirectory
            .appending(path: "Denied Photo Project.aissproj")
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                throw PhotoLibraryVideoPlaybackPipelineError.notAuthorized
            },
            photoLibraryAccessOutcomeProvider: { .denied },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.restorePhotoLibraryVideoForProjectLoad(
            localIdentifier: identifier,
            projectURL: projectURL,
            projectDisplayName: "Denied Photo Project"
        )

        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restore_failed"))
        await waitForViewModelTasks()
        #expect(!recorder.events.contains { event, _ in event == "photo_library_limited_picker_presented" })
        #expect(model.photoLibraryAccessDeniedPromptContext == "project_photo_video_restore")
        #expect(model.statusMessage == AppUIStrings.photoLibraryAccessDeniedStatusMessage)
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func openingRecentPhotoLibraryAISSProjectRestoresAlbumVideoRuntime() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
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

        let videoURL = temporaryNLEVideoURL(filename: "recent-photo-project-restore.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 12)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Recent Photo Project Restore.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))
        await waitForViewModelTasks(until: {
            recorder.events.filter { $0.0 == "project_photo_video_restored" }.count >= 1
        })

        let recent = try #require(model.recentProjects.first)
        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.selectedVideoURL == nil)
        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)

        model.exitEditorSession()
        model.openRecentProject(recent)
        await waitForViewModelTasks(until: {
            recorder.events.filter { $0.0 == "project_photo_video_restored" }.count >= 2
        })

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.selectedVideoURL == nil)
        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(recorder.events.filter { $0.0 == "project_photo_video_restore_requested" }.count >= 2)
        #expect(recorder.events.filter { $0.0 == "project_photo_video_restored" }.count >= 2)
        let tracedEvents = recorder.events.filter { _, fields in
            if case .string? = fields["project_open_trace_id"] {
                return true
            }
            return false
        }
        let traceIDs = Set(tracedEvents.compactMap { _, fields -> String? in
            if case .string(let traceID)? = fields["project_open_trace_id"] {
                return traceID
            }
            return nil
        })
        #expect(traceIDs.count == 1)
        let tracedEventNames = Set(tracedEvents.map(\.0))
        #expect([
            "recent_project_opened",
            "project_loaded",
            "project_photo_video_restore_requested",
            "project_photo_video_loaded",
            "project_photo_video_restored"
        ].allSatisfy { tracedEventNames.contains($0) })
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingAISSProjectRestoresPhotoRuntimeFromTimelineClipSource() async throws {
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

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingPhotoLibraryAISSProjectNormalizesExplicitPHIdentifier() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(identifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "ph://\(encodedIdentifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"media_files\": [\"project_video.mp4\"]",
            with: "\"media_files\": [\"ph://\(identifier)\"]"
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "photo-project-normalized-restore.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 12)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Photo Project Normalized Restore.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingSplitPhotoLibraryAISSProjectRestoresSharedAlbumRuntimeToAllClips() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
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
                            "source_path": "ph://\(encodedIdentifier)",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 30,
                            "source_media_frame_count": 60
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "split-photo-project-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Split Photo Project Runtime.mov",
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
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_photo", "clip_1_photo"])
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(2))
        #expect(model.nleRuntimeAssetByClipID["clip_0_photo"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_photo"] != nil)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_project_runtime_attached") &&
                    fields["clip_count"] == .int(2) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectRestoresSplitClipsWithoutPHSourcePaths() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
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
                            "source_path": "project_video.mp4",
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
                            "source_path": "project_video.mp4",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 30,
                            "source_media_frame_count": 60
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "project-level-photo-split-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Project Level Photo Split Runtime.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_photo", "clip_1_photo"])
        #expect(model.nleTimelineClips.allSatisfy { $0.sourceURL?.scheme?.lowercased() != "ph" })
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(2))
        #expect(model.nleRuntimeAssetByClipID["clip_0_photo"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_photo"] != nil)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_project_runtime_attached") &&
                    fields["clip_count"] == .int(2) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectRestoresCutDerivedSplitClips() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_001",
                            "type": "video",
                            "source_path": "clip_0_001",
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
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269",
                            "type": "video",
                            "source_path": "clip_0_001_cut_3269",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269_cut_3589",
                            "type": "video",
                            "source_path": "clip_0_001_cut_3269_cut_3589",
                            "timeline_start": 2,
                            "timeline_end": 3,
                            "timeline_start_frame": 60,
                            "timeline_end_frame": 90,
                            "source_start_frame": 60,
                            "source_end_frame": 90,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90,
                            "source_media_frame_count": 90
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "project-level-photo-cut-derived-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 90)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Project Level Photo Cut Runtime.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_0_001",
            "clip_0_001_cut_3269",
            "clip_0_001_cut_3269_cut_3589"
        ])
        #expect(model.nleTimelineClips.allSatisfy { $0.sourceURL?.scheme?.lowercased() != "ph" })
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(3))
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269_cut_3589"] != nil)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_project_runtime_attached") &&
                    fields["clip_count"] == .int(3) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectRestoresProjectLocalPHClipIdentifiers() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_001",
                            "type": "video",
                            "source_path": "ph://clip_0_001",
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
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269",
                            "type": "video",
                            "source_path": "ph://clip_0_001_cut_3269",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269_cut_3589",
                            "type": "video",
                            "source_path": "ph://clip_0_001_cut_3269_cut_3589",
                            "timeline_start": 2,
                            "timeline_end": 3,
                            "timeline_start_frame": 60,
                            "timeline_end_frame": 90,
                            "source_start_frame": 60,
                            "source_end_frame": 90,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90,
                            "source_media_frame_count": 90
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "project-local-ph-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 90)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Project Local PH Runtime.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map { $0.sourceURL?.scheme?.lowercased() } == ["ph", "ph", "ph"])
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["status"] == .string("runtime_assets_attached"))
        #expect(restoredEvent?.1["runtime_attachment_status"] == .string("runtime_assets_attached"))
        #expect(restoredEvent?.1["project_reopen_proof_status"] == .string("requires_nle_multisource_player_ready"))
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(3))
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269_cut_3589"] != nil)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_project_runtime_attached") &&
                    fields["clip_count"] == .int(3) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectRestoresNestedCutClipIDsWithStaleSources() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_001",
                            "type": "video",
                            "source_path": "stale_project_slice_001.mov",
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
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269",
                            "type": "video",
                            "source_path": "stale_project_slice_002.mov",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269_cut_3589",
                            "type": "video",
                            "source_path": "stale_project_slice_003.mov",
                            "timeline_start": 2,
                            "timeline_end": 3,
                            "timeline_start_frame": 60,
                            "timeline_end_frame": 90,
                            "source_start_frame": 60,
                            "source_end_frame": 90,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90,
                            "source_media_frame_count": 90
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "project-level-photo-nested-cut-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 90)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Project Level Photo Nested Cut Runtime.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_0_001",
            "clip_0_001_cut_3269",
            "clip_0_001_cut_3269_cut_3589"
        ])
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(3))
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269_cut_3589"] != nil)
        #expect(await waitForAutomationEvent(
            recorder,
            matching: { event, fields in
                event == "nle_multisource_composition_rebuild_completed" &&
                    fields["reason"] == .string("photo_library_project_runtime_attached") &&
                    fields["clip_count"] == .int(3) &&
                    fields["is_player_ready"] == .bool(true)
            }
        ))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectRestoresMixedProjectLocalSplitSources() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_001",
                            "type": "video",
                            "source_path": "ph://\(encodedIdentifier)",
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
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269",
                            "type": "video",
                            "source_path": "ph://clip_0_001_cut_3269",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269_cut_3589",
                            "type": "video",
                            "source_path": "stale_project_slice_003.mov",
                            "timeline_start": 2,
                            "timeline_end": 3,
                            "timeline_start_frame": 60,
                            "timeline_end_frame": 90,
                            "source_start_frame": 60,
                            "source_end_frame": 90,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90,
                            "source_media_frame_count": 90
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "project-level-photo-mixed-split-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 90)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Project Level Photo Mixed Split Runtime.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map(\.id) == [
            "clip_0_001",
            "clip_0_001_cut_3269",
            "clip_0_001_cut_3269_cut_3589"
        ])
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(3))
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269_cut_3589"] != nil)
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectRestoresStalePerClipPhotoIdentifiers() async throws {
        // Owner regression shape (BMW iX3): every split clip still carries a
        // real-format Photos identifier that no longer resolves, while the
        // project-level identifier was refreshed by a later in-session pick.
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let staleIdentifier = "0FA1D9B2-3C44-5D66-8E77-99AA00BB11CC/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let encodedStaleIdentifier = staleIdentifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? staleIdentifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_001",
                            "type": "video",
                            "source_path": "ph://\(encodedStaleIdentifier)",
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
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269",
                            "type": "video",
                            "source_path": "ph://\(encodedStaleIdentifier)",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90
                          },
                          {
                            "id": "clip_0_001_cut_3269_cut_3589",
                            "type": "video",
                            "source_path": "ph://\(encodedStaleIdentifier)",
                            "timeline_start": 2,
                            "timeline_end": 3,
                            "timeline_start_frame": 60,
                            "timeline_end_frame": 90,
                            "source_start_frame": 60,
                            "source_end_frame": 90,
                            "source_duration": 1,
                            "fps": 30,
                            "width": 640,
                            "height": 360,
                            "source_frame_count": 90,
                            "source_media_frame_count": 90
                          }
                        ]
                      }
                    ]
            """
        )
        try manifest.write(to: fixture.projectURL, atomically: true, encoding: .utf8)

        let videoURL = temporaryNLEVideoURL(filename: "project-level-photo-stale-split-runtime.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 90)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Project Level Photo Stale Split Runtime.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(3))
        #expect(model.nleRuntimeAssetByClipID["clip_0_001"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_0_001_cut_3269_cut_3589"] != nil)
        // Persistence self-heal: the stale per-clip identifiers must be
        // rewritten to the identifier that actually restored, so the next
        // save round-trips a resolvable identity.
        let healedURL = URL(string: "ph://\(encodedIdentifier)")
        #expect(model.nleTimelineClips.allSatisfy { $0.sourceURL == healedURL })
        let healedEvent = recorder.events.last { event, _ in
            event == "nle_photo_clip_source_identifier_healed"
        }
        #expect(healedEvent?.1["healed_clip_count"] == .int(3))
        #expect(model.hasUnsavedNLETimelineChanges)
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectDefersStaleSecondFamilyPhotoIdentifiers() throws {
        // Safety guard: a stale second Photos family must NOT inherit the
        // project-level asset of the family that still matches — restoring
        // here would silently attach the wrong video.
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let staleIdentifier = "0FA1D9B2-3C44-5D66-8E77-99AA00BB11CC/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let encodedStaleIdentifier = staleIdentifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? staleIdentifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "video_track_0",
                        "type": "video",
                        "clips": [
                          {
                            "id": "clip_0_001",
                            "type": "video",
                            "source_path": "ph://\(encodedIdentifier)",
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
                            "source_frame_count": 60
                          },
                          {
                            "id": "clip_59_001",
                            "type": "video",
                            "source_path": "ph://\(encodedStaleIdentifier)",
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
                Issue.record("A stale second Photos family must not trigger project-level direct restore")
                throw PhotoLibraryVideoPlaybackPipelineError.requestCancelled
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restored"
        })
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingProjectLevelPhotoLibraryAISSProjectDefersMixedUnidentifiedVideoSources() throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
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
                            "source_path": "project_video.mp4",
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
                            "id": "clip_1_other_file",
                            "type": "video",
                            "source_path": "other_video.mov",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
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
                Issue.record("Mixed unidentified video sources should not use project-level direct Photos restore")
                throw PhotoLibraryVideoPlaybackPipelineError.requestCancelled
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_photo", "clip_1_other_file"])
        #expect(recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restored"
        })
        #expect(model.nleRuntimeAssetByClipID.isEmpty)
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingPhotoLibraryAISSProjectRestoresPHClipsWithNonVideoTypeLabels() async throws {
        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let encodedIdentifier = identifier.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
            ?? identifier
        let fixture = try makeAISSProjectFixture()
        var manifest = try String(contentsOf: fixture.projectURL, encoding: .utf8)
        manifest = manifest.replacingOccurrences(of: #""mode": "single""#, with: #""mode": "multiclip""#)
        manifest = manifest.replacingOccurrences(
            of: "\"primary_path\": \"project_video.mp4\",",
            with: """
            "primary_path": "ph://\(encodedIdentifier)",
                        "media_source": "photo_library",
                        "photo_library_identifier": "\(identifier)",
            """
        )
        manifest = manifest.replacingOccurrences(
            of: "\"tracks\": []",
            with: """
            "tracks": [
                      {
                        "id": "photo_track_0",
                        "type": "media",
                        "clips": [
                          {
                            "id": "clip_0_photo",
                            "type": "photo",
                            "source_path": "ph://\(encodedIdentifier)",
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
                            "source_frame_count": 60
                          },
                          {
                            "id": "clip_1_photo",
                            "type": "photo",
                            "source_path": "ph://\(encodedIdentifier)",
                            "timeline_start": 1,
                            "timeline_end": 2,
                            "timeline_start_frame": 30,
                            "timeline_end_frame": 60,
                            "source_start_frame": 30,
                            "source_end_frame": 60,
                            "source_duration": 1,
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

        let videoURL = temporaryNLEVideoURL(filename: "photo-project-runtime-nonvideo-labels.mov")
        try await makeTinyNLEVideo(at: videoURL, frameCount: 60)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            photoLibraryVideoProjectLoader: { requestedIdentifier in
                #expect(requestedIdentifier == identifier)
                return PhotoLibraryVideoPlaybackAsset(
                    localIdentifier: requestedIdentifier,
                    displayName: "Photo Project Runtime Nonvideo Labels.mov",
                    asset: AVURLAsset(url: videoURL)
                )
            },
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )

        model.handleImportResult(.success([fixture.projectURL]))

        #expect(model.selectedPhotoLibraryVideoIdentifier == identifier)
        #expect(model.nleTimelineClips.map(\.id) == ["clip_0_photo", "clip_1_photo"])
        #expect(!recorder.events.contains { event, _ in
            event == "project_photo_video_restore_deferred_to_nle"
        })
        #expect(await waitForAutomationEvent(recorder, named: "project_photo_video_restored"))
        let restoredEvent = recorder.events.last { event, _ in event == "project_photo_video_restored" }
        #expect(restoredEvent?.1["nle_runtime_attached_clip_count"] == .int(2))
        #expect(model.nleRuntimeAssetByClipID["clip_0_photo"] != nil)
        #expect(model.nleRuntimeAssetByClipID["clip_1_photo"] != nil)
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingMulticlipPhotoLibraryAISSProjectDefersDirectRuntimeRestoreToNLE() throws {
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

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingAISSProjectAppliesFinalTrackSpeakerMetadataSidecar() throws {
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

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func importingAISSProjectRecordsRecentProjectAndReopensFromHome() async throws {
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
        await waitForViewModelTasks(until: {
            model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path
        })

        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
        #expect(recorder.events.contains { $0.0 == "recent_project_recorded" })
        #expect(recorder.events.contains { $0.0 == "recent_project_opened" })
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func openingRecentAISSProjectEmitsCompleteProjectOpenTimingTrace() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentProjectStore = RecentProjectStore(defaults: defaults)
        let fixture = try makeAISSProjectFixture()
        _ = recentProjectStore.recordProject(url: fixture.projectURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentProjectStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let recent = try #require(model.recentProjects.first)
        let requiredEvents = [
            "project_row_touch_down",
            "project_browser_dismiss_started",
            "project_shell_interactive",
            "project_subtitles_first_painted",
            "media_attach_started",
            "media_attach_ready",
            "waveform_deferred_started",
            "project_open_complete"
        ]

        model.recordProjectRowTouchDown(recent, surface: "home_recent")
        model.openRecentProject(recent)
        await waitForViewModelTasks(until: {
            recorder.events.contains { $0.0 == "project_open_complete" }
        })

        let timingEvents = recorder.events.filter { event, _ in
            requiredEvents.contains(event)
        }
        #expect(timingEvents.map { $0.0 } == requiredEvents)
        let traceIDs = Set(timingEvents.compactMap { _, fields -> String? in
            if case .string(let traceID)? = fields["project_open_trace_id"] {
                return traceID
            }
            return nil
        })
        #expect(traceIDs.count == 1)
        #expect(timingEvents.allSatisfy { _, fields in
            fields["project_open_display_name"] == .string("Project Fixture")
        })
        let completeEvent = try #require(timingEvents.last)
        #expect(completeEvent.1["status"] == .string("ok"))
        let waveformEvent = try #require(timingEvents.first { $0.0 == "waveform_deferred_started" })
        #expect(waveformEvent.1["status"] == .string("not_scheduled_no_runtime_media"))
        let projectLoadedEvent = try #require(recorder.events.last { $0.0 == "project_loaded" })
        #expect(projectLoadedEvent.1["project_open_display_name"] == .string("Project Fixture"))
        #expect(projectLoadedEvent.1["project_open_trace_id"] != nil)
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func openingRecentAISSProjectReturnsBeforeEditableTrackLoadCompletes() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentProjectStore = RecentProjectStore(defaults: defaults)
        let fixture = try makeAISSProjectFixture()
        _ = recentProjectStore.recordProject(url: fixture.projectURL)
        let loaderCanFinish = DispatchSemaphore(value: 0)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            projectEditableTrackLoader: { url in
                _ = loaderCanFinish.wait(timeout: .now() + 1)
                return try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: url)
            },
            recentProjectStore: recentProjectStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let recent = try #require(model.recentProjects.first)

        model.recordProjectRowTouchDown(recent, surface: "home_recent")
        model.openRecentProject(recent)

        #expect(model.loadedAISSProjectURL == nil)
        #expect(recorder.events.contains { $0.0 == "project_open_background_load_started" })

        loaderCanFinish.signal()
        await waitForViewModelTasks(until: {
            model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path
        })

        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(recorder.events.contains { event, fields in
            event == "project_open_background_load_finished"
                && fields["status"] == .string("loaded")
        })
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func openingRecentFileBackedAISSProjectDefersMediaAttachUntilShellInteractive() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentProjectStore = RecentProjectStore(defaults: defaults)
        let fixture = try makeAISSProjectFixture()
        let mediaURL = fixture.projectURL.deletingLastPathComponent()
            .appending(path: "project_video.mp4")
        #expect(FileManager.default.createFile(atPath: mediaURL.path(), contents: Data()))
        _ = recentProjectStore.recordProject(url: fixture.projectURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentProjectStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let recent = try #require(model.recentProjects.first)
        let requiredEvents = [
            "project_row_touch_down",
            "project_browser_dismiss_started",
            "project_shell_interactive",
            "project_subtitles_first_painted",
            "media_attach_started",
            "media_attach_ready",
            "waveform_deferred_started",
            "project_open_complete"
        ]

        model.recordProjectRowTouchDown(recent, surface: "home_recent")
        model.openRecentProject(recent)
        await waitForViewModelTasks(until: {
            recorder.events.contains { $0.0 == "project_open_complete" }
        })

        let timingEvents = recorder.events.filter { event, _ in
            requiredEvents.contains(event)
        }
        #expect(timingEvents.map { $0.0 } == requiredEvents)
        let allEventNames = recorder.events.map(\.0)
        let shellIndex = try #require(allEventNames.firstIndex(of: "project_shell_interactive"))
        let mediaAttachIndex = try #require(allEventNames.firstIndex(of: "media_attach_started"))
        let videoLoadedIndex = try #require(allEventNames.firstIndex(of: "video_loaded"))
        #expect(shellIndex < mediaAttachIndex)
        #expect(shellIndex < videoLoadedIndex)
        #expect(model.selectedVideoURL?.standardizedFileURL.path == mediaURL.standardizedFileURL.path)
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func openingRecentFileBackedAISSProjectHidesPreviousWaveformUntilCompletedLoad() async throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentProjectStore = RecentProjectStore(defaults: defaults)
        let fixture = try makeAISSProjectFixture()
        let mediaURL = fixture.projectURL.deletingLastPathComponent()
            .appending(path: "project_video.mp4")
        #expect(FileManager.default.createFile(atPath: mediaURL.path(), contents: Data()))
        _ = recentProjectStore.recordProject(url: fixture.projectURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            waveformLoader: { request in
                let requestID = request.requestID
                let durationHint = request.durationHint
                return Task.detached(priority: .utility) {
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 50_000_000)
                    }
                    return WaveformAsyncLoadResult(
                        requestID: requestID,
                        waveform: WaveformPeakResult(waveform: [], duration: durationHint ?? 0),
                        cache: .empty,
                        elapsedMilliseconds: 0,
                        isCancelled: true,
                        cacheHit: false,
                        cacheSource: "cancelled"
                    )
                }
            },
            recentProjectStore: recentProjectStore,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let previousPeaks: [Float] = [0.1, 0.3, 0.8, 0.2]
        model.waveformPeaks = previousPeaks
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: previousPeaks,
            duration: 1,
            fps: 30,
            sourceID: "previous-project"
        )
        model.waveformSpeechRanges = [WaveformSpeechRange(start: 0.1, end: 0.4)]
        let recent = try #require(model.recentProjects.first)

        model.recordProjectRowTouchDown(recent, surface: "home_recent")
        model.openRecentProject(recent)
        await waitForViewModelTasks(until: {
            recorder.events.contains { $0.0 == "project_open_complete" }
        })

        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.waveformSpeechRanges.isEmpty)
        #expect(model.waveformLoadState.isLoading)
        let clearEvent = try #require(recorder.events.last { event, _ in
            event == "project_open_waveform_surface_cleared"
        })
        #expect(clearEvent.1["prior_waveform_peak_count"] == .int(previousPeaks.count))
        #expect(clearEvent.1["prior_waveform_cache_level_count"] != .int(0))
        #expect(clearEvent.1["prior_speech_range_count"] == .int(1))
        #expect(clearEvent.1["status"] == .string("hidden_until_complete"))
        let allEventNames = recorder.events.map(\.0)
        let shellIndex = try #require(allEventNames.firstIndex(of: "project_shell_interactive"))
        let clearIndex = try #require(allEventNames.firstIndex(of: "project_open_waveform_surface_cleared"))
        let waveformDeferredIndex = try #require(allEventNames.firstIndex(of: "waveform_deferred_started"))
        #expect(shellIndex < clearIndex)
        #expect(clearIndex < waveformDeferredIndex)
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
        #expect(model.recentProjects.isEmpty)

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

    @Test func localProjectFolderEntriesAppearInProjectBrowserOnLaunch() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let projectFolderURL = localProject.directory.appendingPathComponent("Folder Managed", isDirectory: true)
        try FileManager.default.createDirectory(at: projectFolderURL, withIntermediateDirectories: true)
        let projectURL = projectFolderURL.appendingPathComponent("Folder Managed.fcpxml")
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)

        let store = RecentProjectStore(defaults: defaults)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: store,
            localProjectStore: localProject.store
        )

        let entry = try #require(model.projectBrowserEntries.first)
        #expect(entry.displayName == "Folder Managed")
        #expect(entry.path == projectURL.standardizedFileURL.path)
        #expect(entry.sourceKind == .fcpxmlProject)
        #expect(model.recentProjects.isEmpty)
    }

    @Test func openRecentProjectUsesBookmarkResolvedURLWhenStoredPathIsOutdated() async throws {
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
        await waitForViewModelTasks(until: {
            model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path
        })

        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == fixture.projectURL.standardizedFileURL.path)
        #expect(model.selectedSrtURL?.lastPathComponent == "final.srt")
        #expect(model.subtitles.map(\.text) == ["Project final one", "Project final two"])
        #expect(model.statusMessage == AppUIStrings.projectLoadedMessage("Project Fixture", subtitleCount: 2))
    }

    @Test(.disabled("Legacy .aissproj compatibility was intentionally removed")) func openingSRTAfterAISSProjectClearsReferenceTracks() throws {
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


    /// Owner device bug (v333): reopening the SAME project worked (synchronous
    /// prefetch fast path) while switching to a DIFFERENT project never
    /// entered the editor — open-scoped tasks survived the trip Home.
    @Test func exitEditorSessionCancelsOpenScopedTasksAndPrefetchState() throws {
        let model = ContentViewModel(previewMode: false)
        let openTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 60_000_000_000) }
        let prefetchTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 60_000_000_000) }
        model.projectOpenLoadTask = openTask
        model.projectBrowserPrefetchTask = prefetchTask
        model.projectBrowserPrefetchEntryID = "stale-entry"
        model.projectBrowserPrefetchedResult = nil

        model.exitEditorSession()

        #expect(openTask.isCancelled)
        #expect(prefetchTask.isCancelled)
        #expect(model.projectOpenLoadTask == nil)
        #expect(model.projectBrowserPrefetchTask == nil)
        #expect(model.projectBrowserPrefetchEntryID == nil)
        #expect(model.projectBrowserPrefetchedResult == nil)
    }

    @Test func openingADifferentProjectAfterExitLoadsTheNewProject() throws {
        // Drives the preloaded-result application step (the same one the
        // recent-open loader feeds) instead of handleImportResult: the
        // fixture-import prerequisite belongs to the known pre-existing
        // AISS-import empty-model family and must not gate this transition
        // regression (Dex: first fixture import already yields nil).
        let model = ContentViewModel(previewMode: false)
        let first = try makePreloadedAISSProjectLoad()
        model.loadAISSProject(from: first.url, preloadedResult: first.result)
        #expect(model.loadedAISSProjectURL?.standardizedFileURL == first.url.standardizedFileURL)

        model.exitEditorSession()
        #expect(model.loadedAISSProjectURL == nil)

        let second = try makePreloadedAISSProjectLoad()
        model.loadAISSProject(from: second.url, preloadedResult: second.result)

        #expect(model.loadedAISSProjectURL?.standardizedFileURL == second.url.standardizedFileURL)
        #expect(model.loadedAISSProjectURL?.standardizedFileURL != first.url.standardizedFileURL)
        #expect(model.subtitles.isEmpty == false)
    }

    private func makePreloadedAISSProjectLoad() throws -> (url: URL, result: AISSProjectEditableTrackLoadResult) {
        let fixture = try makeAISSProjectFixture()
        let document = try AISSProjectReader.read(
            data: Data(contentsOf: fixture.projectURL),
            sourceURL: fixture.projectURL
        )
        let result = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: document) { url in
            (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }
        return (fixture.projectURL, result)
    }
}
