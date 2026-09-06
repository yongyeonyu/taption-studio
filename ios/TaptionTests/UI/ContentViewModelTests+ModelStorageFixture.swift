import Foundation
import Testing
@testable import Taption

/// DEX-104: unit coverage for the env-gated model-storage fixture seam
/// behind the settings "모델 저장 공간" delete-unused device proof (KPD-083).
@MainActor
extension ContentViewModelTests {
    private static let modelStorageFixtureEnvironment = [
        "AISS_FORCE_MODEL_STORAGE_FIXTURE": "1"
    ]

    private func removeModelStorageFixtureDirectories(fileManager: FileManager = .default) {
        try? fileManager.removeItem(at: ContentViewModel.whisperMenuModelBaseURL(fileManager: fileManager))
        try? fileManager.removeItem(at: ContentViewModel.legacyWhisperMenuModelBaseURL(fileManager: fileManager))
    }

    @Test func modelStorageFixtureRequestFlagParsesEnvironment() {
        #expect(ContentViewModel.whisperModelStorageFixtureIsRequested(environment: ["AISS_FORCE_MODEL_STORAGE_FIXTURE": "1"]))
        #expect(!ContentViewModel.whisperModelStorageFixtureIsRequested(environment: ["AISS_FORCE_MODEL_STORAGE_FIXTURE": "0"]))
        #expect(!ContentViewModel.whisperModelStorageFixtureIsRequested(environment: [:]))
    }

