import Foundation

/// DEX-104: deterministic model-storage fixture for the settings
/// "모델 저장 공간" cleanup proof (KPD-083). Real model downloads are
/// hundreds of MB and network-bound, so with
/// `AISS_FORCE_MODEL_STORAGE_FIXTURE=1` the app fabricates two tiny
/// on-disk model directories (Large V3 Turbo = selected/active, Large =
/// unused) that pass the exact structural + digest validation the real
/// restore path (`restoredWhisperMenuModels`) applies. Both models have no
/// pinned artifact manifest, so their restore digest is self-computed from
/// the files and no network is required. A model with a pinned manifest
/// (Small, Medium) cannot be fabricated: restore rejects it. Delete-unused then exercises the genuine
/// file-removal path and its automation logs. Env-only seam: unset in
/// release, zero behavior change.
extension ContentViewModel {
    nonisolated static let whisperModelStorageFixtureEnvironmentKey = "AISS_FORCE_MODEL_STORAGE_FIXTURE"

    /// Deterministic target state: installed=2, unused=1.
    nonisolated static let whisperModelStorageFixtureSelectedModelID: WhisperRecognitionModelID = .largeV3TurboSTT2
    nonisolated static let whisperModelStorageFixtureUnusedModelID: WhisperRecognitionModelID = .largeMultilingual

    nonisolated static var whisperModelStorageFixtureModelIDs: [WhisperRecognitionModelID] {
        [whisperModelStorageFixtureSelectedModelID, whisperModelStorageFixtureUnusedModelID]
    }

    nonisolated static func whisperModelStorageFixtureIsRequested(
        environment: [String: String]
    ) -> Bool {
        environment[whisperModelStorageFixtureEnvironmentKey] == "1"
    }

    /// Deterministic per-artifact payload so repeated runs produce identical
    /// directory digests (stable checksum in the restore log).
    nonisolated static func whisperModelStorageFixtureArtifactPayload(
        modelID: WhisperRecognitionModelID,
        relativePath: String
    ) -> Data {
        Data("taption-model-storage-fixture:\(modelID.rawValue):\(relativePath)".utf8)
    }

    /// Returns true only when every required artifact contains this fixture's
    /// exact deterministic payload. A structurally complete real or corrupt
    /// model is never classified as a fixture from a filename alone.
    nonisolated static func isWhisperModelStorageFixtureModel(
        for modelID: WhisperRecognitionModelID,
        at modelURL: URL,
        fileManager: FileManager
    ) -> Bool {
        completeWhisperMenuModelArtifactRelativePaths.allSatisfy { relativePath in
            let artifactURL = whisperMenuModelArtifactURL(
                modelURL: modelURL,
                relativePath: relativePath
            )
            guard fileManager.fileExists(atPath: artifactURL.path),
                  let data = try? Data(contentsOf: artifactURL) else {
                return false
            }
            return data == whisperModelStorageFixtureArtifactPayload(
                modelID: modelID,
                relativePath: relativePath
            )
        }
    }

    /// Writes a tiny fake-but-structurally-complete model directory that
    /// `isCompleteWhisperMenuModelDirectory` accepts. Never touches an
    /// existing complete (possibly real) install.
    nonisolated static func writeWhisperModelStorageFixtureModel(
        for modelID: WhisperRecognitionModelID,
        at modelURL: URL,
        fileManager: FileManager
    ) throws -> Bool {
        guard !isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) else {
            return false
        }
        for relativePath in completeWhisperMenuModelArtifactRelativePaths {
            let artifactURL = whisperMenuModelArtifactURL(modelURL: modelURL, relativePath: relativePath)
            try fileManager.createDirectory(
                at: artifactURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try whisperModelStorageFixtureArtifactPayload(
                modelID: modelID,
                relativePath: relativePath
            ).write(to: artifactURL, options: [.atomic])
        }
        return true
    }

    /// Env-gated (XCUITest/beta) fixture application: fabricates the two
    /// model directories, hydrates them through the normal restore path,
    /// pins selection to Large V3 Turbo, and logs `model_storage_forced_fixture`
    /// (mirrors `nle_multiclip_forced_fixture`).
    func applyForcedModelStorageFixtureIfNeeded(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default
    ) {
        guard Self.whisperModelStorageFixtureIsRequested(environment: environment),
              !didForceModelStorageFixture else {
            return
        }
        didForceModelStorageFixture = true

        var fabricatedModelIDs: [WhisperRecognitionModelID] = []
        var preexistingModelIDs: [WhisperRecognitionModelID] = []
        do {
            for modelID in Self.whisperModelStorageFixtureModelIDs {
                let modelURL = Self.whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
                if try Self.writeWhisperModelStorageFixtureModel(
                    for: modelID,
                    at: modelURL,
                    fileManager: fileManager
                ) {
                    fabricatedModelIDs.append(modelID)
                } else {
                    preexistingModelIDs.append(modelID)
                }
            }
        } catch {
            logAutomation(
                "model_storage_forced_fixture",
                fields: [
                    "source": .string("debug_env"),
                    "status": .string("failed"),
                    "error": .string(String(describing: error))
                ]
            )
            return
        }

        hydrateWhisperMenuInstalledModelsFromDisk(
            reason: "model_storage_forced_fixture",
            fileManager: fileManager
        )
        if whisperRecognitionMenuState.selectedModelID != Self.whisperModelStorageFixtureSelectedModelID {
            // Direct state update (not selectWhisperRecognitionModel) so the
            // fixture never prewarms the fake model artifacts.
            selectWhisperMenuModelForModelStorageFixture(Self.whisperModelStorageFixtureSelectedModelID)
        }

        let summary = whisperModelStorageSummary
        logAutomation(
            "model_storage_forced_fixture",
            fields: [
                "source": .string("debug_env"),
                "status": .string(summary.installedModelCount >= 2 && summary.unusedModelIDs.count >= 1 ? "ok" : "unexpected_state"),
                "fabricated_model_ids": .string(fabricatedModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "preexisting_model_ids": .string(preexistingModelIDs.map(\.rawValue).sorted().joined(separator: ",")),
                "installed_model_count": .int(summary.installedModelCount),
                "total_installed_byte_count": .int(summary.totalInstalledByteCount),
                "unused_model_count": .int(summary.unusedModelIDs.count),
                "unused_model_ids": .string(summary.unusedModelIDs.map(\.rawValue).joined(separator: ",")),
                "selected_model_id": .string(whisperRecognitionMenuState.selectedModelID.rawValue)
            ]
        )
    }
}
