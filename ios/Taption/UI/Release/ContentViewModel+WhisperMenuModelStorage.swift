import Foundation
import TaptionFileSupportKit

extension ContentViewModel {
    nonisolated struct WhisperMenuRestoredModels: Sendable {
        var installedModelIDs: Set<WhisperRecognitionModelID> = []
        var modelURLsByID: [WhisperRecognitionModelID: URL] = [:]
        var installInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo] = [:]
        var migratedModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumVerifiedModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumMismatchModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumMismatchRepairedModelIDs: Set<WhisperRecognitionModelID> = []
        var checksumUnreadableModelIDs: Set<WhisperRecognitionModelID> = []
        var partialRepairedModelIDs: Set<WhisperRecognitionModelID> = []
        var partialRepairFailedModelIDs: Set<WhisperRecognitionModelID> = []
    }

    nonisolated static let whisperMenuModelInstallInfoFilename = "taption-model-install.json"
    nonisolated static let completeWhisperMenuModelArtifactRelativePaths = [
        "AudioEncoder.mlmodelc/coremldata.bin",
        "AudioEncoder.mlmodelc/metadata.json",
        "AudioEncoder.mlmodelc/model.mil",
        "AudioEncoder.mlmodelc/weights/weight.bin",
        "MelSpectrogram.mlmodelc/coremldata.bin",
        "MelSpectrogram.mlmodelc/metadata.json",
        "MelSpectrogram.mlmodelc/model.mil",
        "MelSpectrogram.mlmodelc/weights/weight.bin",
        "TextDecoder.mlmodelc/coremldata.bin",
        "TextDecoder.mlmodelc/metadata.json",
        "TextDecoder.mlmodelc/model.mil",
        "TextDecoder.mlmodelc/weights/weight.bin",
        "config.json",
        "generation_config.json"
    ]

    nonisolated static func whisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        TaptionFileSystemRootLocator.url(
            for: .applicationSupportThenTemporary,
            appendingPathComponents: ["WhisperModels", "Menu"],
            fileManager: fileManager
        )
    }

    nonisolated static func legacyWhisperMenuModelBaseURL(fileManager: FileManager) -> URL {
        TaptionFileSystemRootLocator.url(
            for: .documentsThenApplicationSupportThenTemporary,
            appendingPathComponents: ["WhisperModels", "Menu"],
            fileManager: fileManager
        )
    }

    nonisolated static func whisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDirectoryURL(
            for: modelID,
            baseURL: whisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated static func legacyWhisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDirectoryURL(
            for: modelID,
            baseURL: legacyWhisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated static func whisperMenuModelDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        baseURL: URL
    ) -> URL {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let folderName = descriptor?.runtimeVariant ?? modelID.rawValue
        guard let descriptor else {
            return baseURL.appendingPathComponent(folderName, isDirectory: true)
        }
        let repositoryBaseURL = whisperMenuModelRepositoryBaseURL(for: descriptor, baseURL: baseURL)
        return repositoryBaseURL.appendingPathComponent(folderName, isDirectory: true)
    }

    nonisolated static func whisperMenuModelDownloadCacheDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDownloadCacheDirectoryURL(
            for: modelID,
            baseURL: whisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated static func legacyWhisperMenuModelDownloadCacheDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> URL {
        whisperMenuModelDownloadCacheDirectoryURL(
            for: modelID,
            baseURL: legacyWhisperMenuModelBaseURL(fileManager: fileManager)
        )
    }

    nonisolated static func whisperMenuModelDownloadCacheDirectoryURL(
        for modelID: WhisperRecognitionModelID,
        baseURL: URL
    ) -> URL {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let folderName = descriptor?.runtimeVariant ?? modelID.rawValue
        let repositoryBaseURL: URL
        if let descriptor {
            repositoryBaseURL = whisperMenuModelRepositoryBaseURL(for: descriptor, baseURL: baseURL)
        } else {
            repositoryBaseURL = baseURL.appendingPathComponent("models", isDirectory: true)
        }
        return repositoryBaseURL
            .appendingPathComponent(".cache", isDirectory: true)
            .appendingPathComponent("huggingface", isDirectory: true)
            .appendingPathComponent("download", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
    }

    /// KPD-241: slack kept free beyond the artifact itself so the install can
    /// land the last file, write the sidecar and let CoreML stage its compiled
    /// cache.
    nonisolated static let whisperMenuModelDownloadFreeSpaceHeadroomBytes: Int64 = 256 * 1024 * 1024

    nonisolated struct WhisperMenuModelDownloadSpaceShortfall: Equatable, Sendable {
        let requiredByteCount: Int64
        let availableByteCount: Int64
    }

    /// KPD-241: Medium is 1.53 GB — 3.1x Small. The runtime used to start it
    /// blind, so a device that could never hold it reported a generic
    /// "download failed" after a long transfer. Returns the shortfall when the
    /// download cannot fit, and `nil` when it may proceed (including when the
    /// volume sample or the artifact size is unknown — never fail closed on a
    /// missing measurement).
    nonisolated static func whisperMenuModelDownloadSpaceShortfall(
        for modelID: WhisperRecognitionModelID,
        availableByteCount: Int64?
    ) -> WhisperMenuModelDownloadSpaceShortfall? {
        guard let expectedByteCount = WhisperRecognitionModelCatalog
            .descriptor(for: modelID)?.expectedByteCount,
            expectedByteCount > 0,
            let availableByteCount else {
            return nil
        }
        let requiredByteCount = Int64(expectedByteCount)
            + whisperMenuModelDownloadFreeSpaceHeadroomBytes
        guard availableByteCount < requiredByteCount else { return nil }
        return WhisperMenuModelDownloadSpaceShortfall(
            requiredByteCount: requiredByteCount,
            availableByteCount: availableByteCount
        )
    }

    /// Free bytes on the volume that owns the model store. `nil` when the
    /// sample is unavailable, which callers must treat as "unknown, proceed"
    /// rather than "full".
    nonisolated static func whisperMenuModelStoreAvailableByteCount(
        fileManager: FileManager = .default
    ) -> Int64? {
        var probeURL = whisperMenuModelBaseURL(fileManager: fileManager).standardizedFileURL
        while !fileManager.fileExists(atPath: probeURL.path), probeURL.pathComponents.count > 1 {
            probeURL = probeURL.deletingLastPathComponent()
        }
        let values = try? probeURL.resourceValues(
            forKeys: [.volumeAvailableCapacityForImportantUsageKey]
        )
        return values?.volumeAvailableCapacityForImportantUsage
    }

    nonisolated static func whisperMenuModelRepositoryBaseURL(
        for descriptor: WhisperRecognitionModelDescriptor,
        baseURL: URL
    ) -> URL {
        descriptor.modelRepository
            .split(separator: "/")
            .reduce(
                baseURL.appendingPathComponent("models", isDirectory: true)
            ) { partialURL, component in
                partialURL.appendingPathComponent(String(component), isDirectory: true)
            }
    }

    /// DEX-204: the Whisper download-cache reclaim is only safe when NO model
    /// download is in flight — mid-download the `.cache` staging tree IS the
    /// active download's working set, so deleting it would corrupt the install.
    nonisolated static func isModelDownloadCacheReclaimSafe(
        downloadTaskActive: Bool,
        phaseDownloading: Bool
    ) -> Bool {
        !(downloadTaskActive || phaseDownloading)
    }

    /// Sum of allocated sizes of every regular file under `url` (best effort).
    nonisolated static func directoryAllocatedSize(
        at url: URL,
        fileManager: FileManager = .default
    ) -> Int64 {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [
                .totalFileAllocatedSizeKey,
                .isRegularFileKey
            ],
            options: []
        ) else { return 0 }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: [
                .totalFileAllocatedSizeKey,
                .isRegularFileKey
            ])
            if values?.isRegularFile == true,
               let size = values?.totalFileAllocatedSize {
                total += Int64(size)
            }
        }
        return total
    }

    nonisolated static func isCompleteWhisperMenuModelDirectory(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool {
        guard fileManager.fileExists(atPath: modelURL.path) else { return false }
        return completeWhisperMenuModelArtifactRelativePaths.allSatisfy { relativePath in
            let artifactURL = whisperMenuModelArtifactURL(modelURL: modelURL, relativePath: relativePath)
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: artifactURL.path, isDirectory: &isDirectory) else {
                return false
            }
            return !isDirectory.boolValue
        }
    }

    nonisolated static func whisperMenuModelArtifactURL(
        modelURL: URL,
        relativePath: String
    ) -> URL {
        relativePath.split(separator: "/").reduce(modelURL) { partialURL, component in
            partialURL.appendingPathComponent(String(component), isDirectory: false)
        }
    }

    nonisolated static func verifiedWhisperMenuModelInstallInfo(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        fileManager: FileManager
    ) -> WhisperRecognitionModelInstallInfo? {
        guard isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager),
              let actualChecksum = try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
              )
        else {
            return nil
        }
        guard whisperMenuModelMatchesPinnedManifest(
            modelID: modelID,
            modelURL: modelURL,
            checksum: actualChecksum
        ) else {
            return nil
        }
        let savedInstallInfo = readWhisperMenuModelInstallInfo(modelURL: modelURL)
        let installInfo = whisperMenuModelInstallInfo(
            for: modelID,
            modelURL: modelURL,
            checksum: actualChecksum,
            installedVersion: savedInstallInfo?.installedVersion,
            installedAtISO8601: savedInstallInfo?.installedAtISO8601
        )
        if savedInstallInfo != installInfo {
            writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: fileManager)
        }
        return installInfo
    }

    /// True for a model without a pinned manifest, and for a pinned model whose
    /// directory digest and byte count equal it. `restoredWhisperMenuModels`
    /// applies the same rule inline.
    nonisolated static func whisperMenuModelMatchesPinnedManifest(
        modelID: WhisperRecognitionModelID,
        modelURL: URL,
        checksum: String
    ) -> Bool {
        guard let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID),
              descriptor.hasPinnedArtifactManifest else {
            return true
        }
        let byteCount = (try? WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
        )) ?? -1
        return descriptor.pinnedArtifactMatches(checksum: checksum, byteCount: byteCount)
    }

    nonisolated static func restoredWhisperMenuModels(fileManager: FileManager) -> WhisperMenuRestoredModels {
        var restored = WhisperMenuRestoredModels()
        for descriptor in WhisperRecognitionModelCatalog.descriptors {
            let migrationResult = migrateLegacyWhisperMenuModelIfNeeded(
                for: descriptor.id,
                fileManager: fileManager
            )
            let modelURL = migrationResult.modelURL
            guard isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) else {
                switch repairIncompleteWhisperMenuModelDirectoryIfPresent(modelURL, fileManager: fileManager) {
                case .some(true):
                    restored.partialRepairedModelIDs.insert(descriptor.id)
                case .some(false):
                    restored.partialRepairFailedModelIDs.insert(descriptor.id)
                case nil:
                    break
                }
                continue
            }
            guard let actualChecksum = try? WhisperRecognitionModelChecksum.digest(
                for: modelURL,
                excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
            ) else {
                restored.checksumUnreadableModelIDs.insert(descriptor.id)
                continue
            }
            let savedInstallInfo = readWhisperMenuModelInstallInfo(modelURL: modelURL)
            if let savedChecksum = savedInstallInfo?.checksum,
               !savedChecksum.isEmpty,
               savedChecksum != actualChecksum {
                restored.checksumMismatchModelIDs.insert(descriptor.id)
                restored.checksumMismatchRepairedModelIDs.insert(descriptor.id)
            }
            // A pinned artifact must match its manifest on restore; a drifted
            // model directory is not installed and its install info is not
            // rewritten to the drifted digest.
            if descriptor.hasPinnedArtifactManifest {
                let actualByteCount = (try? WhisperRecognitionModelChecksum.byteCount(
                    for: modelURL,
                    excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
                )) ?? -1
                guard descriptor.pinnedArtifactMatches(checksum: actualChecksum, byteCount: actualByteCount) else {
                    restored.checksumMismatchModelIDs.insert(descriptor.id)
                    restored.checksumMismatchRepairedModelIDs.remove(descriptor.id)
                    continue
                }
            }
            let installInfo = whisperMenuModelInstallInfo(
                for: descriptor.id,
                modelURL: modelURL,
                checksum: actualChecksum,
                installedVersion: savedInstallInfo?.installedVersion,
                installedAtISO8601: savedInstallInfo?.installedAtISO8601
            )
            if savedInstallInfo != installInfo {
                writeWhisperMenuModelInstallInfo(installInfo, modelURL: modelURL, fileManager: fileManager)
            }
            restored.installedModelIDs.insert(descriptor.id)
            restored.modelURLsByID[descriptor.id] = modelURL
            restored.installInfosByID[descriptor.id] = installInfo
            restored.checksumVerifiedModelIDs.insert(descriptor.id)
            if migrationResult.migratedFromLegacy {
                restored.migratedModelIDs.insert(descriptor.id)
            }
        }
        return restored
    }

    nonisolated static func repairIncompleteWhisperMenuModelDirectoryIfPresent(
        _ modelURL: URL,
        fileManager: FileManager
    ) -> Bool? {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: modelURL.path, isDirectory: &isDirectory) else {
            return nil
        }
        guard isDirectory.boolValue else {
            return nil
        }
        do {
            try fileManager.removeItem(at: modelURL)
            return true
        } catch {
            return false
        }
    }

    nonisolated static func migrateLegacyWhisperMenuModelIfNeeded(
        for modelID: WhisperRecognitionModelID,
        fileManager: FileManager
    ) -> (modelURL: URL, migratedFromLegacy: Bool) {
        let modelURL = whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        if isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) {
            markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
            return (modelURL, false)
        }

        let restoreCandidates = [
            whisperMenuModelDownloadCacheDirectoryURL(for: modelID, fileManager: fileManager),
            legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager),
            legacyWhisperMenuModelDownloadCacheDirectoryURL(for: modelID, fileManager: fileManager)
        ].map(\.standardizedFileURL)

        for restoreCandidate in restoreCandidates
        where isCompleteWhisperMenuModelDirectory(restoreCandidate, fileManager: fileManager) {
            do {
                try fileManager.createDirectory(
                    at: modelURL.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                if fileManager.fileExists(atPath: modelURL.path) {
                    let archive = whisperMenuModelBaseURL(fileManager: fileManager)
                        .appendingPathComponent(".legacy-conflicts/" + UUID().uuidString, isDirectory: true)
                    try fileManager.createDirectory(at: archive, withIntermediateDirectories: true)
                    try fileManager.moveItem(at: modelURL, to: archive.appendingPathComponent(modelURL.lastPathComponent))
                }
                try fileManager.moveItem(at: restoreCandidate, to: modelURL)
                markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
                return (modelURL, true)
            } catch {
                if !isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) {
                    try? fileManager.copyItem(at: restoreCandidate, to: modelURL)
                }
                if isCompleteWhisperMenuModelDirectory(modelURL, fileManager: fileManager) {
                    markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
                    return (modelURL, true)
                }
                return (restoreCandidate, false)
            }
        }

        return (modelURL, false)
    }

    nonisolated static func whisperMenuModelInstallInfo(
        for modelID: WhisperRecognitionModelID,
        modelURL: URL,
        checksum: String,
        installedVersion: String? = nil,
        installedAtISO8601: String? = nil
    ) -> WhisperRecognitionModelInstallInfo {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        let availableVersion = descriptor?.availableVersion ?? ""
        let installedByteCount = try? WhisperRecognitionModelChecksum.byteCount(
            for: modelURL,
            excludingRelativePaths: [whisperMenuModelInstallInfoFilename]
        )
        return WhisperRecognitionModelInstallInfo(
            modelID: modelID,
            runtimeVariant: descriptor?.runtimeVariant ?? modelID.rawValue,
            modelRepository: descriptor?.modelRepository ?? "",
            installedVersion: installedVersion ?? availableVersion,
            availableVersion: availableVersion,
            checksum: checksum,
            checksumAlgorithm: WhisperRecognitionModelChecksum.algorithm,
            checksumSource: WhisperRecognitionModelChecksumSource.artifactDigest,
            installedByteCount: installedByteCount.flatMap { $0 > 0 ? $0 : nil },
            installedAtISO8601: installedAtISO8601 ?? ISO8601DateFormatter().string(from: Date()),
            localPathTail: modelURL.lastPathComponent,
            localPathCategory: WhisperRecognitionModelLocalPathCategory.category(for: modelURL)
        )
    }

    nonisolated static func readWhisperMenuModelInstallInfo(
        modelURL: URL
    ) -> WhisperRecognitionModelInstallInfo? {
        let infoURL = modelURL.appendingPathComponent(whisperMenuModelInstallInfoFilename, isDirectory: false)
        guard let data = try? Data(contentsOf: infoURL) else { return nil }
        return try? JSONDecoder().decode(WhisperRecognitionModelInstallInfo.self, from: data)
    }

    nonisolated static func writeWhisperMenuModelInstallInfo(
        _ installInfo: WhisperRecognitionModelInstallInfo,
        modelURL: URL,
        fileManager: FileManager
    ) {
        let infoURL = modelURL.appendingPathComponent(whisperMenuModelInstallInfoFilename, isDirectory: false)
        guard let data = try? JSONEncoder().encode(installInfo) else {
            logWhisperMenuStorageFailure(
                operation: "encode_install_info",
                url: infoURL,
                reason: "json_encode_failed"
            )
            return
        }
        try? fileManager.createDirectory(at: modelURL, withIntermediateDirectories: true)
        markWhisperMenuStorageUserVisible(at: modelURL.deletingLastPathComponent())
        do {
            try data.write(to: infoURL, options: [.atomic])
        } catch {
            // The write used to be `try?`, so a model whose metadata never
            // landed on disk looked identical to an installed one until the
            // model was gone on the next launch. The write still fails the same
            // way; the difference is that the failure now reaches the
            // diagnostics log included in bug reports.
            logWhisperMenuStorageFailure(
                operation: "write_install_info",
                url: infoURL,
                reason: error.localizedDescription
            )
        }
    }

    private nonisolated static func logWhisperMenuStorageFailure(
        operation: String,
        url: URL,
        reason: String
    ) {
        AutomationLogger.shared.log(
            "whisper_menu_model_storage_failed",
            fields: [
                "status": .string("error"),
                "operation": .string(operation),
                "path": .string(AutomationLogger.pathTail(url)),
                "reason": .string(reason)
            ]
        )
    }

    nonisolated static func markWhisperMenuStorageUserVisible(at directoryURL: URL) {
        var url = directoryURL
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? url.setResourceValues(resourceValues)
    }

    static func whisperMenuModelDeleteCandidateURLs(
        for modelID: WhisperRecognitionModelID,
        recordedURL: URL?,
        fileManager: FileManager
    ) -> [URL] {
        let baseURLs = whisperMenuModelDeleteBaseURLs(fileManager: fileManager)
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        var candidates = [
            recordedURL,
            whisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager),
            legacyWhisperMenuModelDirectoryURL(for: modelID, fileManager: fileManager)
        ].compactMap { $0?.standardizedFileURL }
        for baseURL in baseURLs {
            candidates.append(baseURL.appendingPathComponent(modelID.rawValue, isDirectory: true))
            if let descriptor {
                let repositoryBaseURL = descriptor.modelRepository
                    .split(separator: "/")
                    .reduce(baseURL.appendingPathComponent("models", isDirectory: true)) { partialURL, component in
                        partialURL.appendingPathComponent(String(component), isDirectory: true)
                    }
                candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant, isDirectory: true))
                candidates.append(baseURL.appendingPathComponent(descriptor.displayName, isDirectory: true))
                candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant.replacingOccurrences(of: "_", with: "-"), isDirectory: true))
                candidates.append(baseURL.appendingPathComponent(descriptor.runtimeVariant.replacingOccurrences(of: "-", with: "_"), isDirectory: true))
                candidates.append(repositoryBaseURL.appendingPathComponent(descriptor.runtimeVariant, isDirectory: true))
                candidates.append(
                    repositoryBaseURL
                        .appendingPathComponent(".cache", isDirectory: true)
                        .appendingPathComponent("huggingface", isDirectory: true)
                        .appendingPathComponent("download", isDirectory: true)
                        .appendingPathComponent(descriptor.runtimeVariant, isDirectory: true)
                )
            }
        }

        let deletionTokens = whisperMenuModelDeletionTokens(for: modelID)
        for baseURL in baseURLs {
            if let children = try? fileManager.contentsOfDirectory(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: []
            ) {
                for child in children where whisperMenuModelDeleteCandidateMatches(child, tokens: deletionTokens) {
                    candidates.append(child.standardizedFileURL)
                }
            }
            candidates.append(contentsOf: whisperMenuRecursiveDeleteCandidateURLs(
                under: baseURL,
                tokens: deletionTokens,
                fileManager: fileManager
            ))
        }

        var seen: Set<String> = []
        let uniqueCandidates = candidates.filter { candidate in
            guard !baseURLs.contains(where: { $0.path == candidate.path }),
                  !seen.contains(candidate.path) else {
                return false
            }
            seen.insert(candidate.path)
            return true
        }
        return uniqueCandidates.sorted { lhs, rhs in
            let lhsDepth = lhs.pathComponents.count
            let rhsDepth = rhs.pathComponents.count
            if lhsDepth == rhsDepth {
                return lhs.path > rhs.path
            }
            return lhsDepth > rhsDepth
        }
    }

    static func whisperMenuModelDeleteBaseURLs(fileManager: FileManager) -> [URL] {
        var seen: Set<String> = []
        return [
            whisperMenuModelBaseURL(fileManager: fileManager),
            legacyWhisperMenuModelBaseURL(fileManager: fileManager)
        ]
        .map(\.standardizedFileURL)
        .filter { url in
            guard !seen.contains(url.path) else { return false }
            seen.insert(url.path)
            return true
        }
    }

    static func pruneEmptyWhisperMenuParentDirectories(
        startingAt directories: [URL],
        baseURLs: [URL],
        fileManager: FileManager
    ) -> Int {
        let basePaths = Set(baseURLs.map(\.path))
        var prunedPaths: Set<String> = []
        var prunedCount = 0
        for directory in directories {
            var currentURL = directory.standardizedFileURL
            while baseURLs.contains(where: { currentURL.path.hasPrefix($0.path + "/") }),
                  !basePaths.contains(currentURL.path),
                  !prunedPaths.contains(currentURL.path) {
                guard let children = try? fileManager.contentsOfDirectory(
                    at: currentURL,
                    includingPropertiesForKeys: nil,
                    options: []
                ), children.isEmpty else {
                    break
                }
                do {
                    try fileManager.removeItem(at: currentURL)
                    prunedPaths.insert(currentURL.path)
                    prunedCount += 1
                    currentURL = currentURL.deletingLastPathComponent().standardizedFileURL
                } catch {
                    break
                }
            }
        }
        return prunedCount
    }

    static func whisperMenuRecursiveDeleteCandidateURLs(
        under baseURL: URL,
        tokens: Set<String>,
        fileManager: FileManager,
        maxDepth: Int = 8
    ) -> [URL] {
        guard maxDepth > 0,
              fileManager.fileExists(atPath: baseURL.path),
              let enumerator = fileManager.enumerator(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsPackageDescendants]
              ) else {
            return []
        }
        var matches: [URL] = []
        for case let url as URL in enumerator {
            let relativePath = url.standardizedFileURL.path.replacingOccurrences(
                of: baseURL.standardizedFileURL.path + "/",
                with: ""
            )
            let depth = relativePath.split(separator: "/").count
            if whisperMenuModelDeleteCandidateMatches(url, tokens: tokens)
                || whisperMenuModelDeleteCandidateMatchesPath(url, tokens: tokens) {
                matches.append(url.standardizedFileURL)
            }
            if depth > maxDepth {
                enumerator.skipDescendants()
                continue
            }
        }
        return matches
    }

    static func whisperMenuModelDeletionTokens(for modelID: WhisperRecognitionModelID) -> Set<String> {
        // STTUNI1213: only a WhisperKit model owns folders this path may
        // delete. Cohere files belong to `CohereTranscribeModelInstaller`.
        guard modelID.usesWhisperKitModelFolder else { return [] }
        var rawTokens = [modelID.rawValue]
        if let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID) {
            rawTokens.append(descriptor.runtimeVariant)
            rawTokens.append(descriptor.displayName)
        }
        switch modelID {
        case .appleSpeechTranscriber:
            break
        case .smallMultilingual:
            rawTokens.append("small")
        case .mediumMultilingual:
            rawTokens.append("medium")
        case .largeMultilingual:
            // No bare "large": it is a substring of the Turbo variant folder
            // (`openai_whisper-large-v3-…_turbo_…`), so deleting Large would
            // also delete the installed STT2 Turbo model. The exact variant,
            // raw ID and display name above identify Large.
            break
        case .largeV3TurboSTT2:
            rawTokens.append("turbo")
            rawTokens.append("stt2")
        case .cohereTranscribe2Nano, .cohereTranscribe2, .deepgram, .elevenLabsScribe, .cartesiaInk:
            return []
        }
        return Set(rawTokens.map(whisperMenuModelDeletionToken).filter { $0.count >= 5 })
    }

    static func whisperMenuModelDeleteCandidateMatches(_ url: URL, tokens: Set<String>) -> Bool {
        let candidate = whisperMenuModelDeletionToken(url.lastPathComponent)
        guard !candidate.isEmpty else { return false }
        return tokens.contains { token in
            candidate.contains(token) || token.contains(candidate)
        }
    }

    static func whisperMenuModelDeleteCandidateMatchesPath(_ url: URL, tokens: Set<String>) -> Bool {
        let candidate = whisperMenuModelDeletionToken(url.path)
        guard !candidate.isEmpty else { return false }
        return tokens.contains { token in
            candidate.contains(token)
        }
    }

    static func whisperMenuModelDeletionToken(_ value: String) -> String {
        value
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }
}