    @Test func modelStorageFixturePlanTargetsTwoInstalledOneUnused() {
        #expect(ContentViewModel.whisperModelStorageFixtureModelIDs == [.smallMultilingual, .largeMultilingual])
        #expect(ContentViewModel.whisperModelStorageFixtureSelectedModelID == .smallMultilingual)
        #expect(ContentViewModel.whisperModelStorageFixtureUnusedModelID == .largeMultilingual)
        // Deterministic payload: identical inputs produce identical bytes so
        // repeated runs digest identically; distinct paths never collide.
        #expect(
            ContentViewModel.whisperModelStorageFixtureArtifactPayload(modelID: .smallMultilingual, relativePath: "config.json")
                == ContentViewModel.whisperModelStorageFixtureArtifactPayload(modelID: .smallMultilingual, relativePath: "config.json")
        )
        #expect(
            ContentViewModel.whisperModelStorageFixtureArtifactPayload(modelID: .smallMultilingual, relativePath: "config.json")
                != ContentViewModel.whisperModelStorageFixtureArtifactPayload(modelID: .largeMultilingual, relativePath: "config.json")
        )
    }

    @Test func modelStorageFixtureDetectionRequiresExactPayloads() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        removeModelStorageFixtureDirectories(fileManager: fileManager)
        defer { removeModelStorageFixtureDirectories(fileManager: fileManager) }

        let modelID = WhisperRecognitionModelID.smallMultilingual
        let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(
            for: modelID,
            fileManager: fileManager
        )
        #expect(
            try ContentViewModel.writeWhisperModelStorageFixtureModel(
                for: modelID,
                at: modelURL,
                fileManager: fileManager
            )
        )
        #expect(
            ContentViewModel.isWhisperModelStorageFixtureModel(
                for: modelID,
                at: modelURL,
                fileManager: fileManager
            )
        )

        let sentinelURL = ContentViewModel.whisperMenuModelArtifactURL(
            modelURL: modelURL,
            relativePath: "config.json"
        )
        try Data("not-the-debug-fixture".utf8).write(to: sentinelURL, options: .atomic)
        #expect(
            !ContentViewModel.isWhisperModelStorageFixtureModel(
                for: modelID,
                at: modelURL,
                fileManager: fileManager
            )
        )
    }

    @Test func modelStorageFixtureFabricatesInstalledTwoUnusedOneState() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        removeModelStorageFixtureDirectories(fileManager: fileManager)
        defer { removeModelStorageFixtureDirectories(fileManager: fileManager) }

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.applyForcedModelStorageFixtureIfNeeded(
            environment: Self.modelStorageFixtureEnvironment,
            fileManager: fileManager
        )

        #expect(model.whisperRecognitionMenuState.installedModelIDs == [.smallMultilingual, .largeMultilingual])
        #expect(model.whisperRecognitionMenuState.selectedModelID == .smallMultilingual)
        let summary = model.whisperModelStorageSummary
        #expect(summary.installedModelCount == 2)
        #expect(summary.unusedModelIDs == [.largeMultilingual])
        #expect(summary.totalInstalledByteCount > 0)

        for modelID in ContentViewModel.whisperModelStorageFixtureModelIDs {
            let modelURL = ContentViewModel.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
            #expect(ContentViewModel.isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager))
        }

        let fixtureEvents = recorder.events.filter { $0.0 == "model_storage_forced_fixture" }
        #expect(fixtureEvents.count == 1)
        let fields = try #require(fixtureEvents.last?.1)
        #expect(fields["status"] == .string("ok"))
        #expect(fields["source"] == .string("debug_env"))
        #expect(fields["installed_model_count"] == .int(2))
        #expect(fields["unused_model_count"] == .int(1))
        #expect(fields["unused_model_ids"] == .string("large_multilingual"))
        #expect(fields["selected_model_id"] == .string("small_multilingual"))
        #expect(fields["fabricated_model_ids"] == .string("large_multilingual,small_multilingual"))

        // One-shot guard: a second application never re-fires.
        model.applyForcedModelStorageFixtureIfNeeded(
            environment: Self.modelStorageFixtureEnvironment,
            fileManager: fileManager
        )
        #expect(recorder.events.filter { $0.0 == "model_storage_forced_fixture" }.count == 1)
    }

    @Test func modelStorageFixtureRemainsPinnedToSmallAfterLaterDiskHydration() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        removeModelStorageFixtureDirectories(fileManager: fileManager)
        defer { removeModelStorageFixtureDirectories(fileManager: fileManager) }

        let model = ContentViewModel(previewMode: false)
        model.applyForcedModelStorageFixtureIfNeeded(
            environment: Self.modelStorageFixtureEnvironment,
            fileManager: fileManager
        )
        model.selectWhisperMenuModelForModelStorageFixture(.largeMultilingual)

        model.hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "unit_test_late_launch_hydration",
            fileManager: fileManager
        )

        #expect(model.whisperRecognitionMenuState.selectedModelID == .smallMultilingual)
        #expect(model.whisperModelStorageSummary.unusedModelIDs == [.largeMultilingual])
    }

    @Test func modelStorageFixtureIsInertWithoutEnvironmentFlag() {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        removeModelStorageFixtureDirectories(fileManager: fileManager)
        defer { removeModelStorageFixtureDirectories(fileManager: fileManager) }

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })

        model.applyForcedModelStorageFixtureIfNeeded(environment: [:], fileManager: fileManager)

        #expect(model.whisperRecognitionMenuState.installedModelIDs.isEmpty)
        #expect(!model.didForceModelStorageFixture)
        #expect(!recorder.events.contains { $0.0 == "model_storage_forced_fixture" })
        let smallURL = ContentViewModel.whisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fileManager)
        #expect(!fileManager.fileExists(atPath: smallURL.path))
    }

    @Test func modelStorageFixtureNeverOverwritesPreexistingCompleteModel() throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        removeModelStorageFixtureDirectories(fileManager: fileManager)
        defer { removeModelStorageFixtureDirectories(fileManager: fileManager) }

        // Simulate a real (non-fixture) complete Small install.
        let smallURL = ContentViewModel.whisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fileManager)
        try createCompleteWhisperMenuModelFixture(at: smallURL, fileManager: fileManager)
        let sentinelURL = ContentViewModel.whisperMenuModelArtifactURL(
            modelURL: smallURL,
            relativePath: "config.json"
        )
        let preexistingContent = try Data(contentsOf: sentinelURL)

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.applyForcedModelStorageFixtureIfNeeded(
            environment: Self.modelStorageFixtureEnvironment,
            fileManager: fileManager
        )

        #expect(try Data(contentsOf: sentinelURL) == preexistingContent)
        let fields = try #require(recorder.events.last { $0.0 == "model_storage_forced_fixture" }?.1)
        #expect(fields["preexisting_model_ids"] == .string("small_multilingual"))
        #expect(fields["fabricated_model_ids"] == .string("large_multilingual"))
        #expect(fields["status"] == .string("ok"))
    }

    @Test func modelStorageFixtureDeleteUnusedRemovesOnlyUnusedModel() async throws {
        let fileManager = WhisperMenuTestFileManager()
        defer { try? FileManager.default.removeItem(at: fileManager.rootURL) }
        removeModelStorageFixtureDirectories(fileManager: fileManager)
        defer { removeModelStorageFixtureDirectories(fileManager: fileManager) }

        let recorder = AutomationEventRecorder()
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            recorder.append(event, fields: fields)
        })
        model.applyForcedModelStorageFixtureIfNeeded(
            environment: Self.modelStorageFixtureEnvironment,
            fileManager: fileManager
        )

        model.deleteUnusedWhisperRecognitionModels(fileManager: fileManager)
        let smallURL = ContentViewModel.whisperMenuModelDirectoryURL(for: .smallMultilingual, fileManager: fileManager)
        let largeURL = ContentViewModel.whisperMenuModelDirectoryURL(for: .largeMultilingual, fileManager: fileManager)
        for _ in 0..<40 where fileManager.fileExists(atPath: largeURL.path) {
            try await Task.sleep(nanoseconds: 50_000_000)
        }

        #expect(!fileManager.fileExists(atPath: largeURL.path))
        #expect(ContentViewModel.isCompleteWhisperMenuModelDirectory(smallURL, fileManager: fileManager))
        #expect(model.whisperRecognitionMenuState.installedModelIDs == [.smallMultilingual])
        #expect(model.whisperRecognitionMenuState.selectedModelID == .smallMultilingual)
        #expect(model.whisperModelStorageSummary.unusedModelIDs.isEmpty)

        let startedFields = try #require(
            recorder.events.last { $0.0 == "whisper_menu_unused_models_delete_started" }?.1
        )
        #expect(startedFields["unused_model_ids"] == .string("large_multilingual"))
        #expect(startedFields["selected_model_id"] == .string("small_multilingual"))
        let completedEvents = recorder.events.filter { $0.0 == "whisper_menu_model_delete_completed" }
        #expect(completedEvents.count == 1)
        let completedFields = try #require(completedEvents.last?.1)
        #expect(completedFields["model_id"] == .string("large_multilingual"))
        #expect(completedFields["status"] == .string("ok"))
    }
}
