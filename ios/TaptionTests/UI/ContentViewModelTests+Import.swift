import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
import CoreFoundation
import TaptionProjectFormatKit
import UniformTypeIdentifiers
import Testing
@testable import Taption

@Suite struct ProjectFolderImportResolverTests {
    @Test func selectedFolderReturnsOnlySupportedTopLevelProjectFiles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fcpxml = root.appendingPathComponent("A.fcpxml")
        let luma = root.appendingPathComponent("B.lfarchive")
        let ignored = root.appendingPathComponent("notes.txt")
        try Data().write(to: fcpxml)
        try Data().write(to: luma)
        try Data().write(to: ignored)

        #expect(
            ProjectFolderImportResolver.projectURLs(in: root)
                .map(\.lastPathComponent) == ["A.fcpxml", "B.lfarchive"]
        )
    }

    @Test func emptyOrNonFolderSelectionHasNoProjects() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("Project.fcpxml")
        try Data().write(to: file)

        #expect(ProjectFolderImportResolver.projectURLs(in: root.appendingPathComponent("missing")).isEmpty)
        #expect(ProjectFolderImportResolver.projectURLs(in: file).isEmpty)
    }
}

@MainActor
@Suite struct ProjectFolderImportSafetyTests {
    @Test func ambiguousFolderFailsBeforeMutatingCurrentProject() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data().write(to: root.appendingPathComponent("A.fcpxml"))
        try Data().write(to: root.appendingPathComponent("B.lfarchive"))

        let sentinel = SubtitleSegment(
            index: 1,
            start: 1,
            end: 2,
            text: "keep current project"
        )
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [sentinel]

        model.handleProjectImportPickerResult(.success([root]))

