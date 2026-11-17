import Foundation

#if DEBUG

extension ContentViewModel {
    /// In-process re-expression of the assertion-class (non-physical-gesture)
    /// model-storage delete-unused forced-fixture XCUITest. Drives
    /// `ContentViewModel` directly instead of `XCUIApplication` taps so the
    /// in-app Test Console covers the pure state/diagnostics assertions of:
    ///   - testModelStorageDeleteUnusedForcedFixture (delete-unused removes the
    ///     unused Large model while the selected Large V3 Turbo model stays intact)
    ///
    /// Both seams are callable in-process: the fixture apply path
    /// (`applyForcedModelStorageFixtureIfNeeded`, mirroring the
    /// `AISS_FORCE_MODEL_STORAGE_FIXTURE` env launch) and the delete handler
    /// (`deleteUnusedWhisperRecognitionModels`, the same method the
    /// `button.settings.model_storage.delete_unused` button invokes).
    func performModelStorageDeleteUnusedAssertionsBetaDeviceTest(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger
    ) async {
        let startedUptime = ProcessInfo.processInfo.systemUptime
        let fileManager = FileManager.default
        var failures: [String] = []

        let fixtureModelIDs = Self.whisperModelStorageFixtureModelIDs
        for modelID in fixtureModelIDs {
            let modelURL = Self.whisperMenuModelDirectoryURL(
                for: modelID,
                fileManager: fileManager
            )
            if Self.isWhisperModelStorageFixtureModel(
                for: modelID,
                at: modelURL,
                fileManager: fileManager
            ) {
                try? fileManager.removeItem(at: modelURL)
            }
        }
        hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "model_storage_fixture_isolation",
            fileManager: fileManager
        )
        let originalMenuState = whisperRecognitionMenuState
        let originalModelURLs = whisperMenuModelURLsByID
        let originalDidForceFixture = didForceModelStorageFixture
        let backups = Self.backUpBetaDeviceTestWhisperModelArtifacts(
            for: fixtureModelIDs,
            testDirectory: configuration.testDirectory,
            fileManager: fileManager
        )
        defer {
            Self.removeBetaDeviceTestWhisperModelArtifacts(
                for: fixtureModelIDs,
                fileManager: fileManager
            )
            Self.restoreBetaDeviceTestWhisperModelBackups(
                backups,
                fileManager: fileManager
            )
            for backupRoot in Set(backups.values.map { $0.deletingLastPathComponent() }) {
                try? fileManager.removeItem(at: backupRoot)
            }
            whisperRecognitionMenuState = originalMenuState
            whisperMenuModelURLsByID = originalModelURLs
            didForceModelStorageFixture = originalDidForceFixture
        }

        // Seed the deterministic two-model fixture (Large V3 Turbo selected, Large unused).
        seedForcedModelStorageFixture()
        try? await Task.sleep(nanoseconds: 300_000_000)

        let seededSummary = whisperModelStorageSummary
        if seededSummary.installedModelCount != 2 { failures.append("installed_model_count") }
        if seededSummary.unusedModelIDs.count != 1 { failures.append("unused_model_count") }
        if seededSummary.unusedModelIDs.map(\.rawValue).joined(separator: ",") != "large_multilingual" {
            failures.append("unused_model_ids")
        }
        if whisperRecognitionMenuState.selectedModelID != .largeV3TurboSTT2 {
            failures.append("selected_model_id")
        }
        proofLogger.log(
            "model_storage_delete_unused_fixture_seeded",
            fields: [
                "workflow": .string("model_storage_delete_unused_assertions"),
                "installed_model_count": .int(seededSummary.installedModelCount),
                "unused_model_count": .int(seededSummary.unusedModelIDs.count),
                "unused_model_ids": .string(seededSummary.unusedModelIDs.map(\.rawValue).joined(separator: ",")),
                "selected_model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue),
                "status": .string("seeded")
            ]
        )

        // Invoke the same handler the delete-unused button calls. Its per-model
        // removal runs on a detached `Task { @MainActor }`, so poll the installed
        // set (yielding the main actor) until the unused model disappears.
        deleteUnusedWhisperRecognitionModels()
        var deletedUnused = false
        for _ in 0..<40 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if !whisperRecognitionMenuState.installedModelIDs.contains(.largeMultilingual) {
                deletedUnused = true
                break
            }
        }
        if !deletedUnused { failures.append("unused_not_deleted") }
        if !whisperRecognitionMenuState.installedModelIDs.contains(.largeV3TurboSTT2) {
            failures.append("selected_deleted")
        }
        if whisperRecognitionMenuState.installedModelIDs.count != 1 {
            failures.append("installed_count_after")
        }

        emitModelStorageDeleteUnusedAssertionsCompletion(
            configuration: configuration,
            proofLogger: proofLogger,
            startedUptime: startedUptime,
            failures: failures
        )
    }

    /// Rebuilds the deterministic two-model forced-fixture in-process, mirroring
    /// the `AISS_FORCE_MODEL_STORAGE_FIXTURE` path
    /// (`applyForcedModelStorageFixtureIfNeeded`). Resets the one-shot guard so
    /// re-seeding re-hydrates the two models from disk.
    private func seedForcedModelStorageFixture() {
        didForceModelStorageFixture = false
        applyForcedModelStorageFixtureIfNeeded(
            environment: [Self.whisperModelStorageFixtureEnvironmentKey: "1"]
        )
    }

    private func emitModelStorageDeleteUnusedAssertionsCompletion(
        configuration: BetaDeviceTestConfiguration,
        proofLogger: BetaDeviceTestFileEventLogger,
        startedUptime: TimeInterval,
        failures: [String]
    ) {
        let summary = whisperModelStorageSummary
        var fields = betaDeviceTestFields(configuration: configuration)
        fields["workflow"] = .string("model_storage_delete_unused_assertions")
        fields["elapsed_sec"] = .double(ProcessInfo.processInfo.systemUptime - startedUptime)
        fields["installed_model_count"] = .int(summary.installedModelCount)
        fields["selected_model_id"] = .string(whisperRecognitionMenuState.selectedModelID.rawValue)
        fields["failure_count"] = .int(failures.count)
        fields["failures"] = .string(failures.joined(separator: ","))
        fields["status"] = .string(failures.isEmpty ? "ok" : "failed")
        // DEX-192: emit the standard workflow-completed row (matching
        // editor_workflow) so the zero-execution gate counts this assertion plan
        // as having executed units. The custom `model_storage_*` proof rows above
        // are not in the gate's counted set; this one is.
        logAutomation("beta_device_test_model_storage_delete_unused_assertions_completed", fields: fields)
        proofLogger.log("beta_device_test_model_storage_delete_unused_assertions_completed", fields: fields)
        logAutomation("beta_device_test_completed", fields: fields)
        proofLogger.log("beta_device_test_completed", fields: fields)
    }
}
#endif
