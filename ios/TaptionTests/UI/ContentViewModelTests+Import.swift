import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

extension ContentViewModelTests {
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
        let defaults = try #require(UserDefaults(suiteName: "ContentViewModelTests.\(UUID().uuidString)"))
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

    @Test func deleteManagedProjectRemovesProjectFileAssetsAndRecentEntry() throws {
        let localProject = makeLocalProjectStore()
        let defaults = try #require(UserDefaults(suiteName: "ContentViewModelTests.\(UUID().uuidString)"))
        let recentStore = RecentProjectStore(defaults: defaults)
        let saveResult = try localProject.store.save(
            LocalAISSProjectSaveRequest(
                projectName: "Delete Managed",
                subtitles: [SubtitleSegment(index: 1, start: 0, end: 1, text: "Delete")],
                referenceTracks: [],
                speakerColorMode: .plain,
                styleSettings: .desktopDefault,
                videoState: .empty,
                selectedVideoURL: nil,
                selectedPhotoLibraryVideoIdentifier: "PHOTO-ID",
                selectedPhotoLibraryVideoDisplayName: "Photo.mov",
                existingProjectURL: nil
            )
        )
        _ = recentStore.recordProject(url: saveResult.projectURL)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store
        )
        model.presentProjectBrowser()
        let entry = try #require(model.projectBrowserEntries.first)
        let assetsURL = saveResult.projectURL
            .deletingLastPathComponent()
            .appendingPathComponent("Delete Managed.assets", isDirectory: true)

        model.deleteManagedProject(entry)

        #expect(!FileManager.default.fileExists(atPath: saveResult.projectURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(model.projectBrowserEntries.isEmpty)
        #expect(recentStore.load().isEmpty)
        #expect(model.statusMessage == AppUIStrings.localProjectDeletedMessage("Delete Managed.aissproj"))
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

    @Test func importedShortSilenceGapAttachesTwoFramesPerSideBeforeVideoMetadata() throws {
        let model = ContentViewModel(previewMode: false)
        let fps = 30.0
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: FrameClockSync.time(for: 30, fps: fps),
            text: "First"
        )
        let second = SubtitleSegment(
            index: 2,
            start: FrameClockSync.time(for: 34, fps: fps),
            end: FrameClockSync.time(for: 64, fps: fps),
            text: "Second"
        )

        let normalized = model.normalizedImportedSubtitles([first, second], fps: fps)