        #expect(model.projectImportErrorMessage == AppUIStrings.projectImportAmbiguousMessage)
        #expect(model.subtitles == [sentinel])
        #expect(model.loadedAISSProjectURL == nil)
    }

    @Test func malformedFinalCutProjectFailsBeforeMutatingCurrentProject() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "not xml".write(
            to: root.appendingPathComponent("Broken.fcpxml"),
            atomically: true,
            encoding: .utf8
        )

        let sentinel = SubtitleSegment(
            index: 1,
            start: 1,
            end: 2,
            text: "keep malformed import"
        )
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [sentinel]

        model.handleProjectImportPickerResult(.success([root]))

        #expect(model.projectImportErrorMessage == AppUIStrings.projectImportUnsupportedMessage)
        #expect(model.subtitles == [sentinel])
        #expect(model.loadedAISSProjectURL == nil)
    }

    @Test func emptyLumaArchiveFailsBeforeMutatingCurrentProject() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try "{}".write(
            to: root.appendingPathComponent("Empty.lfarchive"),
            atomically: true,
            encoding: .utf8
        )

        let sentinel = SubtitleSegment(
            index: 1,
            start: 1,
            end: 2,
            text: "keep empty luma import"
        )
        let model = ContentViewModel(previewMode: false)
        model.subtitles = [sentinel]

        model.handleProjectImportPickerResult(.success([root]))

        #expect(model.projectImportErrorMessage == AppUIStrings.projectImportUnsupportedMessage)
        #expect(model.subtitles == [sentinel])
        #expect(model.loadedAISSProjectURL == nil)
    }

    @Test func nativeProjectSnapshotAndCollisionImportKeepCompleteValidatedBundle() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sourceFolder = root.appendingPathComponent("Native", isDirectory: true)
        let sourceProject = sourceFolder.appendingPathComponent("Native.fcpxml")
        let managedRoot = root.appendingPathComponent("managed", isDirectory: true)
        try fileManager.createDirectory(at: sourceFolder, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }

        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/native-project-source.mov"),
            displayName: "native-project-source.mov",
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: sourceProject,
            video: video,
            subtitles: [
                SubtitleSegment(index: 1, start: 0, end: 1, text: "native")
            ],
            clips: [],
            environment: .empty,
            styleSettings: SubtitleStyleSettings()
        )
        try "ignore".write(
            to: sourceFolder.appendingPathComponent("unrelated.txt"),
            atomically: true,
            encoding: .utf8
        )

        let snapshot = try LocalAISSProjectStore.makeExportSnapshot(
            of: sourceProject,
            fileManager: fileManager
        )
        defer { try? fileManager.removeItem(at: snapshot.temporaryDirectoryURL) }
        #expect(
            fileManager.fileExists(
                atPath: snapshot.projectArchiveURL.path
            )
        )
        #expect(snapshot.projectArchiveURL.pathExtension == "taptionarchive")
        let archiveBytes = try Data(contentsOf: snapshot.projectArchiveURL)
        #expect(archiveBytes.starts(with: [0x1f, 0x8b]))

        let collisionFolder = managedRoot.appendingPathComponent("Native", isDirectory: true)
        try fileManager.createDirectory(at: collisionFolder, withIntermediateDirectories: true)
        let store = LocalAISSProjectStore(
            projectDirectoryURL: managedRoot,
            fileManager: fileManager
        )
        let importedURL = try store.importTaptionProjectArchive(
            at: snapshot.projectArchiveURL
        )

        #expect(importedURL.lastPathComponent == "Native_1.fcpxml")
        #expect(store.isManagedProjectURL(importedURL))
        #expect(try Data(contentsOf: importedURL) == Data(contentsOf: sourceProject))
        #expect(
            try TaptionFCPXMLProjectAssetsReader.validatedState(
                for: importedURL,
                fileManager: fileManager
            ) != nil
        )
        #expect(
            try String(
                contentsOf: sourceFolder.appendingPathComponent("unrelated.txt"),
                encoding: .utf8
            ) == "ignore"
        )
    }

    @Test func projectArchiveRejectsCorruptionAndTruncationBeforeImport() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let fixture = try makeProjectArchiveFixture(root: root, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: fixture.snapshot.temporaryDirectoryURL) }
        let store = LocalAISSProjectStore(
            projectDirectoryURL: root.appendingPathComponent("managed", isDirectory: true),
            fileManager: fileManager
        )
        var archiveBytes = try Data(contentsOf: fixture.snapshot.projectArchiveURL)
        let corruptionIndex = max(10, archiveBytes.count / 2)
        archiveBytes[corruptionIndex] ^= 0xff
        let corruptedURL = root.appendingPathComponent("Corrupted.taptionarchive")
        try archiveBytes.write(to: corruptedURL)

        #expect(throws: TaptionProjectFolderTransferError.self) {
            try store.importTaptionProjectArchive(at: corruptedURL)
        }

        var truncatedBytes = try Data(contentsOf: fixture.snapshot.projectArchiveURL)
        truncatedBytes.removeLast(min(8, truncatedBytes.count))
        let truncatedURL = root.appendingPathComponent("Truncated.taptionarchive")
        try truncatedBytes.write(to: truncatedURL)
        #expect(throws: TaptionProjectFolderTransferError.self) {
            try store.importTaptionProjectArchive(at: truncatedURL)
        }
    }

    @Test func projectArchiveRejectsConfiguredSizeLimitBeforeExpansion() throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let fixture = try makeProjectArchiveFixture(root: root, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: fixture.snapshot.temporaryDirectoryURL) }
        let compressedSize = try #require(
            fixture.snapshot.projectArchiveURL.resourceValues(forKeys: [.fileSizeKey]).fileSize
        )
        let limits = TaptionProjectArchiveLimits(
            maximumEntryCount: 100,
            maximumPathByteCount: 4_096,
            maximumEntryByteCount: 1_024 * 1_024,
            maximumExpandedByteCount: 4 * 1_024 * 1_024,
            maximumCompressedByteCount: Int64(max(1, compressedSize - 1))
        )
        let store = LocalAISSProjectStore(
            projectDirectoryURL: root.appendingPathComponent("managed", isDirectory: true),
            fileManager: fileManager
        )

        #expect(throws: TaptionProjectFolderTransferError.self) {
            try store.importTaptionProjectArchive(
                at: fixture.snapshot.projectArchiveURL,
                limits: limits
            )
        }
    }

    @Test func projectArchivePickerImportsOffMainActorThenPublishesResult() async throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: root) }
        let fixture = try makeProjectArchiveFixture(root: root, fileManager: fileManager)
        defer { try? fileManager.removeItem(at: fixture.snapshot.temporaryDirectoryURL) }
        let managedRoot = root.appendingPathComponent("managed", isDirectory: true)
        let store = LocalAISSProjectStore(
            projectDirectoryURL: managedRoot,
            fileManager: fileManager
        )
        let model = ContentViewModel(previewMode: false, localProjectStore: store)

        model.handleProjectImportPickerResult(.success([fixture.snapshot.projectArchiveURL]))

        let importTask = try #require(model.taptionProjectArchiveImportTask)
        await importTask.value
        #expect(model.taptionProjectArchiveImportTask == nil)
        #expect(store.projectFiles().count == 1)
        #expect(model.loadedAISSProjectURL != nil)
    }

    @Test func projectExportCancellationReachesWorkerAndRemovesTemporaryOutput() async throws {
        let fileManager = FileManager.default
        let temporaryOutput = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let exportTask = Task {
            try await ContentViewModel.runCancelableTaptionProjectExportWorker {
                try fileManager.createDirectory(
                    at: temporaryOutput,
                    withIntermediateDirectories: true
                )
                defer { try? fileManager.removeItem(at: temporaryOutput) }
                while true {
                    try Task.checkCancellation()
                    Thread.sleep(forTimeInterval: 0.001)
                }
            }
        }

        for _ in 0..<1_000 where !fileManager.fileExists(atPath: temporaryOutput.path) {
            await Task.yield()
        }
        #expect(fileManager.fileExists(atPath: temporaryOutput.path))
        exportTask.cancel()
        do {
            try await exportTask.value
            Issue.record("Cancelled export worker unexpectedly completed")
        } catch is CancellationError {
            // Expected: the outer task cancels its detached archive worker.
        }
        #expect(!fileManager.fileExists(atPath: temporaryOutput.path))
    }

    private func makeProjectArchiveFixture(
        root: URL,
        fileManager: FileManager
    ) throws -> (snapshot: TaptionProjectExportSnapshot, sourceProject: URL) {
        let sourceFolder = root
            .appendingPathComponent("ArchiveFixture", isDirectory: true)
        let sourceProject = sourceFolder
            .appendingPathComponent("ArchiveFixture.fcpxml")
        try fileManager.createDirectory(at: sourceFolder, withIntermediateDirectories: true)
        let video = FinalCutProjectExportVideo(
            fileURL: URL(fileURLWithPath: "/tmp/archive-fixture.mov"),
            displayName: "archive-fixture.mov",
            duration: 10,
            fps: 30,
            width: 1920,
            height: 1080
        )
        _ = try TaptionFCPXMLProjectWriter().write(
            to: sourceProject,
            video: video,
            subtitles: [
                SubtitleSegment(index: 1, start: 0, end: 1, text: "archive")
            ],
            clips: [],
            environment: .empty,
            styleSettings: SubtitleStyleSettings()
        )
        return (
            try LocalAISSProjectStore.makeExportSnapshot(
                of: sourceProject,
                fileManager: fileManager
            ),
            sourceProject
        )
    }
}

@MainActor
struct ContentViewModelClearCacheTests {
    @Test func clearTemporaryWorkspacePreservesRecentProjects() async throws {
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

        await model.clearTemporaryWorkspace()

        #expect(model.recentProjects.count == 1)
        #expect(recentStore.load().count == 1)
        #expect(clearEventFields["recent_projects_preserved"] == .bool(true))
        #expect(clearEventFields["recent_project_count"] == .int(1))
    }

