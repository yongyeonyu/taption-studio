import AVFoundation
import CoreGraphics
import Foundation
import UniformTypeIdentifiers
import Testing
@testable import Taption

// Save / export coverage for the paid-upfront, no-ads app. Every export runs
// directly (no ad gate); SRT save routes in place / into the project. These are
// the non-ad tests recovered from the removed monetization test file, adapted to
// the direct-save flow.
extension ContentViewModelTests {
    @Test func speakerColorSavePromptsWhenSpeakerAssignmentsExist() async {
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: EditorInterfaceSettings(subtitleSaveFormat: .speakerColorTags)
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSRTExport()
        await waitForViewModelTasks()

        #expect(model.subtitleSpeakerSavePrompt?.suggestedMode == .speakerColorTags)
        #expect(model.isSRTExportPresented == false)

        model.confirmSpeakerTaggedSRTSave(useSpeakerColors: true)

        #expect(model.subtitleSpeakerSavePrompt == nil)
        let isSaved = model.statusMessage.hasPrefix("Project saved:")
        #expect(model.isSRTExportPresented == true || isSaved)
        if !isSaved {
            #expect(model.srtExportDocument.content.contains("<font color=\"#579DFF\">Hello</font>"))
        }
    }

    @Test func fcpxmlExportAutoSavesSRTSidecarBeforeProjectExport() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appendingPathComponent("Clip One.mov")
        try Data([0x00, 0x01]).write(to: videoURL)
        let model = ContentViewModel(previewMode: true)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestFCPXMLExport()
        await waitForViewModelTasks(until: { model.fcpxmlExportPreparedURL != nil })

        let preparedURL = try #require(model.fcpxmlExportPreparedURL)
        let exportURLs = model.fcpxmlExportPreparedExportURLs
        let sidecarURL = try #require(exportURLs.first { $0.pathExtension.lowercased() == "srt" })
        let copiedVideoURL = try #require(exportURLs.first { $0.pathExtension.lowercased() == "mov" })
        let sidecar = try String(contentsOf: sidecarURL, encoding: .utf8)
        let xml = try String(contentsOf: preparedURL, encoding: .utf8)

        #expect(model.isSRTExportPresented == false)
        #expect(model.isFCPXMLExportPickerPresented == true)
        #expect(preparedURL.pathExtension == "fcpxml")
        #expect(exportURLs == [preparedURL, sidecarURL, copiedVideoURL])
        #expect(preparedURL.deletingLastPathComponent() == sidecarURL.deletingLastPathComponent())
        #expect(copiedVideoURL != videoURL)
        #expect(try Data(contentsOf: copiedVideoURL) == Data([0x00, 0x01]))
        #expect(sidecar.contains("Hello"))
        #expect(xml.contains(#"<media-rep kind="original-media" src="Clip%20One.mov"/>"#))