        #expect(normalized.count == 2)
        #expect(FrameClockSync.frame(for: normalized[0].end, fps: fps) == 32)
        #expect(FrameClockSync.frame(for: normalized[1].start, fps: fps) == 32)
        let rows = SubtitleTimelineRows.rows(
            for: normalized,
            duration: FrameClockSync.time(for: 64, fps: fps),
            fps: fps,
            includeLeading: false,
            includeTrailing: false
        )
        #expect(rows.allSatisfy { !$0.isGap })
    }

    @Test func importedFiveFrameSilenceGapStaysVisibleWithVideoMetadata() throws {
        let model = ContentViewModel(previewMode: false)
        let fps = 30.0
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: fps,
            resolution: .zero,
            sourceName: "gap-threshold.mp4"
        )
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: FrameClockSync.time(for: 30, fps: fps),
            text: "First"
        )
        let second = SubtitleSegment(
            index: 2,
            start: FrameClockSync.time(for: 35, fps: fps),
            end: FrameClockSync.time(for: 65, fps: fps),
            text: "Second"
        )

        let normalized = model.normalizedImportedSubtitles([first, second], fps: fps)

        #expect(normalized.count == 2)
        #expect(FrameClockSync.frame(for: normalized[0].end, fps: fps) == 30)
        #expect(FrameClockSync.frame(for: normalized[1].start, fps: fps) == 35)
        let rows = SubtitleTimelineRows.rows(
            for: normalized,
            duration: FrameClockSync.time(for: 65, fps: fps),
            fps: fps,
            includeLeading: false,
            includeTrailing: false
        )
        #expect(rows.filter(\.isGap).count == 1)
    }

    @Test func importedShortSilenceGapAttachesTwoFramesPerSideWithVideoMetadata() throws {
        let model = ContentViewModel(previewMode: false)
        let fps = 30.0
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 0,
            totalFrames: 150,
            fps: fps,
            resolution: .zero,
            sourceName: "gap-attach.mp4"
        )
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: FrameClockSync.time(for: 30, fps: fps),
            text: "First"
        )
        let second = SubtitleSegment(
            index: 2,
            start: FrameClockSync.time(for: 34, fps: fps),
            end: FrameClockSync.time(for: 64, fps: fps),
            text: "Second"
        )

        let normalized = model.normalizedImportedSubtitles([first, second], fps: fps)

        #expect(normalized.count == 2)
        #expect(FrameClockSync.frame(for: normalized[0].end, fps: fps) == 32)
        #expect(FrameClockSync.frame(for: normalized[1].start, fps: fps) == 32)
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

    @Test func loadingPhotoVideoThenSRTRecordsMixedMediaSessionAsRecent() throws {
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
        #expect(model.recentProjects.isEmpty)

        #expect(model.loadSrt(from: fixture.srtURL))

        let recent = try #require(model.recentProjects.first)
        #expect(recent.sourceKind == .mediaSession)
        #expect(recent.path == fixture.srtURL.standardizedFileURL.path)
        #expect(recent.subtitlePath == fixture.srtURL.standardizedFileURL.path)
        #expect(recent.photoLibraryVideoIdentifier == "photos-first-id")
    }

    @Test func loadingSRTThenPhotoVideoRecordsMixedMediaSessionAsRecent() throws {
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

        let recent = try #require(model.recentProjects.first)
        #expect(recent.sourceKind == .mediaSession)
        #expect(recent.subtitlePath == fixture.srtURL.standardizedFileURL.path)
        #expect(recent.photoLibraryVideoIdentifier == "photos-second-id")
    }

    @Test func openingRecentMixedMediaSessionDoesNotFallbackToOlderAISSProject() throws {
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

        #expect(model.loadedAISSProjectURL == nil)
        #expect(model.selectedSrtURL?.standardizedFileURL.path == mixedFixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedPhotoLibraryVideoIdentifier == "photos-recent-id")
        #expect(model.subtitles.map(\.text) == ["Hello from SRT"])
    }

    @Test func autosaveRestorePreselectsPhotoVideoBeforeRestoringSRT() throws {
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults)
        )
        let fixture = try makePairedFixture(stem: "autosave_photos_srt")
        let metadata = SubtitleAutosaveBackupMetadata(
            savedAt: Date(timeIntervalSince1970: 0),
            trigger: "test",
            sourceDisplayName: fixture.srtURL.lastPathComponent,
            subtitleCount: 1,
            changedSegmentCount: 1,
            projectPath: nil,
            subtitlePath: fixture.srtURL.standardizedFileURL.path,
            videoPath: nil,
            photoLibraryVideoIdentifier: "photos-autosave-id",
            subtitleMetadata: nil
        )

        #expect(model.restoreAutosaveLinkedSourceIfPossible(from: metadata))

        #expect(model.selectedSrtURL?.standardizedFileURL.path == fixture.srtURL.standardizedFileURL.path)
        #expect(model.selectedPhotoLibraryVideoIdentifier == "photos-autosave-id")
        #expect(model.loadedAISSProjectURL == nil)
        #expect(model.recentProjects.first?.sourceKind == .mediaSession)
        #expect(model.recentProjects.first?.photoLibraryVideoIdentifier == "photos-autosave-id")
    }

    @Test func missingRecentProjectIsRemovedAndReportsEnglishStatus() throws {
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