    @Test func clearTemporaryWorkspaceCancelsAndWaitsForModelPrewarm() async throws {
        let suiteName = "ContentViewModelClearCacheTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var clearEventFields: [String: AutomationLogValue] = [:]
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { event, fields in
                if event == "temporary_workspace_cleared" {
                    clearEventFields = fields
                }
            }
        )
        model.whisperModelPrewarmModelID = .smallMultilingual
        model.whisperModelPrewarmModelPath = "/tmp/whisper-small"
        model.whisperModelPrewarmTask = Task<WhisperKitRecognitionPreparationResult?, Never> {
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                return nil
            }
            return nil
        }

        await model.clearTemporaryWorkspace()

        #expect(model.whisperModelPrewarmTask == nil)
        #expect(model.whisperModelPrewarmModelID == nil)
        #expect(model.whisperModelPrewarmModelPath == nil)
        #expect(clearEventFields["prewarm_cancelled_for_clear"] == .bool(true))
        #expect(clearEventFields["e5rt_cache_reclaim_safe"] == .bool(true))
    }

    @Test func clearTemporaryWorkspaceDefersE5RTWhileDeviceProofOwnsAModel() async throws {
        let suiteName = "ContentViewModelClearCacheTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var clearEventFields: [String: AutomationLogValue] = [:]
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { event, fields in
                if event == "temporary_workspace_cleared" {
                    clearEventFields = fields
                }
            }
        )
        let proofTask = Task<Void, Never> {
            try? await Task.sleep(for: .seconds(30))
        }
        model.whisperDeviceProofTask = proofTask

        await model.clearTemporaryWorkspace()

        #expect(model.whisperDeviceProofTask != nil)
        #expect(clearEventFields["e5rt_cache_reclaim_safe"] == .bool(false))
        proofTask.cancel()
        await proofTask.value
        model.whisperDeviceProofTask = nil
    }

    @Test func e5rtCacheReclaimSafetyIncludesLaunchHydrationTask() async throws {
        let suiteName = "ContentViewModelClearCacheTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var clearEventFields: [String: AutomationLogValue] = [:]
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            automationLogger: { event, fields in
                if event == "temporary_workspace_cleared" {
                    clearEventFields = fields
                }
            }
        )
        let hydrationTask = Task<Void, Never> {
            try? await Task.sleep(for: .seconds(30))
        }
        model.whisperMenuLaunchHydrationTask = hydrationTask

        await model.clearTemporaryWorkspace()

        #expect(model.whisperMenuLaunchHydrationTask != nil)
        #expect(clearEventFields["e5rt_cache_reclaim_safe"] == .bool(false))
        hydrationTask.cancel()
        await hydrationTask.value
        model.whisperMenuLaunchHydrationTask = nil
    }
}

private final class ProjectDeletionFailingFileManager: FileManager, @unchecked Sendable {
    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        throw CocoaError(.fileWriteNoPermission)
    }

    override func removeItem(at URL: URL) throws {
        throw CocoaError(.fileWriteNoPermission)
    }
}

extension ContentViewModelTests {
    @Test func oversizedSRTFailsBeforeReplacingCurrentDocument() throws {
        let oversizedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("oversized-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: oversizedURL) }
        try Data(repeating: 0x41, count: SRTDocumentPreview.maximumByteCount + 1)
            .write(to: oversizedURL)

        let model = ContentViewModel(previewMode: true)
        let priorSRT = URL(fileURLWithPath: "/tmp/prior-document.srt")
        model.selectedSrtURL = priorSRT
        let priorSubtitles = model.subtitles

        #expect(!model.loadSrt(from: oversizedURL))
        #expect(model.selectedSrtURL == priorSRT)
        #expect(model.subtitles == priorSubtitles)
    }

    @Test func CP949ExclusiveSRTMatchesPreviewAndImport() throws {
        let cp949 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(0x0422)))
        let source = "1\n00:00:00,000 --> 00:00:01,000\n똠\n"
        let bytes = try #require(source.data(using: cp949))
        let preview = try SRTDocumentPreview.decode(bytes, filename: "cp949.srt")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("cp949-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: url) }
        try bytes.write(to: url)
        let model = ContentViewModel(previewMode: false)

        #expect(preview.cues.map(\.text) == ["똠"])
        #expect(model.loadSrt(from: url))
        #expect(model.subtitles.map(\.text) == preview.cues.map(\.text))
    }

