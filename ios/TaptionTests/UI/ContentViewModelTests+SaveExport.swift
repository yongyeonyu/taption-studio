import AVFoundation
import TaptionCoreEngine
import TaptionFileSupportKit
import CoreGraphics
import Foundation
import FinalierProjectFormatKit
import UniformTypeIdentifiers
import Testing
@testable import Taption
import TaptionSubtitlePolicy

// Save / export coverage for the paid-upfront, no-ads app. Every export runs
// directly (no ad gate); SRT save routes in place / into the project. These are
// the non-ad tests recovered from the removed monetization test file, adapted to
// the direct-save flow.
extension ContentViewModelTests {
    @Test(.timeLimit(.minutes(1)))
    func queueChildEditModeAutosavePublishesReceiptWithoutCancellingItself() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-autosave-publication-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let collection = root.appendingPathComponent("collection", isDirectory: true)
        let store = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false,
            localProjectStore: LocalAISSProjectStore(projectDirectoryURL: root.appendingPathComponent("projects")),
            automationLogger: { event, fields in recorder.append(event, fields: fields) })
        model.selectedPhotoLibraryVideoIdentifier = "queue-autosave-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 1920, height: 1080), sourceName: "Queue Child.mov"
        )
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Initial child")
        model.subtitles = [subtitle]
        let workingURL = root.appendingPathComponent("checkpoint/project.finalier")
        #expect(await model.saveProjectAsFCPXML(to: workingURL, reason: "queue_fixture", silent: true))
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("queue-autosave-fixture"), displayName: "Queue Child.mov")
        item.phase = .completed
        job.items = [item]
        job.phase = .completed
        job.collectionFolder = .init(url: collection)
        try await store.save(job)
        let queue = BatchCaptionQueueCoordinator(store: store, usesContinuationLease: false)
        await queue.restoreIfNeeded()
        let session = try BatchCaptionQueueEditorSession(job: job, item: item, workingURL: workingURL) { url in
            #expect(!Task.isCancelled)
            try await queue.didSaveUserEditedItem(item.id, jobID: job.id, analysisGeneration: 0, project: url)
        }
        model.batchCaptionQueueEditorSession = session

        for generation in 1...2 {
            model.setSubtitleEditingSessionActive(true)
            model.updateSubtitleText(for: subtitle.id, to: "Edited child \(generation)")
            model.setSubtitleEditingSessionActive(false)
            let saveTask = try #require(model.subtitleAutosaveTask)
            await saveTask.value
            #expect(!saveTask.isCancelled)
            #expect(!session.pendingPublication)
            #expect(queue.job.items[0].hasUserEdits == true)
            #expect(queue.job.items[0].editGeneration == generation)
            #expect(try await store.restore()?.items[0].editGeneration == generation)
            let document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
                from: Data(contentsOf: collection.appendingPathComponent("collection.json")))
            #expect(document.queue.items[0].editGeneration == generation)
            let receiptURL = session.individualURL.deletingLastPathComponent().appendingPathComponent("user-edit.json")
            let receipt = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: receiptURL)) as? [String: Any])
            let proof = try #require(receipt["projectProof"] as? [String: Any])
            #expect(proof["sha256"] as? String == (try BatchCaptionQueueProjectProofs.packageProof(at: session.individualURL)).sha256)
            #expect(try FinalierProjectStore.open(url: session.individualURL)
                .decoded.subtitles.records.map(\.text).contains("Edited child \(generation)"))
        }
        let completions = recorder.events.filter { $0.0 == "subtitle_autosave_completed" }
        #expect(completions.count == 2)
        #expect(completions.allSatisfy { $0.1["saved"] == .bool(true) })
        #expect(!model.hasUnsavedPersistenceMetadataChanges)
    }

    @Test func explicitQueueSavePublishesIndividualAndCollectionEvenWhenSubtitleIsClean() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-explicit-save-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let collection = root.appendingPathComponent("collection", isDirectory: true)
        let queueStore = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        let localProject = LocalAISSProjectStore(projectDirectoryURL: root.appendingPathComponent("projects"))
        let suiteName = "QueueExplicitSave.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults, storageKey: suiteName)
        let model = ContentViewModel(previewMode: false, recentProjectStore: recentStore,
            localProjectStore: localProject)
        model.selectedPhotoLibraryVideoIdentifier = "queue-explicit-save-media"
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 1920, height: 1080), sourceName: "Queue Item.mov"
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Queue subtitle")]

        // A completed queue card opens its checkpoint, not an individual edit.
        let workingURL = root.appendingPathComponent("checkpoint/project.finalier")
        #expect(await model.saveProjectAsFCPXML(to: workingURL, reason: "queue_fixture", silent: true))
        model.resetSubtitleSaveBaseline()
        var job = BatchCaptionQueueJob()
        var item = BatchCaptionQueueItem(source: .photos("queue-explicit-save-media"),
            displayName: "Queue Item.mov")
        item.phase = .completed
        job.items = [item]
        job.phase = .completed
        job.collectionFolder = .init(url: collection)
        try await queueStore.save(job)
        let session = try BatchCaptionQueueEditorSession(job: job, item: item, workingURL: workingURL) { url in
            let savedAt = try BatchCaptionCollectionStore.recordUserEdit(job: job, item: item, project: url)
            var editedJob = job
            editedJob.items[0].hasUserEdits = true
            editedJob.items[0].lastUserEditAt = savedAt
            editedJob.items[0].editGeneration = 1
            try await queueStore.save(editedJob)
        }
        model.batchCaptionQueueEditorSession = session
        let individualURL = session.individualURL

        // Automatic clean exit must leave the queue preview unpromoted.
        #expect(await model.saveProjectAsFCPXML(to: workingURL, reason: "edit_mode_exit", silent: true))
        #expect(!FileManager.default.fileExists(atPath: individualURL.path))
        #expect(try await queueStore.restore()?.items[0].hasUserEdits == false)

        model.requestProjectSave()
        await waitForViewModelTasks(until: { model.explicitProjectSaveTask == nil })
        #expect(model.statusMessage.hasPrefix("Project saved:"))
        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == individualURL.standardizedFileURL.path)
        #expect(FileManager.default.fileExists(atPath: individualURL.path))
        #expect(try FinalierProjectStore.open(url: individualURL)
            .decoded.subtitles.records.map(\.text).contains("Queue subtitle"))
        let manifestURL = collection.appendingPathComponent("collection.json")
        let document = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: manifestURL))
        let child = try #require(document.manifest.children.first)
        #expect(child.id == item.id)
        #expect(child.projectRelativePath == "children/\(item.id.uuidString)/edits/0/project.finalier")
        #expect(document.queue.items[0].hasUserEdits == true)
        #expect(try await queueStore.restore()?.items[0].hasUserEdits == true)
        #expect(recentStore.load().first?.sourceKind == .collectionChildProject)

        // An edit to that same child must replace its own SRT without changing
        // the collection's selected project path.
        let subtitleID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: subtitleID, to: "Edited queue subtitle")
        model.requestProjectSave()
        await waitForViewModelTasks(until: {
            model.explicitProjectSaveTask == nil && !model.hasUnsavedPersistenceMetadataChanges
        })
        #expect(try FinalierProjectStore.open(url: individualURL)
            .decoded.subtitles.records.map(\.text).contains("Edited queue subtitle"))
        let updatedDocument = try JSONDecoder().decode(BatchCaptionCollectionStore.Document.self,
            from: Data(contentsOf: manifestURL))
        #expect(updatedDocument.manifest.children.first?.projectRelativePath == child.projectRelativePath)

        model.batchCaptionQueueEditorSession = try BatchCaptionQueueEditorSession(
            job: job, item: item, workingURL: individualURL
        ) { _ in throw BatchCaptionQueueError.accessExpired }
        #expect(!(await model.saveProjectAsFCPXML(to: individualURL, reason: "save_action")))
        #expect(model.statusMessage == AppUIStrings.localProjectSaveFailed(
            BatchCaptionQueueError.accessExpired.localizedDescription
        ))
        let reopened = ContentViewModel(previewMode: false, localProjectStore: localProject)
        #expect(reopened.loadFinalierProject(from: individualURL))
        #expect(reopened.subtitles.map(\.text) == ["Edited queue subtitle"])
    }

    @Test func savingSubtitleStyleDefaultDoesNotApplyOrDirtyCurrentProject() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = SubtitleStyleUserSettingsStore(baseDirectoryURL: root)
        let model = ContentViewModel(previewMode: false, subtitleStyleUserSettingsStore: store)
        let baseline = model.subtitleStyleSettings
        let dirty = model.hasUnsavedSubtitleStyleChanges
        let canUndo = model.canUndoSubtitleEdit
        let canRedo = model.canRedoSubtitleEdit
        var draft = baseline
        draft.textColorHex = "#FF0000"
        draft.usesSpeakerColorTags.toggle()

        model.saveSubtitleStyleUserSettings(draft)

        #expect(store.load() == draft.normalized)
        #expect(model.subtitleStyleSettings == baseline)
        #expect(model.hasUnsavedSubtitleStyleChanges == dirty)
        #expect(model.canUndoSubtitleEdit == canUndo && model.canRedoSubtitleEdit == canRedo)
        #expect(!FileManager.default.fileExists(atPath: store.recentSettingsURL.path))
        // Positive control: the project's explicit Apply still commits the draft.
        model.applySubtitleStyleSettings(draft)
        #expect(model.subtitleStyleSettings == draft.normalized)
        #expect(FileManager.default.fileExists(atPath: store.recentSettingsURL.path))
    }

    @Test(arguments: [false, true])
    func editsDuringProjectCacheCompletionRemainUnsaved(initiallyEmpty: Bool) async throws {
        let localProject = makeLocalProjectStore()
        var editingModel: ContentViewModel?
        defer {
            editingModel = nil
            try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent())
        }
        let editedText = "Edited while the saved snapshot cache completed"
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, _ in
                guard event == "nle_clip_edit_projection_cache_saved",
                      let model = editingModel else { return }
                guard let subtitleID = model.subtitles.first?.id else {
                    Issue.record("Saved video-only placeholder must exist before cache completion")
                    return
                }
                model.updateSubtitleText(for: subtitleID, to: editedText)
            }
        )
        editingModel = model
        model.selectedPhotoLibraryVideoIdentifier = "photos-save-interleaving-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 1920, height: 1080), sourceName: "Save.mov"
        )
        model.subtitles = initiallyEmpty ? [] : [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Saved snapshot")
        ]
        let projectURL = localProject.directory.appendingPathComponent("Interleaving.finalier", isDirectory: true)
        #expect(await model.saveProjectAsFCPXML(to: projectURL, reason: "save_interleaving_test", silent: true))
        #expect(model.subtitles.first?.text == editedText)
        #expect(model.hasAutosaveEligibleEditChanges)
        let savedTexts = try FinalierProjectStore.open(url: projectURL).decoded.subtitles.records.map(\.text)
        #expect(!savedTexts.contains(editedText))
    }

    // MARK: RV-A review fixes (A4, A5)

    private func makeRenameFixtureModel(
        store: LocalAISSProjectStore, loaded: URL, text: String
    ) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false, localProjectStore: store)
        model.loadedAISSProjectURL = loaded
        model.selectedPhotoLibraryVideoIdentifier = "photos-rename-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 1920, height: 1080), sourceName: "Save.mov"
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: text)]
        return model
    }

    /// A4: renaming the OPEN project in the browser moves the loaded identity
    /// with it, so the next autosave publishes into the renamed package (same
    /// `projectID`, next sequence) instead of minting a second package.
    @Test func renamingTheOpenProjectKeepsTheNextSaveInTheRenamedPackage() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        let first = try FinalierTestSupport.publishProject(at: original, photoLibraryIdentifier: "photos-rename-fixture")
        let model = makeRenameFixtureModel(store: store, loaded: original, text: "Renamed save")
        let entry = RecentProjectEntry(
            id: "finalier:\(original.path)", displayName: "Original", path: original.path,
            bookmarkData: nil, lastOpenedAt: Date()
        )

        model.renameProjectBrowserEntry(entry, to: "Renamed")

        let renamed = directory.appendingPathComponent("Renamed.finalier", isDirectory: true)
        #expect(FileManager.default.fileExists(atPath: renamed.path))
        #expect(model.loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
            == FinalierProjectPaths.canonicalPackageURL(renamed))
        #expect(model.fcpxmlProjectSaveURL().standardizedFileURL.path == renamed.standardizedFileURL.path)
        #expect(await model.saveProjectAsFCPXML(to: model.fcpxmlProjectSaveURL(), reason: "autosave_after_rename", silent: true))
        #expect(!FileManager.default.fileExists(atPath: original.path))
        #expect(store.projectFiles().map(\.url.lastPathComponent) == ["Renamed.finalier"])
        let reopened = try FinalierProjectStore.open(url: renamed)
        #expect(reopened.projectID == first.projectID)
        #expect(reopened.generation.sequence == 2)
        #expect(reopened.decoded.subtitles.records.map(\.text) == ["Renamed save"])
    }

    /// A4 (edit sheet): title + memo edit of the open project moves the loaded identity too.
    @Test func editingTheOpenProjectTitleKeepsTheLoadedIdentity() async throws {
        let directory = try FinalierTestSupport.makeProjectDirectory()
        defer { FinalierTestSupport.removeProjectDirectory(directory) }
        let store = LocalAISSProjectStore(projectDirectoryURL: directory)
        let original = directory.appendingPathComponent("Original.finalier", isDirectory: true)
        let first = try FinalierTestSupport.publishProject(at: original, photoLibraryIdentifier: "photos-rename-fixture")
        let model = makeRenameFixtureModel(store: store, loaded: original, text: "Edited save")
        let entry = RecentProjectEntry(
            id: "finalier:\(original.path)", displayName: "Original", path: original.path,
            bookmarkData: nil, lastOpenedAt: Date()
        )

        model.editProjectBrowserEntry(entry, title: "Edited", memo: "memo")

        let edited = directory.appendingPathComponent("Edited.finalier", isDirectory: true)
        #expect(model.loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
            == FinalierProjectPaths.canonicalPackageURL(edited))
        #expect(await model.saveProjectAsFCPXML(to: model.fcpxmlProjectSaveURL(), reason: "autosave_after_edit", silent: true))
        #expect(store.projectFiles().map(\.url.lastPathComponent) == ["Edited.finalier"])
        let reopened = try FinalierProjectStore.open(url: edited)
        #expect(reopened.projectID == first.projectID)
        #expect(reopened.generation.sequence == 3)
        #expect(reopened.decoded.settings.browserMemo == "memo")
        #expect(reopened.decoded.subtitles.records.map(\.text) == ["Edited save"])
    }

    private final class PublishThreadLog: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Bool] = []
        func record(_ isMain: Bool) { lock.lock(); values.append(isMain); lock.unlock() }
        var isMainThreadLog: [Bool] { lock.lock(); defer { lock.unlock() }; return values }
    }

    /// A5: the generation publish (blob hashing, fsync) runs off the main actor,
    /// yet the saved identity and baseline are published before the save
    /// returns, and an edit made WHILE publishing stays unsaved (dirty).
    @Test func publishRunsOffTheMainActorAndEditsDuringItStayUnsaved() async throws {
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let model = ContentViewModel(previewMode: false, localProjectStore: localProject.store)
        model.selectedPhotoLibraryVideoIdentifier = "photos-off-main-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0, duration: 3, currentFrame: 0, totalFrames: 90,
            fps: 30, resolution: CGSize(width: 1920, height: 1080), sourceName: "Save.mov"
        )
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Saved snapshot")]
        let subtitleID = try #require(model.subtitles.first?.id)
        let editedText = "Edited while publishing"
        let log = PublishThreadLog()
        FinalierProjectStore.publishThreadObserver = { isMainThread in
            log.record(isMainThread)
            // Apply an edit on the main actor while the publish is in flight.
            let applied = DispatchSemaphore(value: 0)
            Task { @MainActor in
                model.updateSubtitleText(for: subtitleID, to: editedText)
                applied.signal()
            }
            _ = applied.wait(timeout: .now() + 5)
        }
        defer { FinalierProjectStore.publishThreadObserver = nil }
        let projectURL = localProject.directory.appendingPathComponent("OffMain.finalier", isDirectory: true)

        #expect(await model.saveProjectAsFCPXML(to: projectURL, reason: "off_main_publish_test", silent: true))

        #expect(log.isMainThreadLog == [false])
        #expect(model.loadedAISSProjectURL.map(FinalierProjectPaths.canonicalPackageURL)
            == FinalierProjectPaths.canonicalPackageURL(projectURL))
        #expect(model.subtitles.first?.text == editedText)
        #expect(model.hasAutosaveEligibleEditChanges)
        let savedTexts = try FinalierProjectStore.open(url: projectURL).decoded.subtitles.records.map(\.text)
        #expect(savedTexts == ["Saved snapshot"])
    }

    @Test func subtitleStyleSRTExportStaysSubtitleOnlyWithVideoLoaded() {
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/subtitle-style-video.mov")
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Subtitle only")
        ]

        model.requestSubtitleSRTExport()

        #expect(model.pendingSRTSaveAction == .saveAs)
        #expect(model.isSRTExportPresented)
        #expect(model.srtExportFilename == "subtitle-style-video.srt")
        #expect(model.srtExportDocument.preferredFilename == "subtitle-style-video.srt")
        #expect(model.subtitleEditorFilename == "subtitle-style-video.srt")
        #expect(model.loadedAISSProjectURL == nil)
    }

    @Test func footerSRTExportWorksWithoutVideoAndSkipsProjectSave() {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Subtitle only")
        ]

        model.requestSubtitleStyleFooterExport(
            destination: .srt,
            styleSettings: .desktopDefault
        )

        #expect(model.isSRTExportPresented)
        #expect(model.srtExportFilename == "edited_subtitles_00.srt")
        #expect(model.explicitProjectSaveTask == nil)
        #expect(recorder.events.allSatisfy { $0.0 != "fcpxml_project_saved" })
        #expect(recorder.events.contains { event, fields in
            event == "srt_export_requested"
                && fields["request_source"] == .string("main_footer_export_menu")
        })
    }

    /// QA-013: each video destination names itself when no video is loaded.
    @Test func footerVideoExportsExplainTheMissingVideoPerDestination() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")
        ]
        let expectations: [(SubtitleStyleFooterExportDestination, String)] = [
            (.videoWithSubtitles, AppUIStrings.videoWithSubtitlesExportNoVideoMessage),
            (.smartCutVideo, AppUIStrings.smartCutExportNoVideoMessage),
            (.transparentMOV, AppUIStrings.transparentSubtitleExportNoVideoMessage)
        ]
        for (destination, message) in expectations {
            model.statusMessage = ""
            model.requestSubtitleStyleFooterExport(
                destination: destination,
                styleSettings: .desktopDefault
            )
            #expect(model.statusMessage == message)
        }
    }

    @Test func footerWebVTTExportUsesVideoStemAndLeavesSRTSaveFormatAlone() {
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/Summer Trip 01.mp4")
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingSubtitleSaveFormat(.speakerColorTags)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSubtitleStyleFooterExport(
            destination: .webVTT,
            styleSettings: .desktopDefault
        )

        #expect(model.isWebVTTExportPresented)
        #expect(!model.isSRTExportPresented)
        #expect(model.webVTTExportFilename == "Summer Trip 01.vtt")
        #expect(model.webVTTExportDocument.preferredFilename == "Summer Trip 01.vtt")
        #expect(model.webVTTExportDocument.content.contains("<v Speaker 1>Hello</v>"))
        #expect(model.editorInterfaceSettings.subtitleSaveFormat == .speakerColorTags)
        #expect(model.explicitProjectSaveTask == nil)
    }

    @Test func footerTranscriptTextExportUsesVideoStemAndLeavesTheProjectAlone() {
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/Summer Trip 01.mp4")
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "Again", speaker: "00")
        ]
        let subtitlesBefore = model.subtitles
        let undoBefore = model.subtitleEditHistory.undoCount
        let saveFormatBefore = model.editorInterfaceSettings.subtitleSaveFormat

        model.requestSubtitleStyleFooterExport(destination: .transcriptText, styleSettings: .desktopDefault)

        #expect(model.isTextReportExportPresented)
        #expect(!model.isSRTExportPresented)
        #expect(!model.isWebVTTExportPresented)
        #expect(model.textReportExportFilename == "Summer Trip 01.txt")
        #expect(model.textReportExportDocument.preferredFilename == "Summer Trip 01.txt")
        #expect(model.textReportExportDocument.content == "Speaker 1: Hello Again\n")
        #expect(model.textReportExportContentType == .plainText)
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.subtitleEditHistory.undoCount == undoBefore)
        #expect(model.editorInterfaceSettings.subtitleSaveFormat == saveFormatBefore)
        #expect(model.explicitProjectSaveTask == nil)

        model.handleTextReportExportCompletion(.success(URL(fileURLWithPath: "/tmp/Summer Trip 01.txt")))
        #expect(!model.isTextReportExportPresented)
        #expect(model.textReportExportPayload == nil)
    }

    @Test func footerTranscriptMarkdownExportUsesVideoStemTitleAndTimecodes() {
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/Summer Trip 01.mp4")
        model.subtitles = [
            SubtitleSegment(index: 1, start: 1.5, end: 2, text: "Hello", speaker: "01")
        ]

        model.requestSubtitleStyleFooterExport(destination: .transcriptMarkdown, styleSettings: .desktopDefault)

        #expect(model.isTextReportExportPresented)
        #expect(model.textReportExportFilename == "Summer Trip 01.md")
        #expect(model.textReportExportDocument.content
            == "# Summer Trip 01\n\n`00:00:01,500` **Speaker 2:** Hello\n")
        #expect(model.textReportExportContentType.conforms(to: .plainText))
    }

    @Test func footerTranscriptExportWithoutSubtitlesShowsAClearMessageAndNoExporter() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Silence", isGap: true)]

        model.requestSubtitleStyleFooterExport(destination: .transcriptText, styleSettings: .desktopDefault)

        #expect(!model.isTextReportExportPresented)
        #expect(model.textReportExportPayload == nil)
        #expect(model.statusMessage == TextReportExportMessages.noTranscript)

        model.requestSubtitleStyleFooterExport(destination: .qcReportCSV, styleSettings: .desktopDefault)
        #expect(!model.isTextReportExportPresented)
        #expect(model.statusMessage == TextReportExportMessages.noQCReport)
    }

    @Test func footerQCReportExportUsesVideoStemExistingFindingsAndDoesNotMutate() {
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/Summer Trip 01.mp4")
        let flagged = SubtitleSegment(index: 1, start: 0, end: 1, text: "너무, \"빠른\" 자막", speaker: "00")
        model.subtitles = [flagged, SubtitleSegment(index: 2, start: 1, end: 2, text: "Fine")]
        model.subtitleLintFindings = [flagged.id: [SubtitleLintFinding(kind: .tooFast, observed: 31, limit: 20)]]
        let subtitlesBefore = model.subtitles
        let findingsBefore = model.subtitleLintFindings
        let undoBefore = model.subtitleEditHistory.undoCount

        model.requestSubtitleStyleFooterExport(destination: .qcReportCSV, styleSettings: .desktopDefault)

        #expect(model.isTextReportExportPresented)
        #expect(model.textReportExportFilename == "Summer Trip 01_qc.csv")
        #expect(model.textReportExportContentType.conforms(to: .commaSeparatedText))
        let csv = model.textReportExportDocument.content
        #expect(csv.hasPrefix(QCReportFormatter.utf8ByteOrderMark + "cue,start_frame,"))
        #expect(csv.contains("1,,,\"00:00:00,000\""))
        #expect(csv.contains(",tooFast,31,20,Speaker 1,\"너무, \"\"빠른\"\" 자막\","))
        #expect(model.subtitles == subtitlesBefore)
        #expect(model.subtitleLintFindings == findingsBefore)
        #expect(model.subtitleEditHistory.undoCount == undoBefore)

        model.requestSubtitleStyleFooterExport(destination: .qcReportText, styleSettings: .desktopDefault)
        #expect(model.textReportExportFilename == "Summer Trip 01_qc.txt")
        #expect(model.textReportExportDocument.content.hasPrefix("findings: 1\ncues_with_findings: 1\n\ncue: 1\n"))
        #expect(model.textReportExportContentType == .plainText)
    }

    @Test func footerReportExportsFallBackToTheSharedUntitledStem() {
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello")]

        model.requestSubtitleStyleFooterExport(destination: .transcriptText, styleSettings: .desktopDefault)
        #expect(model.textReportExportFilename == "edited_subtitles.txt")
        model.requestSubtitleStyleFooterExport(destination: .qcReportCSV, styleSettings: .desktopDefault)
        #expect(model.textReportExportFilename == "edited_subtitles_qc.csv")
    }

    @Test func footerSRTExportKeepsExactFilenameThroughSpeakerPrompt() {
        let model = ContentViewModel(previewMode: false)
        model.selectedVideoURL = URL(fileURLWithPath: "/tmp/Summer Trip 01.mp4")
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingSubtitleSaveFormat(.speakerColorTags)
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Hello", speaker: "00")
        ]

        model.requestSubtitleStyleFooterExport(
            destination: .srt,
            styleSettings: .desktopDefault
        )

        #expect(model.subtitleSpeakerSavePrompt?.targetFilename == "Summer Trip 01.srt")
        model.confirmSpeakerTaggedSRTSave(useSpeakerColors: true)
        #expect(model.srtExportFilename == "Summer Trip 01.srt")
        #expect(model.srtExportDocument.preferredFilename == "Summer Trip 01.srt")
        #expect(model.isSRTExportPresented)
    }

    @Test func importedSRTSaveKeepsItsNameWhileVideoBackedExportUsesVideoName() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let importedURL = directory.appendingPathComponent("User's Captions.srt")
        try "Original".write(to: importedURL, atomically: true, encoding: .utf8)
        let videoURL = directory.appendingPathComponent("Family  Trip.mp4")
        let existingExportURL = directory.appendingPathComponent("Family  Trip.srt")
        try Data().write(to: videoURL)
        try Data().write(to: existingExportURL)
        let model = ContentViewModel(previewMode: false)
        model.selectedSrtURL = importedURL
        model.subtitles = [SubtitleSegment(index: 1, start: 0, end: 1, text: "Updated")]

        model.requestProjectSave()
        #expect(model.activeSRTSaveURL?.lastPathComponent == "User's Captions.srt")
        #expect(try String(contentsOf: importedURL, encoding: .utf8).contains("Updated"))

        model.selectedVideoURL = videoURL
        model.requestSubtitleSRTExport()
        #expect(model.srtExportFilename == "Family  Trip.srt")
        #expect(model.srtExportFilename != "Family  Trip_00.srt")
    }

    @Test func existingEditorSettingOwnsSpeakerColorTagSaveCompatibility() async {
        let model = ContentViewModel(previewMode: false)
        model.editorInterfaceSettings = model.editorInterfaceSettings
            .updatingSubtitleSaveFormat(.speakerColorTags)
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

    @Test func restartedExportSessionRejectsThePreviousSession() {
        let model = ContentViewModel(previewMode: false)
        let firstSessionID = model.beginSubtitleVideoExportSession()
        let secondSessionID = model.beginSubtitleVideoExportSession()

        #expect(model.ownsSubtitleVideoExportSession(firstSessionID) == false)
        #expect(model.ownsSubtitleVideoExportSession(secondSessionID))
    }

    @Test func staleExportPickerCallbacksCannotClearANewerPreparedExport() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stale-export-picker-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let staleURL = directory.appendingPathComponent("stale.mov")
        let currentURL = directory.appendingPathComponent("current.mov")
        try Data([0x01]).write(to: staleURL)
        try Data([0x02]).write(to: currentURL)
        let model = ContentViewModel(previewMode: false)
        model.subtitleVideoExportPreparedURL = currentURL
        model.subtitleVideoExportOperation = .subtitleOnly
        model.isSubtitleVideoExportPickerPresented = true
        model.statusMessage = "current export"

        model.handleSubtitleVideoExportPickerCompletion(
            .success(staleURL),
            preparedURL: staleURL
        )

        #expect(model.subtitleVideoExportPreparedURL == currentURL)
        #expect(model.subtitleVideoExportOperation == .subtitleOnly)
        #expect(model.isSubtitleVideoExportPickerPresented)
        #expect(model.statusMessage == "current export")
        #expect(FileManager.default.fileExists(atPath: currentURL.path))
    }

    @Test func staleThirdPartyPickerCallbacksCannotClearNewerPreparedExports() {
        let model = ContentViewModel(previewMode: false)
        let staleFCPXML = URL(fileURLWithPath: "/tmp/stale.fcpxml")
        let currentFCPXML = URL(fileURLWithPath: "/tmp/current.fcpxml")
        model.fcpxmlExportPreparedURL = currentFCPXML
        model.fcpxmlExportPreparedExportURLs = [currentFCPXML]
        model.isFCPXMLExportPickerPresented = true
        model.statusMessage = "current FCPXML"

        model.handleFCPXMLExportPickerCompletion(
            .success([staleFCPXML]),
            preparedURL: staleFCPXML
        )
        #expect(model.fcpxmlExportPreparedURL == currentFCPXML)
        #expect(model.fcpxmlExportPreparedExportURLs == [currentFCPXML])
        #expect(model.isFCPXMLExportPickerPresented)
        #expect(model.statusMessage == "current FCPXML")

        let staleLuma = URL(fileURLWithPath: "/tmp/stale.lfpackage")
        let currentLuma = URL(fileURLWithPath: "/tmp/current.lfpackage")
        model.lumaPreparedPrimaryURL = currentLuma
        model.lumaPreparedExportURLs = [currentLuma]
        model.isLumaExportPickerPresented = true
        model.statusMessage = "current Luma"

        model.handleLumaExportPickerCompletion(
            .success([staleLuma]),
            preparedURL: staleLuma
        )
        #expect(model.lumaPreparedPrimaryURL == currentLuma)
        #expect(model.lumaPreparedExportURLs == [currentLuma])
        #expect(model.isLumaExportPickerPresented)
        #expect(model.statusMessage == "current Luma")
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
        let transcriptProvenance = SpeechAnalysisKnownArtifacts.learnedSubtitlePolicy(
            LearnedSubtitlePolicyResolution.resolve(
                languageTag: "en-US",
                requestedLoRA: true,
                requestedDL: true
            ),
            usesWordVADRefinement: true
        )
        let transcriptAnalysis = try #require(SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(uuidString: "87654321-4321-4321-4321-BA0987654321")!,
            wordTimings: [],
            vadSpeechRanges: [],
            vadStatus: "unavailable",
            subtitleCues: model.subtitles,
            canonicalFPS: 30,
            totalCanonicalFrames: 90,
            sourceFrameMaps: [],
            provenances: [transcriptProvenance]
        ))
        model.transcriptStore.replace(
            analysis: transcriptAnalysis,
            provenances: [transcriptProvenance]
        )
        let transcriptGenerationBeforeSave = model.transcriptStore.snapshot.generation

        model.requestProjectSave()
        model.requestProjectSave()
        #expect(model.statusMessage == AppUIStrings.localProjectSavingMessage)

        await waitForViewModelTasks(until: {
            model.statusMessage.hasPrefix("Project saved:")
        })

        let projectURL = try #require(model.loadedAISSProjectURL)
        #expect(projectURL.pathExtension == "finalier")
        #expect(FileManager.default.fileExists(atPath: projectURL.path))
        let savedProject = try FinalierProjectStore.open(url: projectURL)
        #expect(savedProject.decoded.settings.speechAnalysisProvenances == [transcriptProvenance])
        #expect(savedProject.speechTimelineAnalysis == transcriptAnalysis)
        #expect(model.transcriptStore.snapshot.generation == transcriptGenerationBeforeSave)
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

        #expect(FileManager.default.fileExists(atPath: projectURL.path))
        let savedProject = try FinalierProjectStore.open(url: projectURL)
        #expect(savedProject.generation.sequence >= 2)
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL).path
        ))
        let savedText = try #require(savedProject.decoded.subtitles.records.first?.text)
        #expect(savedText.contains("Updated project subtitle"))
        #expect(savedText.contains("Speaker-tagged second line"))
        #expect(savedProject.decoded.subtitles.records.first?.speakerLineAssignments?.isEmpty == false)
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

    @Test func acceptedProofreadingCandidateSavesExactlyOnceAtEditModeExit() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "proofreading-autosave-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Proofreading Autosave.mov"
        )
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1.2,
            text: "이렇게 하면 되요",
            speaker: "S1"
        )
        model.subtitles = [subtitle]
        model.resetSubtitleSaveBaseline()
        let range = try #require(
            SubtitleProofreadingPolicy.wordRange(
                containingUTF16Offset: (subtitle.text as NSString)
                    .range(of: "되요").location,
                in: subtitle.text
            )
        )
        let replacement = try #require(
            SubtitleProofreadingPolicy.replacingWord(
                in: subtitle.text,
                range: range,
                with: "돼요"
            )
        )

        model.setSubtitleEditingSessionActive(true)
        model.updateSubtitleText(for: subtitle.id, to: replacement)
        await waitForViewModelTasks()
        #expect(recorder.events.filter { $0.0 == "fcpxml_project_saved" }.isEmpty)

        model.setSubtitleEditingSessionActive(false)
        await waitForViewModelTasks(until: {
            recorder.events.contains {
                $0.0 == "fcpxml_project_saved"
                    && $0.1["reason"] == .string("edit_mode_exit")
            }
        })

        let saves = recorder.events.filter { $0.0 == "fcpxml_project_saved" }
        #expect(saves.count == 1)
        #expect(model.subtitles.first?.text == "이렇게 하면 돼요")
        #expect(model.subtitleUndoCount == 1)
    }

    @Test func selectionOnlyWorkspaceChangeDoesNotStartAutosave() async {
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Unedited subtitle")
        ]
        model.resetSubtitleSaveBaseline()

        // Clip selection is restorable workspace state, but it is not a
        // document edit and must not spend an autosave write.
        model.selectedNLEClipID = "selection-only"
        model.refreshNLETimelineUnsavedChanges()
        await waitForViewModelTasks()

        #expect(model.hasUnsavedPersistenceMetadataChanges)
        #expect(!model.hasAutosaveEligibleEditChanges)
        #expect(recorder.events.allSatisfy { $0.0 != "subtitle_autosave_started" })
        #expect(recorder.events.allSatisfy { $0.0 != "subtitle_autosave_completed" })
        #expect(recorder.events.allSatisfy { $0.0 != "fcpxml_project_saved" })
    }

    @Test func semanticSubtitleEditLogsAutosaveStartAndCompletionTimes() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            subtitleAutosaveDebounceInterval: 0,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "photos-autosave-timing-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Autosave Timing.mov"
        )
        let subtitle = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1.2,
            text: "Before edit"
        )
        model.subtitles = [subtitle]
        model.resetSubtitleSaveBaseline()

        model.updateSubtitleText(for: subtitle.id, to: "After edit")
        await waitForViewModelTasks(until: {
            recorder.events.contains { $0.0 == "subtitle_autosave_completed" }
        })

        // Owner 2026-07-25: a mid-editing edit must NOT start a durable save.
        // The 07-25 iPad log showed debounced saves interleaving with
        // `clip_split`/`clip_adjust` and stalling the editor, so the automatic
        // durable save moved to app-background (plus edit-mode exit and
        // explicit save). Anything else here is the stutter regressing.
        #expect(!recorder.events.contains { $0.0 == "subtitle_autosave_started" })
        #expect(model.hasAutosaveEligibleEditChanges)

        // Leaving the foreground is the automatic save point, and it must still
        // emit the full start/completion timing pair.
        await model.runInstantDurableAutosave(
            reason: ContentViewModel.SubtitleAutosaveTrigger.background.rawValue
        )
        await waitForViewModelTasks(until: {
            recorder.events.contains { $0.0 == "subtitle_autosave_completed" }
        })

        let started = recorder.events.filter { $0.0 == "subtitle_autosave_started" }
        let completed = recorder.events.filter { $0.0 == "subtitle_autosave_completed" }
        #expect(started.count == 1)
        #expect(completed.count == 1)
        #expect(
            started.first?.1["reason"]
                == .string(ContentViewModel.SubtitleAutosaveTrigger.background.rawValue)
        )

        let startedFields = try #require(started.first?.1)
        let completedFields = try #require(completed.first?.1)
        let autosaveID = try #require(startedFields["autosave_id"])
        #expect(completedFields["autosave_id"] == autosaveID)
        #expect(startedFields["started_uptime_ms"] != nil)
        #expect(completedFields["started_uptime_ms"] == startedFields["started_uptime_ms"])
        #expect(completedFields["completed_uptime_ms"] != nil)
        #expect(completedFields["elapsed_ms"] != nil)
        #expect(completedFields["saved"] == .bool(true))
        #expect(completedFields["status"] == .string("ok"))
        #expect(!model.hasUnsavedPersistenceMetadataChanges)
    }

    @Test func projectStyleCanWriteSpeakerColorTaggedSRT() async throws {
        let model = ContentViewModel(previewMode: false)
        var style = model.subtitleStyleSettings
        style.usesSpeakerColorTags = true
        model.subtitleStyleSettings = style.normalized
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

    @Test func completedSRTSaveUsesChosenFilenameForVoiceRecordingSiblingFolder() async throws {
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

        model.selectedVideoURL = fixture.directory.appendingPathComponent("different-video-name.mp4")
        model.completeSRTSaveSuccess(to: fixture.srtURL, mode: "direct")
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

    @Test func singleNLEClipWithoutSelectedVideoURLStillSavesFCPXML() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let sourceURL = directory.appendingPathComponent("Analyzed.mov")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data([0x00, 0x01]).write(to: sourceURL)

        let model = ContentViewModel(previewMode: false)
        model.nleTimelineClips = [
            makeNLESaveClip(
                id: "clip_0_analyzed",
                order: 0,
                sourcePath: sourceURL.path,
                startFrame: 0,
                endFrame: 300,
                sourceStartFrame: 0,
                sourceEndFrame: 300,
                sourceMediaFrameCount: 300
            )
        ]
        model.selectedNLEClipID = "clip_0_analyzed"
        model.nleTimelinePrimaryFPS = 30
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: sourceURL.lastPathComponent
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Saved")
        ]
        let projectURL = directory
            .appendingPathComponent("Analyzed.finalier", isDirectory: true)

        #expect(model.selectedVideoURL == nil)
        #expect(model.isVideoLoaded)
        #expect(await model.saveProjectAsFCPXML(
            to: projectURL,
            reason: "single_nle_regression"
        ))

        let opened = try FinalierProjectStore.open(url: projectURL)
        #expect(opened.decoded.timeline.clips.count == 1)
        #expect(opened.decoded.mediaCatalog.records.map(\.lastKnownPath)
            == [sourceURL.standardizedFileURL.path])
        #expect(opened.decoded.timeline.fillerState == nil)
    }

    @Test func photoLibraryClipProjectSavesWithoutFCPXMLMediaReference() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let identifier = "C44AF739-127D-572D-AD83-417C7E879045/L0/001"
        let model = ContentViewModel(previewMode: false)
        model.selectedPhotoLibraryVideoIdentifier = identifier
        model.nleTimelineClips = [
            makeNLEPhotoClip(
                id: "clip_0_photos",
                order: 0,
                identifier: identifier,
                startFrame: 0,
                endFrame: 90,
                sourceEndFrame: 90,
                sourceMediaFrameCount: 90
            )
        ]
        model.selectedNLEClipID = "clip_0_photos"
        model.nleTimelinePrimaryFPS = 30
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Photos.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "Saved")
        ]
        let projectURL = directory
            .appendingPathComponent("Photos.finalier", isDirectory: true)

        #expect(await model.saveProjectAsFCPXML(
            to: projectURL,
            reason: "photos_media_reference_regression"
        ))

        let opened = try FinalierProjectStore.open(url: projectURL)
        // A Photos clip has no file media record; its identity is the identifier.
        #expect(opened.decoded.mediaCatalog.records.isEmpty)
        #expect(opened.decoded.settings.editEnvironment.media?.photoLibraryIdentifier == identifier)
        #expect(opened.decoded.timeline.clips.map(\.id) == ["clip_0_photos"])
        #expect(opened.decoded.timeline.clips.first?.sourceRef?.hasPrefix("ph://") == true)
    }

    @Test func subtitleStyleFooterExportStartsOnlyAfterProjectSaveCompletes() async throws {
        let localProject = makeLocalProjectStore()
        let recorder = AutomationEventRecorder()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let identifier = "subtitle-style-export-photos-fixture"
        let model = ContentViewModel(
            previewMode: false,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = identifier
        model.nleTimelineClips = [
            makeNLEPhotoClip(
                id: "clip_0_style_export",
                order: 0,
                identifier: identifier,
                startFrame: 0,
                endFrame: 30,
                sourceEndFrame: 30,
                sourceMediaFrameCount: 30
            )
        ]
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 1,
            currentFrame: 0,
            totalFrames: 30,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Style Export.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 0.8, text: "Saved first")
        ]
        let settings = SubtitleStyleSettings.desktopDefault.normalized

        model.requestProjectSave()
        model.requestSubtitleStyleFooterExport(
            destination: .transparentMOV,
            styleSettings: settings
        )
        await waitForViewModelTasks(until: {
            recorder.events.contains { event, fields in
                event == "subtitle_video_export_requested"
                    && fields["status"] == .string("started")
            }
        })
        defer { model.cancelActiveSubtitleVideoExport() }

        let eventNames = recorder.events.map(\.0)
        let saveIndexes = eventNames.indices.filter {
            eventNames[$0] == "fcpxml_project_saved"
        }
        let saveIndex = try #require(saveIndexes.last)
        let exportIndex = try #require(
            eventNames.firstIndex(of: "subtitle_video_export_requested")
        )
        #expect(saveIndex < exportIndex)
        #expect(saveIndexes.count == 2)
        #expect(recorder.events.contains { event, fields in
            event == "subtitle_style_footer_export_requested"
                && fields["status"] == .string("queued")
        })
        #expect(model.subtitleStyleSettings == settings)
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
        let homeTimeline = model.timelineDerivedState()
        #expect(homeTimeline.editorSubtitles.isEmpty)
        #expect(homeTimeline.timelineSubtitles.isEmpty)
    }

    // MARK: - Home-exit auto project creation (owner 2026-08-04)

    @Test func homeExitSaveDecisionCoversEverySessionState() {
        // Pure policy seam: no media loaded exits directly; a loaded session
        // with a saved project re-saves it; a loaded session WITHOUT a saved
        // project auto-creates one (owner 2026-08-04, dirty or clean).
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: false, hasSavedProject: false
        ) == .exitWithoutSave)
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: false, hasSavedProject: true
        ) == .exitWithoutSave)
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: true, hasSavedProject: false
        ) == .autoCreateProject)
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: true, hasSavedProject: true
        ) == .saveExistingProject)
    }

    @Test func homeExitAutoCreatesProjectForCleanUnsavedMediaSession() async throws {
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
        model.selectedPhotoLibraryVideoIdentifier = "photos-home-exit-auto-create-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Home Exit Media.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Media session line")
        ]
        // A CLEAN media session (no dirty edits) previously exited without
        // minting a project; the owner decision makes it auto-create one.
        model.resetSubtitleSaveBaseline()
        #expect(!model.hasUnsavedPersistenceMetadataChanges)
        #expect(model.loadedAISSProjectURL == nil)

        model.handleExitRequest(source: "home_exit_auto_create_test")

        await waitForViewModelTasks(until: {
            recorder.events.contains { $0.0 == "home_exit_project_auto_created" }
                && model.isHomeScreen
        })

        let autoCreated = recorder.events.filter { $0.0 == "home_exit_project_auto_created" }
        #expect(autoCreated.count == 1)
        #expect(autoCreated.first?.1["source"] == .string("home_exit_auto_create_test"))
        #expect(autoCreated.first?.1["status"] == .string("ok"))
        let saveEvents = recorder.events.filter { $0.0 == "fcpxml_project_saved" }
        #expect(saveEvents.count == 1)
        #expect(saveEvents.first?.1["reason"] == .string("exit_session"))
        // The auto-created bundle exists on disk and is named after the media
        // file via the canonical save path (`localProjectNameCandidate`).
        let projects = localProject.store.projectFiles()
        #expect(projects.count == 1)
        let projectName = projects.first?.url.deletingPathExtension().lastPathComponent ?? ""
        #expect(projectName.hasPrefix("Home Exit Media"))
        if case .string(let loggedFilename) = autoCreated.first?.1["project_filename"] {
            #expect(loggedFilename.contains("Home Exit Media"))
        } else {
            Issue.record("Expected auto-create project_filename string")
        }
        #expect(model.isHomeScreen)
    }

    /// Owner (2026-08-04): are the five identical Home rows five auto-created
    /// bundles? No. The auto-create ADOPTS the bundle it just minted
    /// (`saveProjectAsFCPXML` repoints `loadedAISSProjectURL`), so the session's
    /// next Home exit takes the `.saveExistingProject` branch and re-saves in
    /// place. Two exit-session saves, one project on disk, one recent row.
    @Test func homeExitAutoCreatedProjectIsAdoptedSoTheNextExitReSavesInPlace() async throws {
        let recorder = AutomationEventRecorder()
        let localProject = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: localProject.directory.deletingLastPathComponent()) }
        let suiteName = "HomeExitAdoption.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults, storageKey: suiteName)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "photos-home-exit-adoption-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Home Exit Adoption.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Adoption line")
        ]
        #expect(model.loadedAISSProjectURL == nil)
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: true,
            hasSavedProject: model.loadedAISSProjectURL != nil
        ) == .autoCreateProject)

        // Exit #1: the exact save the Home exit runs.
        let firstSaved = await model.saveCurrentProjectAsFCPXMLForSaveAction(reason: "exit_session")
        #expect(firstSaved)
        let adopted = try #require(model.loadedAISSProjectURL)
        #expect(localProject.store.projectFiles().count == 1)
        // The session now HAS a saved project, so the policy stops auto-creating.
        #expect(ContentViewModel.editorHomeExitSaveDecision(
            isVideoLoaded: true,
            hasSavedProject: model.loadedAISSProjectURL != nil
        ) == .saveExistingProject)

        // Exit #2 of the same session: re-save in place, no second bundle.
        let secondSaved = await model.saveCurrentProjectAsFCPXMLForSaveAction(reason: "exit_session")
        #expect(secondSaved)
        #expect(model.loadedAISSProjectURL?.standardizedFileURL.path == adopted.standardizedFileURL.path)
        #expect(localProject.store.projectFiles().count == 1)
        #expect(
            localProject.store.projectFiles().first?.url.standardizedFileURL
                == adopted.standardizedFileURL
        )
        // Two saves of one project are ONE recent row (owner: five identical
        // Home rows were duplicate history for a single project).
        let recents = recentStore.load()
        #expect(recents.count == 1)
        #expect(recents.first?.path == adopted.standardizedFileURL.path)
        #expect(recorder.events.filter { $0.0 == "fcpxml_project_saved" }.count == 2)
    }

    @Test func homeExitWithSavedProjectResavesInPlaceWithoutAutoCreateEvent() async throws {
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
        model.selectedPhotoLibraryVideoIdentifier = "photos-home-exit-existing-fixture"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Home Exit Existing.mov"
        )
        model.subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Existing project line")
        ]

        model.requestProjectSave()
        await waitForViewModelTasks(until: {
            model.statusMessage.hasPrefix("Project saved:")
        })
        #expect(model.loadedAISSProjectURL != nil)

        model.handleExitRequest(source: "home_exit_existing_project_test")
        await waitForViewModelTasks(until: { model.isHomeScreen })

        // Existing-project exit keeps the build-670 full save and must never
        // mint a second bundle or claim an auto-create.
        #expect(recorder.events.allSatisfy { $0.0 != "home_exit_project_auto_created" })
        let exitSaves = recorder.events.filter {
            $0.0 == "fcpxml_project_saved" && $0.1["reason"] == .string("exit_session")
        }
        #expect(exitSaves.count == 1)
        #expect(localProject.store.projectFiles().count == 1)
        #expect(model.isHomeScreen)
    }

    @Test func queuedCompressedRecoveryWritesPublishInOrderAndRemovalRunsLast() async throws {
        let directory = makeAutosaveDirectory()
        let defaultsSuite = "ContentViewModelRecoveryWriteTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsSuite))
        defer {
            defaults.removePersistentDomain(forName: defaultsSuite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = SubtitleAutosaveBackupStore(baseDirectoryURL: directory)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            subtitleAutosaveBackupStore: store,
            automationLogger: { event, fields in
                recorder.append(event, fields: fields)
            }
        )
        model.selectedPhotoLibraryVideoIdentifier = "queued-recovery-media"
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 3,
            currentFrame: 0,
            totalFrames: 90,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "Queued Recovery.mov"
        )
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 1.2, text: "Original")
        model.subtitles = [subtitle]
        model.resetSubtitleSaveBaseline()

        model.updateSubtitleText(for: subtitle.id, to: "First snapshot")
        model.performAutosaveBackup(reason: "first")
        model.updateSubtitleText(for: subtitle.id, to: "Second snapshot")
        model.performAutosaveBackup(reason: "second")
        await model.subtitleAutosaveBackupWriteTask?.value

        let context = model.subtitleAutosaveContext
        let storedSnapshot = try store.backup(for: context)
        let latest = try #require(storedSnapshot)
        #expect(latest.metadata.trigger == "second")
        #expect(latest.srtContent.contains("Second snapshot"))

        model.updateSubtitleText(for: subtitle.id, to: "Third snapshot")
        model.performAutosaveBackup(reason: "third")
        model.removeAutosaveBackupIfPossible(reason: .explicitSave)
        await model.subtitleAutosaveBackupWriteTask?.value

        #expect(try store.backup(for: context) == nil)
        #expect(recorder.events.filter { $0.0 == "subtitle_autosave_backup_saved" }.count == 3)
        #expect(recorder.events.filter { $0.0 == "subtitle_autosave_backup_removed" }.count == 1)
    }

    // MARK: - rev430 atomic D: project-bundled canonical waveform peaks

    @Test func projectBundledWaveformPeakSaveWritesAssetAndRestores() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-peak-save-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let videoURL = dir.appendingPathComponent("source.mov")
        try Data("bundled-waveform-source".utf8).write(to: videoURL)
        let projectURL = dir.appendingPathComponent("Bundled.finalier")

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.replaceSelectedVideoURL(with: videoURL)
        let peaks: [Float] = [0.15, 0.6, 0.9, 0.3]
        model.waveformPeaks = peaks
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: peaks, duration: 4, fps: 30, sourceID: "source.mov"
        )

        model.saveProjectBundledWaveformPeaksIfPossible(projectURL: projectURL)

        #expect(FileManager.default.fileExists(
            atPath: AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL).path
        ))

        let fingerprint = try #require(WaveformAsyncLoader.canonicalMediaCacheKey(for: videoURL))
        #expect(AISSProjectWaveformPeakAssetStore.restore(
            projectURL: projectURL, expectedFingerprint: fingerprint
        ) == .restored(WaveformPeakResult(waveform: peaks, duration: 4)))
    }

    /// The bundled peak asset and the combined waveform/VAD asset must coexist in
    /// the same project (working set and Derived cache) without either clobbering the other.
    @Test func projectBundledWaveformPeakAndVADAssetsCoexist() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("wf-peak-vad-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let vadKey = "coexist-vad-\(UUID().uuidString)"
        defer {
            WaveformSpeechRegionCombinedDiskCache.removePayloadForTesting(for: vadKey)
            try? FileManager.default.removeItem(at: dir)
        }
        let videoURL = dir.appendingPathComponent("source.mov")
        try Data("coexist-waveform-source".utf8).write(to: videoURL)
        let projectURL = dir.appendingPathComponent("Coexist.finalier")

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
            for: vadKey
        )

        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        model.replaceSelectedVideoURL(with: videoURL)
        model.waveformVADProjectAssetResolvedCacheKey = vadKey
        let peaks: [Float] = [0.1, 0.5, 0.9]
        model.waveformPeaks = peaks
        model.waveformCache = WaveformLowResolutionCache.build(
            peaks: peaks, duration: 3, fps: 30, sourceID: "source.mov"
        )

        model.saveWaveformVADProjectAssetIfPossible(projectURL: projectURL)
        model.saveProjectBundledWaveformPeaksIfPossible(projectURL: projectURL)

        #expect(FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectVADAssetStore.keySidecarURL(projectURL: projectURL).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectWaveformPeakAssetStore.assetURL(projectURL: projectURL).path
        ))
        #expect(FileManager.default.fileExists(
            atPath: AISSProjectWaveformPeakAssetStore.manifestURL(projectURL: projectURL).path
        ))
    }
}