        model.handleFCPXMLExportPickerCompletion(.success(exportURLs))
        #expect(FileManager.default.fileExists(atPath: sidecarURL.path) == false)
        #expect(FileManager.default.fileExists(atPath: videoURL.path) == true)
    }

    @Test func fcpxmlIncludeVideoReportsInProgressStateBeforePickerPresentation() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("Clip Large.mov")
        try Data(repeating: 0x5A, count: 96_000_000).write(to: videoURL)

        let model = ContentViewModel(previewMode: true)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestFCPXMLExport()

        var observedInProgressState = false
        for _ in 0..<120 {
            if model.isSubtitleVideoExportInProgress,
               model.subtitleVideoExportOperation == .fcpxmlIncludeVideo,
               model.subtitleVideoExportProgress > 0,
               model.isFCPXMLExportPickerPresented == false {
                observedInProgressState = true
                break
            }
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        #expect(observedInProgressState)

        for _ in 0..<240 where model.isFCPXMLExportPickerPresented == false {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }

        let preparedURL = try #require(model.fcpxmlExportPreparedURL)
        let exportURLs = model.fcpxmlExportPreparedExportURLs
        #expect(model.isSubtitleVideoExportInProgress == false)
        #expect(model.subtitleVideoExportOperation == nil)
        #expect(model.isFCPXMLExportPickerPresented == true)
        #expect(preparedURL.pathExtension == "fcpxml")
        #expect(exportURLs.count == 3)
    }

    @Test func fcpxmlExportExcludeVideoPreparesSubtitleOnlyProjectAutomatically() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let videoURL = directory.appendingPathComponent("clip.mov")
        try Data([0x00, 0x01]).write(to: videoURL)
        let model = ContentViewModel(previewMode: true)
        model.selectedVideoURL = videoURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Caption")]

        model.requestFCPXMLExport(videoMode: .excludeVideo)
        await waitForViewModelTasks(until: { model.fcpxmlExportPreparedURL != nil })

        let preparedURL = try #require(model.fcpxmlExportPreparedURL)
        let exportURLs = model.fcpxmlExportPreparedExportURLs
        let sidecarURL = try #require(exportURLs.first { $0.pathExtension.lowercased() == "srt" })
        let xml = try String(contentsOf: preparedURL, encoding: .utf8)
        #expect(model.isFCPXMLExportPickerPresented == true)
        #expect(preparedURL.pathExtension == "fcpxml")
        #expect(exportURLs == [preparedURL, sidecarURL])
        #expect(xml.contains(#"<fcpxml version="1.10">"#))
        #expect(!xml.contains("<media-rep "))

        model.handleFCPXMLExportPickerCompletion(.success(exportURLs))
    }

    @Test func lumaNewProjectPreparesPackageAutomatically() async throws {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let videoURL = directory.appendingPathComponent("Luma Clip.mov")
        try Data((0..<8192).map { UInt8($0 % 251) }).write(to: videoURL)
        let model = ContentViewModel(previewMode: true)
        model.selectedVideoURL = videoURL
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello Luma"),
            SubtitleSegment(index: 2, start: 1.2, end: 2, text: "Second")
        ]

        model.requestLumaExport(action: .newProject)
        await waitForViewModelTasks(until: { model.lumaPreparedPrimaryURL != nil })

        let packageURL = try #require(model.lumaPreparedPrimaryURL)
        let exportURLs = model.lumaPreparedExportURLs
        let preparedDirectoryURL = try #require(model.lumaPreparedDirectoryURL)
        #expect(model.isLumaExportPickerPresented == true)
        #expect(model.statusMessage == AppUIStrings.lumaProjectReadyMessage)
        #expect(packageURL.pathExtension == "lfpackage")
        #expect(exportURLs == [packageURL])
        #expect(packageURL.deletingLastPathComponent() == preparedDirectoryURL)
        #expect(FileManager.default.fileExists(atPath: packageURL.path))

        model.handleLumaExportPickerCompletion(.success(exportURLs))
        #expect(FileManager.default.fileExists(atPath: packageURL.path) == false)
    }

    @Test func srtSaveOffersPlainSpeakerModeAndExportsPlainSRT() async {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSRTExport()
        await waitForViewModelTasks()

        #expect(model.subtitleSpeakerSavePrompt?.suggestedMode == .plain)
        model.confirmSpeakerTaggedSRTSave(useSpeakerColors: false)
        await waitForViewModelTasks()

        #expect(model.subtitleSpeakerSavePrompt == nil)
        let isSaved = model.statusMessage.hasPrefix("Project saved:")
        #expect(model.isSRTExportPresented == true || isSaved)
        if !isSaved {
            #expect(!model.srtExportDocument.content.contains("<font color="))
        }
    }

    @Test(.disabled("Save now writes the managed folder FCPXML project")) func directSaveOverwritesLoadedSRTFile() async throws {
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
        let fixture = try makePairedFixture(stem: "direct_save")
        // Subtitle-only session: with a video attached, Save routes to the FCPXML project writer.
        try FileManager.default.removeItem(at: fixture.videoURL)

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Saved over current file")

        model.requestSRTExport()
        await waitForViewModelTasks()

        let saved = try String(contentsOf: fixture.srtURL, encoding: .utf8)
        #expect(saved.contains("Saved over current file"))
        #expect(model.isSRTExportPresented == false)
        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        #expect(localProjectURL.pathExtension == "aissproj")
        #expect(localFinalURL.lastPathComponent == "final.srt")
        #expect(model.selectedSrtURL?.standardizedFileURL.path == localFinalURL.standardizedFileURL.path)
        #expect(model.recentProjects.first?.path == localProjectURL.standardizedFileURL.path)
        let savedLocalFinal = try String(contentsOf: localFinalURL, encoding: .utf8)
        #expect(savedLocalFinal.contains("Saved over current file"))
        #expect(model.unsavedSubtitleChanges.isEmpty)
        let saveEvent = recorder.events.first { $0.0 == "srt_export_completed" }
        #expect(saveEvent?.1["save_action"] == .string("save"))
        #expect(saveEvent?.1["save_mode"] == .string("direct"))
    }

    @Test(.disabled("Save now writes the managed folder FCPXML project")) func saveWithoutLoadedSRTCreatesManagedProjectFile() async throws {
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
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Album Video.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "New project line")
        ]

        model.requestSRTExport()
        await waitForViewModelTasks()

        let localProjectURL = try #require(model.loadedAISSProjectURL)
        let localFinalURL = try #require(model.projectEditableFinalTrackURL)
        #expect(model.isSRTExportPresented == false)
        #expect(localProjectURL.lastPathComponent == "Album Video.aissproj")
        #expect(FileManager.default.fileExists(atPath: localProjectURL.path))
        #expect(FileManager.default.fileExists(atPath: localFinalURL.path))
        #expect(model.selectedSrtURL?.standardizedFileURL.path == localFinalURL.standardizedFileURL.path)
        #expect(model.recentProjects.first?.path == localProjectURL.standardizedFileURL.path)
        let loadedLocalProject = try AISSProjectEditableTrackLoader.loadEditableFinalTrack(from: localProjectURL)
        #expect(loadedLocalProject.document.video.displayName == "Album Video.mov")
        #expect(loadedLocalProject.subtitles.map(\.text) == ["New project line"])
        let localSaveEvent = recorder.events.first { $0.0 == "local_project_saved" }
        #expect(localSaveEvent?.1["reason"] == .string("save_action"))
    }

    @Test func projectSaveWritesFCPXMLAndCoalescesRepeatedTaps() async throws {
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
        model.selectedPhotoLibraryVideoIdentifier = "photos-project-save-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Photos Project.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Saved project line")
        ]

        model.requestProjectSave()
        model.requestProjectSave()
        #expect(model.statusMessage == AppUIStrings.localProjectSavingMessage)

        await waitForViewModelTasks(until: {
            model.statusMessage.hasPrefix("Project saved:")
        })

        let projectURL = try #require(model.loadedAISSProjectURL)
        #expect(projectURL.pathExtension == "fcpxml")
        #expect(FileManager.default.fileExists(atPath: projectURL.path))
        #expect(recorder.events.filter { $0.0 == "srt_export_requested" }.count == 1)
        #expect(recorder.events.filter { $0.0 == "fcpxml_project_saved" }.count == 1)
        #expect(recorder.events.filter { $0.0 == "project_save_duplicate_ignored" }.count == 1)
    }

    @Test func projectSaveUpdatesSubtitleAndCompleteAssetsPackageThenClearsDirtyState() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        let vadCacheKey = "project-save-vad-\(UUID().uuidString)"
        defer {
            WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: vadCacheKey)
            try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent())
        }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "photos-complete-project-save-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Complete Project.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Initial project line")
        ]
        WaveformSpeechRegionCombinedDiskCache.store(
            AudioWaveformSpeechExtractionResult(
                waveform: WaveformPeakResult(waveform: [0.2, 0.8], duration: 3),
                speech: AudioSpeechRegionExtractionResult(
                    speechRanges: [WaveformSpeechRange(start: 0.3, end: 2.4)],
                    duration: 3,
                    detectorLabel: "test-detector",
                    detectorSource: "test-source"
                )
            ),
            for: vadCacheKey
        )
        model.waveformVADProjectAssetResolvedCacheKey = vadCacheKey

        model.requestProjectSave()
        await waitForViewModelTasks(until: {
            model.statusMessage.hasPrefix("Project saved:")
                && model.explicitProjectSaveTask == nil
        })

        let projectURL = try #require(model.loadedAISSProjectURL)
        let subtitleID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(
            for: subtitleID,
            to: "Updated project subtitle\nSpeaker-tagged second line"
        )
        model.assignNextSpeaker(to: subtitleID, lineIndex: 0, lineCount: 2)
        #expect(model.hasUnsavedPersistenceMetadataChanges)

        model.requestProjectSave()
        await waitForViewModelTasks(until: {
            model.statusMessage.hasPrefix("Project saved:")
                && !model.hasUnsavedPersistenceMetadataChanges
                && model.explicitProjectSaveTask == nil
        })

        let assetsURL = TaptionFCPXMLProjectWriter.assetsDirectoryURL(for: projectURL)
        let srtURL = TaptionFCPXMLProjectWriter.srtSidecarURL(for: projectURL)
        let stateURL = TaptionFCPXMLProjectWriter.sidecarURL(for: projectURL)
        let manifestURL = TaptionFCPXMLProjectWriter.manifestURL(for: projectURL)
        #expect(FileManager.default.fileExists(atPath: projectURL.path))
        #expect(FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(FileManager.default.fileExists(atPath: srtURL.path))
        #expect(FileManager.default.fileExists(atPath: stateURL.path))
        #expect(FileManager.default.fileExists(atPath: manifestURL.path))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL).path
        ))
        let savedSRT = try String(contentsOf: srtURL, encoding: .utf8)
        #expect(savedSRT.contains("Updated project subtitle"))
        #expect(savedSRT.contains("Speaker-tagged second line"))
        #expect(try TaptionFCPXMLProjectAssetsReader.validatedState(for: projectURL) != nil)
        #expect(!model.hasUnsavedPersistenceMetadataChanges)
        #expect(model.subtitleSpeakerSavePrompt == nil)
        #expect(recorder.events.filter { $0.0 == "fcpxml_project_saved" }.count == 2)
        #expect(recorder.events.contains {
            $0.0 == "project_vad_asset_saved"
                && $0.1["saved"] == .bool(true)
                && $0.1["status"] == .string("ok")
        })
    }

    @Test func editModeDefersAutosaveAndSavesExactlyOnceWhenEditingEnds() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "photos-edit-mode-autosave-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Edit Mode Autosave.mov"
        )
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1.2,
            text: "Initial edit-mode line"
        )
        model.subtitles = [subtitle]
        model.resetSubtitleSaveBaseline()

        model.setSubtitleEditingSessionActive(true)
        model.updateSubtitleText(for: subtitle.id, to: "First live edit")
        model.updateSubtitleText(for: subtitle.id, to: "Second live edit")
        await waitForViewModelTasks()

        #expect(model.hasUnsavedPersistenceMetadataChanges)
        #expect(recorder.events.filter { $0.0 == "fcpxml_project_saved" }.isEmpty)

        model.setSubtitleEditingSessionActive(false)
        await waitForViewModelTasks(until: {
            recorder.events.contains {
                $0.0 == "fcpxml_project_saved"
                    && $0.1["reason"] == .string("edit_mode_exit")
            }
        })

        let saveEvents = recorder.events.filter { $0.0 == "fcpxml_project_saved" }
        #expect(saveEvents.count == 1)
        #expect(saveEvents.first?.1["reason"] == .string("edit_mode_exit"))
        #expect(!model.hasUnsavedPersistenceMetadataChanges)

        model.setSubtitleEditingSessionActive(false)
        await waitForViewModelTasks()
        #expect(recorder.events.filter { $0.0 == "fcpxml_project_saved" }.count == 1)
    }

    @Test(.disabled("Save now writes the managed folder FCPXML project")) func directSaveWritesSubtitleMetadataSidecarAndReloadRestoresSpeakerAvatarState() async throws {
        let model = ContentViewModel(previewMode: false)
        let fixture = try makePairedFixture(stem: "direct_save_metadata")
        try FileManager.default.removeItem(at: fixture.videoURL)
        let avatarToken = SpeakerAvatarCatalog.assetToken(for: "imported-demo")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Line 1\nLine 2")
        model.assignNextSpeaker(to: firstID, lineIndex: 0, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)

        var style = model.subtitleStyleSettings
        style.speakerS1Prefix = "[A]"
        style.speakerS2Prefix = "[B]"
        style.speakerS1Image = avatarToken
        style.speakerS2Image = "mic.fill"
        style.speakerS1AvatarCropMode = .original
        model.applySubtitleStyleSettings(style)

        model.requestSRTExport()
        await waitForViewModelTasks()

        let sidecarURL = SubtitleMetadataSidecar.sidecarURL(forSRTURL: fixture.srtURL)
        let sidecar = try #require(try SubtitleMetadataSidecar.loadIfPresent(alongside: fixture.srtURL))
        #expect(FileManager.default.fileExists(atPath: sidecarURL.path))
        #expect(sidecar.styleSettings.speakerS1Prefix == "[A]")
        #expect(sidecar.styleSettings.speakerS1Image == avatarToken)

        let reopened = ContentViewModel(previewMode: false)
        reopened.handleImportResult(.success([fixture.srtURL]))

        #expect(reopened.subtitleStyleSettings.speakerS1Prefix == "[A]")
        #expect(reopened.subtitleStyleSettings.speakerS2Prefix == "[B]")
        #expect(reopened.subtitleStyleSettings.speakerS1Image == avatarToken)
        #expect(reopened.subtitles.first?.resolvedSpeakerLineAssignments(lineCount: 2) == ["00", "01"])
    }

    @Test func directSaveCanWriteSpeakerColorTaggedSRT() async throws {
        let model = ContentViewModel(
            previewMode: false,
            editorInterfaceSettings: EditorInterfaceSettings(subtitleSaveFormat: .speakerColorTags)
        )
        let fixture = try makePairedFixture(stem: "speaker_color_direct_save")
        try FileManager.default.removeItem(at: fixture.videoURL)

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Line 1\nLine 2")
        model.assignNextSpeaker(to: firstID, lineIndex: 0, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)
        model.assignNextSpeaker(to: firstID, lineIndex: 1, lineCount: 2)

        model.requestSRTExport()
        await waitForViewModelTasks()
        model.confirmSpeakerTaggedSRTSave(useSpeakerColors: true)
        await waitForViewModelTasks()

        let saved = try String(contentsOf: fixture.srtURL, encoding: .utf8)
        #expect(saved.contains("<font color=\"#579DFF\">Line 1</font>"))
        #expect(saved.contains("<font color=\"#75C76B\">Line 2</font>"))
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func dirtySubtitleChangesWriteAutosaveBackupAfterDebounce() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_debounce")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Autosave debounce text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let srtURL = try #require(files.srtURL)
        let metadataURL = try #require(files.metadataURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(savedContent.contains("Autosave debounce text"))
        #expect(metadata.trigger == "debounce")
        #expect(metadata.sourceDisplayName == "autosave_debounce.srt")
        #expect(metadata.subtitleCount == 1)
        #expect(metadata.changedSegmentCount == 1)
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func styleOnlyChangesWriteAutosaveBackupWithSubtitleMetadataSnapshot() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_style_only")
        let avatarToken = SpeakerAvatarCatalog.assetToken(for: "autosave-avatar")

        model.handleImportResult(.success([fixture.srtURL]))
        var style = model.subtitleStyleSettings
        style.speakerS1Prefix = "[Voice]"
        style.speakerS1Image = avatarToken
        model.applySubtitleStyleSettings(style)
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let metadataURL = try #require(autosaveFiles(in: backupDirectory).metadataURL)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(metadata.trigger == "debounce")
        #expect(metadata.subtitleMetadata?.styleSettings.speakerS1Prefix == "[Voice]")
        #expect(metadata.subtitleMetadata?.styleSettings.speakerS1Image == avatarToken)
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func backgroundFlushWritesAutosaveBackupBeforeDebounce() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 300
        )
        let fixture = try makePairedFixture(stem: "autosave_background")

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Background flush text")
        model.flushAutosaveBackupIfNeeded()
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let srtURL = try #require(files.srtURL)
        let metadataURL = try #require(files.metadataURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(savedContent.contains("Background flush text"))
        #expect(metadata.trigger == "background")
        #expect(metadata.sourceDisplayName == "autosave_background.srt")
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func directSaveRemovesAutosaveBackupFiles() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_cleanup")
        try FileManager.default.removeItem(at: fixture.videoURL)

        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Cleanup after save")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        model.requestSRTExport()
        await waitForViewModelTasks()

        let files = autosaveFiles(in: backupDirectory)
        #expect(files.srtURL == nil)
        #expect(files.metadataURL == nil)
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func loadingReplacementSRTFlushesAutosaveBackupForPreviousSession() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveBackupStore: SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory),
            subtitleAutosaveDebounceInterval: 300
        )
        let originalFixture = try makePairedFixture(stem: "autosave_original")
        let replacementFixture = try makePairedFixture(stem: "autosave_replacement")

        model.handleImportResult(.success([originalFixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Original session backup text")
        #expect(model.loadSrt(from: replacementFixture.srtURL))
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let srtURL = try #require(files.srtURL)
        let metadataURL = try #require(files.metadataURL)
        let savedContent = try String(contentsOf: srtURL, encoding: .utf8)
        let metadata = try loadAutosaveMetadata(from: metadataURL)

        #expect(savedContent.contains("Original session backup text"))
        #expect(metadata.trigger == "import_replace")
        #expect(metadata.sourceDisplayName == "autosave_original.srt")
        #expect(model.selectedSrtURL?.lastPathComponent == "autosave_replacement.srt")
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func autosaveBackupMarksRecentProjectWithTemporarySaveWithoutRecoveryPrompt() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let recentSuiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let recentDefaults = try #require(UserDefaults(suiteName: recentSuiteName))
        defer { recentDefaults.removePersistentDomain(forName: recentSuiteName) }
        let recentStore = RecentProjectStore(defaults: recentDefaults)
        let firstLaunch = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_recovery_prompt")

        firstLaunch.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(firstLaunch.subtitles.first?.id)
        firstLaunch.updateSubtitleText(for: firstID, to: "Recovered prompt text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        let files = autosaveFiles(in: backupDirectory)
        let metadataURL = try #require(files.metadataURL)
        let metadata = try loadAutosaveMetadata(from: metadataURL)
        let recentEntry = try #require(recentStore.load().first)
        let markedTemporarySaveAt = try #require(recentEntry.lastTemporarySaveAt)
        #expect(abs(markedTemporarySaveAt.timeIntervalSince(metadata.savedAt)) < 1.0)
        #expect(recentEntry.lastTemporarySaveDisplayText != nil)

        let recorder = AutomationEventRecorder()
        let secondLaunch = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            subtitleAutosaveBackupStore: store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        secondLaunch.onAppear()
        await waitForViewModelTasks()

        #expect(!recorder.events.contains { $0.0 == "subtitle_autosave_recovery_prompted" })
        let relaunchedTemporarySaveAt = try #require(secondLaunch.recentProjects.first?.lastTemporarySaveAt)
        #expect(abs(relaunchedTemporarySaveAt.timeIntervalSince(metadata.savedAt)) < 1.0)
    }

    @Test(.disabled("Autosave updates the latest FCPXML; only manual Save creates one backup")) func directSaveClearsAutosaveBackupAndTemporarySaveMarker() async throws {
        let backupDirectory = makeAutosaveDirectory()
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: backupDirectory)
        let recentSuiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let recentDefaults = try #require(UserDefaults(suiteName: recentSuiteName))
        defer { recentDefaults.removePersistentDomain(forName: recentSuiteName) }
        let recentStore = RecentProjectStore(defaults: recentDefaults)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            subtitleAutosaveBackupStore: store,
            subtitleAutosaveDebounceInterval: 0
        )
        let fixture = try makePairedFixture(stem: "autosave_temporary_cleanup")
        try FileManager.default.removeItem(at: fixture.videoURL)

        model.handleImportResult(.success([fixture.srtURL]))
        _ = recentStore.recordProject(
            url: fixture.srtURL,
            autosaveContext: model.subtitleAutosaveContext
        )
        let firstID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: firstID, to: "Temporary cleanup text")
        await waitForViewModelTasks(until: {
            let files = autosaveFiles(in: backupDirectory)
            return files.srtURL != nil && files.metadataURL != nil
        })

        #expect(recentStore.load().first?.lastTemporarySaveAt != nil)
        model.requestSRTExport()
        await waitForViewModelTasks()

        let saved = try String(contentsOf: fixture.srtURL, encoding: .utf8)
        let files = autosaveFiles(in: backupDirectory)
        #expect(saved.contains("Temporary cleanup text"))
        #expect(files.srtURL == nil)
        #expect(files.metadataURL == nil)
        #expect(recentStore.load().first?.lastTemporarySaveAt == nil)
    }

    @Test func directSaveExportsVoiceScriptRecordingsToSiblingFolder() async throws {
        let recorder = AutomationEventRecorder()
        let transcriber = VoiceSegmentSpeechTranscriberProbe()
        let model = ContentViewModel(
            previewMode: false,
            voiceSegmentSpeechTranscriber: transcriber,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        let fixture = try makePairedFixture(stem: "voice_export")
        try FileManager.default.removeItem(at: fixture.videoURL)
        model.handleImportResult(.success([fixture.srtURL]))
        let firstID = try #require(model.subtitles.first?.id)

        model.startVoiceScriptAuthoring(preferredSegmentID: firstID)
        model.toggleVoiceScriptRecording()
        transcriber.emit(.listening(sourceLabel: "Apple Speech Legacy (ko-KR)"))
        try await Task.sleep(nanoseconds: 220_000_000)
        model.stopVoiceInputSpeechSession()
        transcriber.emit(.finalTranscript("Recorded line", sourceLabel: "Apple Speech Legacy (ko-KR)"))
        model.confirmVoiceInputSpeechSession()

        model.requestSRTExport()
        await waitForViewModelTasks()

        let outputDirectory = fixture.directory.appending(path: "voice_export", directoryHint: .isDirectory)
        let exportedFile = outputDirectory.appending(path: "voice_export_00.wav")
        #expect(FileManager.default.fileExists(atPath: outputDirectory.path()))
        #expect(FileManager.default.fileExists(atPath: exportedFile.path()))

        let exportEvent = recorder.events.first { $0.0 == "voice_script_recordings_exported" }
        #expect(exportEvent?.1["save_action"] == .string("save"))
        #expect(exportEvent?.1["recording_count"] == .int(1))
        #expect(exportEvent?.1["status"] == .string("ok"))
    }

    @Test func exitEditorSessionClearsLoadedWorkspaceState() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = SubtitleSegment.examples
        model.selectedSrtURL = URL(fileURLWithPath: "/tmp/sample.srt")
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/sample.mp4")
        model.waveformPeaks = [0.2, 0.7, 0.1]
        model.loadVideo(from: URL(fileURLWithPath: "/tmp/sample.mp4"))
        model.loadedMediaRuntimeOverrides = ContentViewModel.LoadedMediaRuntimeOverrides(
            exportSource: .fileURL(URL(fileURLWithPath: "/tmp/sample-prepared-export.mov")),
            waveformSourceID: "sample.mp4",
            waveformCacheKey: "runtime-override:sample-prepared-export.mov"
        )
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: model.waveformPeaks,
            duration: 1,
            fps: 30,
            sourceID: "sample.mp4"
        )
        model.videoState = .preview
        model.isPlaying = true
        model.isSRTExportPresented = true
        model.updateSubtitleText(for: SubtitleSegment.examples[0].id, to: "Exit undo source")
        model.undoSubtitleEdit()

        model.exitEditorSession()

        #expect(model.subtitles.isEmpty)
        #expect(model.selectedSubtitleID == nil)
        #expect(model.selectedSrtURL == nil)
        #expect(model.selectedVideoURL == nil)
        #expect(model.loadedMediaRuntimeOverrides == nil)
        #expect(model.waveformPeaks.isEmpty)
        #expect(model.waveformCache.isEmpty)
        #expect(model.videoState == .empty)
        #expect(model.isPlaying == false)
        #expect(model.isSRTExportPresented == false)
        #expect(model.canUndoSubtitleEdit == false)
        #expect(model.canRedoSubtitleEdit == false)
        #expect(model.statusMessage == AppUIStrings.editorExitedMessage)
        #expect(model.isHomeScreen == true)
    }
}