    @Test func invalidSRTKeepsCurrentProjectSelectionSubtitleStyleAndUndo() throws {
        let model = ContentViewModel(previewMode: true)
        let segmentID = try #require(model.subtitles.first?.id)
        model.updateSubtitleText(for: segmentID, to: "Edited current project")
        let selectedSRT = URL(fileURLWithPath: "/tmp/current-project.srt")
        let projectURL = URL(fileURLWithPath: "/tmp/current-project.aissproj")
        model.selectedSrtURL = selectedSRT
        model.loadedAISSProjectURL = projectURL
        var style = model.subtitleStyleSettings
        style.fontSize += 1
        model.subtitleStyleSettings = style

        let beforeSubtitles = model.subtitles
        let beforeStyle = model.subtitleStyleSettings
        let beforeUndoCount = model.subtitleEditHistory.undoCount
        let invalidURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("invalid-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: invalidURL) }
        try Data("this is not an SRT document".utf8).write(to: invalidURL)

        #expect(!model.loadSrt(from: invalidURL))
        #expect(model.selectedSrtURL == selectedSRT)
        #expect(model.loadedAISSProjectURL == projectURL)
        #expect(model.subtitles == beforeSubtitles)
        #expect(model.subtitleStyleSettings == beforeStyle)
        #expect(model.subtitleEditHistory.undoCount == beforeUndoCount)

        let corruptedSRT = Data("1\n00:00:00,000 --> 00:00:01,000\n".utf8)
            + Data([0x81])
            + Data("\n".utf8)
        try corruptedSRT.write(to: invalidURL)
        #expect(!model.loadSrt(from: invalidURL))
        #expect(model.selectedSrtURL == selectedSRT)
        #expect(model.loadedAISSProjectURL == projectURL)
        #expect(model.subtitles == beforeSubtitles)
        #expect(model.subtitleStyleSettings == beforeStyle)
        #expect(model.subtitleEditHistory.undoCount == beforeUndoCount)

        let cp949 = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(0x0422)))
        var truncatedKorean = try #require(
            "1\n00:00:00,000 --> 00:00:01,000\n안녕하세요\n".data(using: cp949)
        )
        truncatedKorean.removeLast()
        truncatedKorean.removeLast()
        truncatedKorean.append(0x0a)
        try truncatedKorean.write(to: invalidURL)
        #expect(!model.loadSrt(from: invalidURL))
        #expect(model.selectedSrtURL == selectedSRT)
        #expect(model.loadedAISSProjectURL == projectURL)
        #expect(model.subtitles == beforeSubtitles)
        #expect(model.subtitleStyleSettings == beforeStyle)
        #expect(model.subtitleEditHistory.undoCount == beforeUndoCount)
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.first?.text != "Edited current project")
    }

    @Test func loadingSRTInvalidatesPriorRecognitionGeneration() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recognition-transition-\(UUID().uuidString).srt")
        defer { try? FileManager.default.removeItem(at: url) }
        try """
        1
        00:00:00,000 --> 00:00:01,000
        Imported SRT
        """.write(to: url, atomically: true, encoding: .utf8)
        let model = ContentViewModel(previewMode: false)
        let staleRequestID = model.beginWhisperRecognitionRequest()
        let staleRecognitionTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.whisperUserRecognitionTask = staleRecognitionTask
        model.transcriptStore.replace(
            analysis: nil,
            provenances: [.legacyUnknown]
        )

        #expect(model.loadSrt(from: url))
        let importedTexts = model.subtitles.map(\.text)
        #expect(importedTexts == ["Imported SRT"])
        #expect(model.whisperRecognitionRequestID == nil)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(staleRecognitionTask.isCancelled)
        #expect(model.transcriptStore.snapshot.provenances.isEmpty)

        await model.applyWhisperProgressiveSnapshotPreparingOffMain(
            makeWhisperProgressiveSnapshotPacket(
                rows: [
                    WhisperRecognitionDraftRow(
                        id: UUID(),
                        start: 0,
                        end: 1,
                        text: "stale prior document caption",
                        state: .finalized,
                        sourceWindowID: UUID()
                    )
                ],
                isFinal: true
            ),
            bypassPlaybackCoalescing: true,
            recognitionRequestID: staleRequestID
        )

        #expect(model.subtitles.map(\.text) == importedTexts)
    }

    @Test func loadingTextDocumentInvalidatesPriorRecognitionGeneration() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("recognition-transition-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try "Imported text document".write(to: url, atomically: true, encoding: .utf8)
        let model = ContentViewModel(previewMode: false)
        let staleRequestID = model.beginWhisperRecognitionRequest()
        let staleRecognitionTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.whisperUserRecognitionTask = staleRecognitionTask
        model.transcriptStore.replace(
            analysis: nil,
            provenances: [.legacyUnknown]
        )

        model.loadTextDocument(from: url)
        let importedTexts = model.subtitles.map(\.text)
        #expect(!importedTexts.isEmpty)
        #expect(model.whisperRecognitionRequestID == nil)
        #expect(model.whisperUserRecognitionTask == nil)
        #expect(staleRecognitionTask.isCancelled)
        #expect(model.transcriptStore.snapshot.provenances.isEmpty)

        await model.applyWhisperProgressiveSnapshotPreparingOffMain(
            makeWhisperProgressiveSnapshotPacket(
                rows: [
                    WhisperRecognitionDraftRow(
                        id: UUID(),
                        start: 0,
                        end: 1,
                        text: "stale prior document caption",
                        state: .finalized,
                        sourceWindowID: UUID()
                    )
                ],
                isFinal: true
            ),
            bypassPlaybackCoalescing: true,
            recognitionRequestID: staleRequestID
        )

        #expect(model.subtitles.map(\.text) == importedTexts)
    }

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

    @Test func nleTimelinePresentationTreatsSingleAndMulticlipTruthAsLoadedWithoutSingleSourceSelection() {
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
        #expect(model.isVideoLoaded == true)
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

        #expect(model.isVideoLoaded == true)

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

    @Test func openFileTypesIncludeMovieMatroskaSrtTextAndFCPXMLProject() {
        let model = ContentViewModel(previewMode: false)

        #expect(model.openFileTypes.contains(.movie))
        #expect(model.openFileTypes.contains(.plainText))
        if let webMType = UTType(filenameExtension: "webm") {
            #expect(model.openFileTypes.contains(webMType))
        }
        if let matroskaType = UTType(filenameExtension: "mkv") {
            #expect(model.openFileTypes.contains(matroskaType))
        }
        if let srtType = UTType(filenameExtension: "srt") {
            #expect(model.openFileTypes.contains(srtType))
        }
        if let projectType = UTType(filenameExtension: "fcpxml") {
            #expect(model.openFileTypes.contains(projectType))
        }
    }

    @Test func matroskaAV1UsesTheLibwebmDav1dCompatibilityRoute() {
        #expect(
            ContentViewModel.shouldUseMatroskaCompatibilityTranscoder(
                sourceCodec: .av1,
                sourceContainer: "webm"
            )
        )
        #expect(
            ContentViewModel.shouldUseMatroskaCompatibilityTranscoder(
                sourceCodec: .av1,
                sourceContainer: " MKV "
            )
        )
        #expect(
            !ContentViewModel.shouldUseMatroskaCompatibilityTranscoder(
                sourceCodec: .av1,
                sourceContainer: "mp4"
            )
        )
        #expect(
            ContentViewModel.shouldUseMatroskaCompatibilityTranscoder(
                sourceCodec: .vp9,
                sourceContainer: "webm"
            )
        )
        #expect(
            !ContentViewModel.shouldUseMatroskaCompatibilityTranscoder(
                sourceCodec: .vp9,
                sourceContainer: "mp4"
            )
        )
        #expect(
            !ContentViewModel.shouldUseMatroskaCompatibilityTranscoder(
                sourceCodec: .av1,
                sourceContainer: "mka"
            )
        )
    }

    @Test func projectPickerUsesFolderOrCompressedArchiveSingleSelectionMode() {
        let model = ContentViewModel(previewMode: false)

        model.presentProjectFilePicker()

        #expect(model.isImportPickerPresented)
        #expect(model.isProjectBrowserPresented == false)
        #expect(model.importPickerAllowsMultipleSelection == false)
        #expect(model.importPickerAllowedContentTypes == model.projectFileTypes)
        #expect(model.projectFileTypes.contains(.folder))
        if let archiveType = UTType(filenameExtension: "taptionarchive") {
            #expect(model.projectFileTypes.contains(archiveType))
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

    @Test(arguments: [false, true])
    func projectBrowserResolvedCollectionDeletionKeepsActiveExportLocked(child: Bool) async throws {
        let localProject = makeLocalProjectStore()
        let root = localProject.directory.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: root) }
        let collection = root.appendingPathComponent("current-group")
        let oldCollection = root.appendingPathComponent("old-group")
        let item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        let sibling = BatchCaptionQueueItem(source: .photos("sibling"), displayName: "Sibling.mov")
        var job = BatchCaptionQueueJob()
        job.items = [item, sibling]
        try FileManager.default.createDirectory(at: collection, withIntermediateDirectories: true)
        let reference = BatchCaptionQueueAccessReference(url: collection)
        _ = try #require(reference.bookmark)
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(reference)) as? [String: Any])
        object["url"] = oldCollection.absoluteString
        job.collectionFolder = try JSONDecoder().decode(BatchCaptionQueueAccessReference.self,
            from: JSONSerialization.data(withJSONObject: object))
        // Provide only this test's checkpoint to the production preflight.
        // Do not select a queue or alter any other job's persisted data.
        let checkpointDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BatchCaptionQueue").appendingPathComponent(job.id.uuidString)
        try FileManager.default.createDirectory(at: checkpointDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: checkpointDirectory) }
        try JSONEncoder().encode(job).write(to: checkpointDirectory.appendingPathComponent("queue.json"))
        let native = collection.appendingPathComponent("children/\(item.id.uuidString)/edits/project.fcpxml")
        try FileManager.default.createDirectory(at: native.deletingLastPathComponent(), withIntermediateDirectories: true)
        let nativeBytes = Data("active export source".utf8)
        try nativeBytes.write(to: native)
        let group = RecentProjectEntry(id: "collection:\(job.id.uuidString)", displayName: "Group",
            path: oldCollection.appendingPathComponent("collection.json").path,
            bookmarkData: nil, lastOpenedAt: Date(), sourceKind: .collectionProject)
        let selectedChild = RecentProjectEntry(id: "collection:\(job.id.uuidString):child:\(item.id.uuidString)",
            displayName: "Child", path: oldCollection.appendingPathComponent("children/\(item.id.uuidString)/edits/project.fcpxml").path,
            bookmarkData: nil, lastOpenedAt: Date(), sourceKind: .collectionChildProject)
        let otherChild = RecentProjectEntry(id: "collection:\(job.id.uuidString):child:\(sibling.id.uuidString)",
            displayName: "Sibling", path: oldCollection.appendingPathComponent("children/\(sibling.id.uuidString)/edits/project.fcpxml").path,
            bookmarkData: nil, lastOpenedAt: Date(), sourceKind: .collectionChildProject)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        recentStore.registerCollectionProjects([group, selectedChild, otherChild])
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, recentProjectStore: recentStore,
            localProjectStore: localProject.store, automationLogger: { event, fields in recorder.append(event, fields: fields) })
        model.loadedAISSProjectURL = native
        var handlerCalled = false
        model.deleteGroupProjectHandler = { url, _, _, _ in
            #expect(BatchCaptionCollectionStore.canonicalFilePath(url)
                == BatchCaptionCollectionStore.canonicalFilePath(collection.appendingPathComponent("collection.json")))
            handlerCalled = true
            return true
        }
        let coordinator = BackgroundBurnedExportCoordinator.shared
        try #require(coordinator.beginSnapshotPreparation(projectIdentifier: "project:\(native.standardizedFileURL.path)",
            projectDisplayName: "Controlled"))
        defer { coordinator.finishSnapshotPreparation() }

        model.deleteProjectBrowserEntry(child ? selectedChild : group)
        await model.projectBrowserDeletionTask?.value
        #expect(!handlerCalled)
        #expect(model.statusMessage == AppUIStrings.backgroundBurnedExportProjectLockedMessage)
        #expect(model.loadedAISSProjectURL == native)
        #expect(recentStore.collectionProjects().count == 3)
        #expect(try Data(contentsOf: native) == nativeBytes)
        if child {
            // A different child remains independently deletable.
            model.deleteProjectBrowserEntry(otherChild)
            await model.projectBrowserDeletionTask?.value
            #expect(await waitForAutomationEvent(recorder, named: "project_browser_project_deleted"))
            #expect(handlerCalled)
            #expect(recentStore.collectionProjects().count == 2)
            #expect(model.loadedAISSProjectURL == native)
            #expect(try Data(contentsOf: native) == nativeBytes)
        }
    }

    @Test(arguments: [false, true])
    func projectBrowserMissingCollectionDeletionPublishesOrPreservesCatalog(failed: Bool) async throws {
        let localProject = makeLocalProjectStore()
        let root = localProject.directory.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: root) }
        let parent = root.appendingPathComponent("authorized")
        let collection = parent.appendingPathComponent("group")
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
        var job = BatchCaptionQueueJob()
        let item = BatchCaptionQueueItem(source: .photos("controlled"), displayName: "Controlled.mov")
        job.items = [item]
        job.collectionFolder = .init(url: collection)
        job.folderAccesses = [.init(url: parent)]
        let queueStore = BatchCaptionQueueStore(rootURL: root.appendingPathComponent("queue"))
        try await queueStore.save(job)
        let manifest = collection.appendingPathComponent("collection.json")
        let group = RecentProjectEntry(id: "collection:\(job.id.uuidString)", displayName: "Group",
            path: manifest.path, bookmarkData: nil, lastOpenedAt: Date(), sourceKind: .collectionProject)
        let child = RecentProjectEntry(id: "collection:\(job.id.uuidString):child:\(item.id.uuidString)",
            displayName: "Child", path: collection.appendingPathComponent("children/child/project.fcpxml").path,
            bookmarkData: nil, lastOpenedAt: Date(), sourceKind: .collectionChildProject)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        recentStore.registerCollectionProjects([group, child])
        _ = recentStore.recordProject(url: manifest, sourceKind: .collectionProject,
            displayName: group.displayName, projectIdentity: group.id)
        try FileManager.default.removeItem(at: manifest)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, recentProjectStore: recentStore,
            localProjectStore: localProject.store, automationLogger: { event, fields in recorder.append(event, fields: fields) })
        model.deleteGroupProjectHandler = { url, id, childID, _ in
            #expect(id == job.id && childID == nil)
            if failed { throw CocoaError(.fileReadNoSuchFile) }
            _ = try await queueStore.deleteCollectionProject(at: url, expectedID: id, childID: childID)
            return true
        }
        #expect(model.projectBrowserEntries.count == 2)
        model.deleteProjectBrowserEntry(group)
        let eventName = failed ? "project_browser_project_delete_failed" : "project_browser_project_deleted"
        #expect(await waitForAutomationEvent(recorder, named: eventName))
        let event = try #require(recorder.events.last { $0.0 == eventName })
        #expect(event.1["collection_identity"] == .string(group.id))
        #expect(event.1["project_exists_before"] == .bool(false))
        #expect(event.1["matching_browser_count_after"] == .int(failed ? 2 : 0))
        #expect(model.projectBrowserEntries.count == (failed ? 2 : 0))
        #expect(RecentProjectStore(defaults: defaults).collectionProjects().count == (failed ? 2 : 0))
        if failed {
            #expect(event.1["error_domain"] == .string(NSCocoaErrorDomain))
            #expect(event.1["error_code"] == .int(NSFileReadNoSuchFileError))
            #expect(model.statusMessage == AppUIStrings.projectBrowserDeleteFailedMessage)
            #expect(try await queueStore.isCollectionProjectDeleted(for: job.id) == false)
        } else {
            #expect(model.recentProjects.isEmpty)
            #expect(model.statusMessage == AppUIStrings.projectDeletedMessage("collection.json"))
            #expect(try await queueStore.isCollectionProjectDeleted(for: job.id))
        }
    }

    @Test func batchProjectBrowserDeletionContinuesAfterFailureAndPreservesUnselectedProject() async throws {
        let local = makeLocalProjectStore()
        defer { try? FileManager.default.removeItem(at: local.directory) }
        let suite = "batch-project-delete-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let recent = RecentProjectStore(defaults: defaults)
        var entries: [RecentProjectEntry] = []
        for name in ["First", "Denied", "Keep"] {
            let folder = local.directory.appendingPathComponent(name)
            let project = folder.appendingPathComponent("\(name).fcpxml")
            let assets = folder.appendingPathComponent("\(name).assets")
            try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
            try Data("<fcpxml/>".utf8).write(to: project)
            try Data("\(name) caption".utf8).write(to: assets.appendingPathComponent("final.srt"))
            entries.append(try #require(recent.recordProject(url: project).first))
        }
        let deniedFolder = local.directory.appendingPathComponent("Denied")
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: deniedFolder.path) }
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, recentProjectStore: recent,
            localProjectStore: local.store, automationLogger: { event, fields in recorder.append(event, fields: fields) })
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: deniedFolder.path)
        model.deleteProjectBrowserEntries([entries[1], entries[0], entries[0]])
        let task = try #require(model.projectBrowserDeletionTask)
        model.deleteProjectBrowserEntries([entries[2]]) // an active batch must reject a second writer
        await task.value
        #expect(model.projectBrowserDeletionTask == nil)
        let result = try #require(recorder.events.last { $0.0 == "project_browser_batch_delete_completed" })
        #expect(result.1["requested_count"] == .int(2))
        #expect(result.1["deleted_count"] == .int(1))
        #expect(result.1["failed_count"] == .int(1))
        #expect(model.statusMessage == AppUIStrings.projectsDeletedMessage(deleted: 1, failed: 1))
        #expect(!FileManager.default.fileExists(atPath: entries[0].path))
        #expect(Set(recent.load().map(\.id)) == Set([entries[1].id, entries[2].id]))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: deniedFolder.path)
        #expect(try Data(contentsOf: deniedFolder.appendingPathComponent("Denied.assets/final.srt")) == Data("Denied caption".utf8))
        #expect(try Data(contentsOf: local.directory.appendingPathComponent("Keep/Keep.assets/final.srt")) == Data("Keep caption".utf8))
        model.deleteProjectBrowserEntries([entries[1]])
        await model.projectBrowserDeletionTask?.value
        #expect(recent.load().map(\.id) == [entries[2].id])
        #expect(!FileManager.default.fileExists(atPath: entries[1].path))
    }

    @Test func cacheClearDefersWhileAdditionalWorkerIsActive() async {
        let model = ContentViewModel(previewMode: true)
        await model.clearTemporaryWorkspace(additionalWorkActive: { true })
        #expect(model.statusMessage == AppUIStrings.temporaryStorageActiveWorkMessage)
    }

    @Test func projectBrowserDeleteRemovesManagedProjectAndAssets() async throws {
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
        await model.projectBrowserDeletionTask?.value

        #expect(!FileManager.default.fileExists(atPath: projectURL.path))
        #expect(!FileManager.default.fileExists(atPath: assetsURL.path))
        #expect(model.projectBrowserEntries.isEmpty)
        #expect(model.recentProjects.isEmpty)
        #expect(model.statusMessage == AppUIStrings.projectDeletedMessage("Delete Me.fcpxml"))
    }

    @Test func projectBrowserDeletePurgesCanonicalAliasesAndPersistsAfterReload() async throws {
        let localProject = makeLocalProjectStore()
        let root = localProject.directory.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: root) }

        let projectFolderURL = localProject.directory
            .appendingPathComponent("Canonical Project", isDirectory: true)
        let projectURL = projectFolderURL
            .appendingPathComponent("Canonical Project.fcpxml")
        let aliasURL = root.appendingPathComponent("canonical-project-alias.fcpxml")
        let unrelatedFolderURL = localProject.directory
            .appendingPathComponent("Unrelated", isDirectory: true)
        let unrelatedURL = unrelatedFolderURL
            .appendingPathComponent("Unrelated.fcpxml")
        try FileManager.default.createDirectory(
            at: projectFolderURL,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: unrelatedFolderURL,
            withIntermediateDirectories: true
        )
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        try "{}".write(to: unrelatedURL, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(
            at: aliasURL,
            withDestinationURL: projectURL
        )

        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let canonical = try #require(recentStore.recordProject(url: projectURL).first)
        let unrelated = try #require(recentStore.recordProject(url: unrelatedURL).first)
        let aliases = [
            canonical,
            RecentProjectEntry(
                id: "symlink-alias",
                displayName: canonical.displayName,
                path: aliasURL.path,
                bookmarkData: nil,
                lastOpenedAt: Date(timeIntervalSince1970: 2),
                sourceKind: .fcpxmlProject
            ),
            RecentProjectEntry(
                id: "bookmark-alias",
                displayName: "Renamed History",
                path: root.appendingPathComponent("Old Name.fcpxml").path,
                bookmarkData: canonical.bookmarkData,
                lastOpenedAt: Date(timeIntervalSince1970: 3),
                sourceKind: .fcpxmlProject
            ),
            unrelated
        ]
        defaults.set(
            try JSONEncoder().encode(aliases),
            forKey: RecentProjectStore.defaultStorageKey
        )
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store
        )
        let browserEntry = try #require(
            model.projectBrowserEntries.first {
                URL(fileURLWithPath: $0.path).standardizedFileURL
                    == projectURL.standardizedFileURL
            }
        )

        model.deleteProjectBrowserEntry(browserEntry)
        await model.projectBrowserDeletionTask?.value

        #expect(model.recentProjects.map(\.id) == [unrelated.id])
        #expect(recentStore.load().map(\.id) == [unrelated.id])
        let relaunched = ContentViewModel(
            previewMode: false,
            recentProjectStore: RecentProjectStore(defaults: defaults),
            localProjectStore: localProject.store
        )
        #expect(relaunched.recentProjects.map(\.id) == [unrelated.id])
        #expect(!FileManager.default.fileExists(atPath: projectFolderURL.path))
        #expect(FileManager.default.fileExists(atPath: unrelatedURL.path))
    }

    @Test func projectBrowserDeleteCancelsMatchingPrefetchBeforePurgingHome() async throws {
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let projectFolderURL = localProject.directory
            .appendingPathComponent("Prefetched Project", isDirectory: true)
        let projectURL = projectFolderURL
            .appendingPathComponent("Prefetched Project.fcpxml")
        try FileManager.default.createDirectory(
            at: projectFolderURL,
            withIntermediateDirectories: true
        )
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        _ = recentStore.recordProject(url: projectURL)
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store
        )
        let browserEntry = try #require(model.projectBrowserEntries.first)
        let prefetchTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        model.projectBrowserPrefetchTask = prefetchTask
        model.projectBrowserPrefetchEntryID = browserEntry.id
        model.projectBrowserPrefetchModifiedAt = browserEntry.lastOpenedAt

        model.deleteProjectBrowserEntry(browserEntry)
        await model.projectBrowserDeletionTask?.value

        #expect(prefetchTask.isCancelled)
        #expect(model.projectBrowserPrefetchTask == nil)
        #expect(model.projectBrowserPrefetchEntryID == nil)
        #expect(model.projectBrowserPrefetchModifiedAt == nil)
        #expect(model.projectBrowserPrefetchedResult == nil)
        #expect(model.recentProjects.isEmpty)
        #expect(recentStore.load().isEmpty)
    }

    @Test func projectBrowserDeletePurgesRecentRowWhenManagedProjectIsAlreadyMissing() async throws {
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let projectFolderURL = localProject.directory
            .appendingPathComponent("Already Missing", isDirectory: true)
        let projectURL = projectFolderURL.appendingPathComponent("Already Missing.fcpxml")
        try FileManager.default.createDirectory(
            at: projectFolderURL,
            withIntermediateDirectories: true
        )
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let entry = try #require(recentStore.recordProject(url: projectURL).first)
        try FileManager.default.removeItem(at: projectFolderURL)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.deleteProjectBrowserEntry(entry)
        #expect(await waitForAutomationEvent(recorder, named: "project_browser_project_deleted"))

        #expect(model.recentProjects.isEmpty)
        #expect(recentStore.load().isEmpty)
    }

    @Test func projectBrowserDeleteFailureKeepsRecentRowWhileProjectStillExists() async throws {
        let localProject = makeLocalProjectStore()
        defer {
            try? FileManager.default.removeItem(
                at: localProject.directory.deletingLastPathComponent()
            )
        }
        let projectFolderURL = localProject.directory
            .appendingPathComponent("Keep On Failure", isDirectory: true)
        let projectURL = projectFolderURL.appendingPathComponent("Keep On Failure.fcpxml")
        try FileManager.default.createDirectory(
            at: projectFolderURL,
            withIntermediateDirectories: true
        )
        try "{}".write(to: projectURL, atomically: true, encoding: .utf8)
        let suiteName = "ContentViewModelTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let entry = try #require(recentStore.recordProject(url: projectURL).first)
        let failingStore = LocalAISSProjectStore(
            projectDirectoryURL: localProject.directory,
            fileManager: ProjectDeletionFailingFileManager()
        )
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(
            previewMode: false,
            recentProjectStore: recentStore,
            localProjectStore: failingStore,
            automationLogger: { event, fields in recorder.append(event, fields: fields) }
        )

        model.deleteProjectBrowserEntry(entry)
        #expect(await waitForAutomationEvent(recorder, named: "project_browser_project_delete_failed"))

        #expect(FileManager.default.fileExists(atPath: projectURL.path))
        #expect(model.recentProjects.map(\.id) == [entry.id])
        #expect(recentStore.load().map(\.id) == [entry.id])
        #expect(model.statusMessage == AppUIStrings.projectBrowserDeleteFailedMessage)
    }

    @Test func projectBrowserDeniedTraversalKeepsRecentRowAndAllowsRetry() async throws {
        let fm = FileManager.default
        let localProject = makeLocalProjectStore()
        let folder = localProject.directory.appendingPathComponent("Denied")
        let project = folder.appendingPathComponent("Denied.fcpxml")
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
            try? fm.removeItem(at: localProject.directory.deletingLastPathComponent())
        }
        let bytes = Data("retained native project".utf8)
        try bytes.write(to: project)
        let suite = "ContentViewModelTests.denied.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let recentStore = RecentProjectStore(defaults: defaults)
        let entry = try #require(recentStore.recordProject(url: project).first)
        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, recentProjectStore: recentStore,
            localProjectStore: localProject.store,
            automationLogger: { event, fields in recorder.append(event, fields: fields) })
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: folder.path)
        #expect(!fm.fileExists(atPath: project.path))

        model.deleteProjectBrowserEntry(entry)
        #expect(await waitForAutomationEvent(recorder, named: "project_browser_project_delete_failed"))

        let failure = try #require(recorder.events.last { $0.0 == "project_browser_project_delete_failed" })
        #expect(failure.1["error_domain"] == .string(NSCocoaErrorDomain))
        #expect(failure.1["error_code"] == .int(NSFileReadNoPermissionError))
        #expect(failure.1["recent_purged"] == .bool(false))
        #expect(recentStore.load().map(\.id) == [entry.id])
        #expect(model.statusMessage == AppUIStrings.projectBrowserDeleteFailedMessage)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path)
        #expect(try Data(contentsOf: project) == bytes)
        model.deleteProjectBrowserEntry(entry)
        #expect(await waitForAutomationEvent(recorder, named: "project_browser_project_deleted"))
        #expect(!fm.fileExists(atPath: project.path))
        #expect(recentStore.load().isEmpty)
        #expect(model.recentProjects.isEmpty)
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

    @Test func projectOpenSessionRejectsOlderCompletionWithoutClearingNewRequest() {
        var session = ContentViewModel.ProjectOpenLoadSession()
        let firstTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        let firstRequestID = session.beginRequest()
        session.install(firstTask, for: firstRequestID)

        let secondRequestID = session.beginRequest()
        let secondTask = Task<Void, Never> {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        session.install(secondTask, for: secondRequestID)

        #expect(firstTask.isCancelled)
        let rejectedOlderCompletion = session.finishRequest(firstRequestID)
        #expect(!rejectedOlderCompletion)
        #expect(session.requestID == secondRequestID)
        #expect(session.task != nil)
        let acceptedCurrentCompletion = session.finishRequest(secondRequestID)
        #expect(acceptedCurrentCompletion)
        #expect(session.requestID == nil)
        #expect(session.task == nil)
        secondTask.cancel()
    }

    @Test func directProjectOpenWinsOverQueuedOlderRecentCompletion() async throws {
        let first = try makePreloadedAISSProjectLoad()
        let second = try makePreloadedAISSProjectLoad()
        defer {
            try? FileManager.default.removeItem(
                at: first.url.deletingLastPathComponent()
            )
            try? FileManager.default.removeItem(
                at: second.url.deletingLastPathComponent()
            )
        }
        let firstLoaderReturned = DispatchSemaphore(value: 0)
        let firstPath = first.url.standardizedFileURL.path
        let model = ContentViewModel(
            previewMode: false,
            projectEditableTrackLoader: { url in
                if url.standardizedFileURL.path == firstPath {
                    firstLoaderReturned.signal()
                    return first.result
                }
                return second.result
            }
        )
        let firstEntry = RecentProjectEntry(
            id: "first-project",
            displayName: "First Project",
            path: first.url.path,
            bookmarkData: nil,
            lastOpenedAt: Date(timeIntervalSince1970: 1)
        )

        model.openRecentProject(firstEntry)
        let loaderDidReturn = waitForProjectLoaderReturn(firstLoaderReturned)
        #expect(loaderDidReturn)
        // Keep the main actor occupied long enough for the detached loader to
        // pass its cancellation check and queue its completion callback.
        occupyCurrentThread(for: 0.1)

        model.loadAISSProject(from: second.url)
        let acceptedProjectURL = try #require(model.loadedAISSProjectURL)
        #expect(acceptedProjectURL.standardizedFileURL == second.url.standardizedFileURL)

        try await Task.sleep(nanoseconds: 100_000_000)

        #expect(model.loadedAISSProjectURL?.standardizedFileURL == second.url.standardizedFileURL)
        #expect(model.loadedAISSProjectURL?.standardizedFileURL != first.url.standardizedFileURL)
        #expect(model.projectOpenLoadSession.requestID == nil)
        #expect(model.projectOpenLoadSession.task == nil)
    }


    /// Owner device bug (v333): reopening the SAME project worked (synchronous
    /// prefetch fast path) while switching to a DIFFERENT project never
    /// entered the editor — open-scoped tasks survived the trip Home.
    @Test func exitEditorSessionCancelsOpenScopedTasksAndPrefetchState() throws {
        let model = ContentViewModel(previewMode: false)
        let openTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 60_000_000_000) }
        let prefetchTask = Task<Void, Never> { try? await Task.sleep(nanoseconds: 60_000_000_000) }
        let openRequestID = model.projectOpenLoadSession.beginRequest()
        model.projectOpenLoadSession.install(openTask, for: openRequestID)
        model.projectBrowserPrefetchTask = prefetchTask
        model.projectBrowserPrefetchEntryID = "stale-entry"
        model.projectBrowserPrefetchedResult = nil

        model.exitEditorSession()

        #expect(openTask.isCancelled)
        #expect(prefetchTask.isCancelled)
        #expect(model.projectOpenLoadSession.requestID == nil)
        #expect(model.projectOpenLoadSession.task == nil)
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

    private func waitForProjectLoaderReturn(_ semaphore: DispatchSemaphore) -> Bool {
        semaphore.wait(timeout: .now() + 10) == .success
    }

    private func occupyCurrentThread(for interval: TimeInterval) {
        Thread.sleep(forTimeInterval: interval)
    }
}
