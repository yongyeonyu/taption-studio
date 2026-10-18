import Foundation

/// Documents is a public interface. Only user documents belong there; model
/// state and reference assets belong in Application Support, outside Files.
nonisolated enum TaptionFileStorageLayout {
    private static let migrationLock = NSLock()

    /// User-authored avatar sheets (`Talking`/`Expression`/`Templates`). App-internal
    /// data, so it lives outside Files; it stays in backup because users author it.
    static let avatarsDirectoryName = "Avatars"
    /// Hugging Face Hub download base (WhisperKit tokenizer snapshots). Rebuildable
    /// model cache: excluded from backup. The name is fixed by the Hub client layout.
    static let huggingFaceDirectoryName = "huggingface"
    private static let privateDirectoryNames = [avatarsDirectoryName, huggingFaceDirectoryName]

    static func applicationSupportRootURL(fileManager: FileManager = .default) -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
    }

    /// Owner of the avatar sheet root for every path composer; nothing else may
    /// derive it from Documents.
    static func avatarsRootURL(fileManager: FileManager = .default) -> URL {
        applicationSupportRootURL(fileManager: fileManager)
            .appendingPathComponent(avatarsDirectoryName, isDirectory: true)
    }

    /// Owner of the Hub download base; `SpeechRuntimeDecoder` resolves the same
    /// location for WhisperKit so moved tokenizer snapshots stay valid offline.
    static func huggingFaceRootURL(fileManager: FileManager = .default) -> URL {
        applicationSupportRootURL(fileManager: fileManager)
            .appendingPathComponent(huggingFaceDirectoryName, isDirectory: true)
    }

    static func prepare(fileManager: FileManager = .default) throws -> Int {
        migrationLock.lock()
        defer { migrationLock.unlock() }
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
        let support = applicationSupportRootURL(fileManager: fileManager)
        for root in [documents, support] {
            for name in ["WhisperModels", "SpeakerDiarizationModels"] + privateDirectoryNames {
                let url = root.appendingPathComponent(name)
                if (try? fileManager.destinationOfSymbolicLink(atPath: url.path)) != nil {
                    throw CocoaError(.fileReadNoPermission)
                }
            }
        }
        // Repair an incomplete current model from a complete legacy install
        // before moving the remaining directory scaffolding. The existing
        // model owner retains structural admission and rollback decisions.
        for descriptor in WhisperRecognitionModelCatalog.descriptors {
            let result = ContentViewModel.migrateLegacyWhisperMenuModelIfNeeded(
                for: descriptor.id, fileManager: fileManager)
            let expected = ContentViewModel.whisperMenuModelDirectoryURL(for: descriptor.id, fileManager: fileManager)
            if result.modelURL != expected,
               ContentViewModel.isCompleteWhisperMenuModelDirectory(result.modelURL, fileManager: fileManager) {
                throw CocoaError(.fileWriteNoPermission)
            }
        }
        try restoreLegacyDiarizationModels(documents: documents, support: support, fileManager: fileManager)
        var moved = 0
        for name in ["WhisperModels", "SpeakerDiarizationModels"] {
            let opaqueNames = name == "WhisperModels"
                ? Set(WhisperRecognitionModelCatalog.descriptors.map(\.runtimeVariant)).union([".cache"])
                : Set(SpeakerDiarizationEngineID.allCases.map(\.rawValue))
            let archive = support.appendingPathComponent(name == "WhisperModels"
                ? "WhisperModels/Menu/.legacy-conflicts" : "SpeakerDiarizationModels/.legacy-conflicts")
            moved += try movePreservingExistingItem(
                from: documents.appendingPathComponent(name),
                to: support.appendingPathComponent(name),
                archiveRoot: archive, fileManager: fileManager, opaqueDirectoryNames: opaqueNames)
            var modelRoot = support.appendingPathComponent(name)
            if fileManager.fileExists(atPath: modelRoot.path) {
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try modelRoot.setResourceValues(values)
            }
        }
        moved += try movePrivateDirectoriesOutOfDocuments(documents: documents, support: support, fileManager: fileManager)
        return moved
    }

    /// Owner request 2026-10-19: `Avatars` and `huggingface` are app-internal
    /// data and must not appear in Files. Avatar collisions are archived beside
    /// the image-sheet store's private legacy archive; Hub collisions stay under
    /// the Hub root. Only the Hub cache is excluded from backup.
    private static func movePrivateDirectoriesOutOfDocuments(documents: URL, support: URL, fileManager: FileManager) throws -> Int {
        var moved = 0
        let avatarArchive = support.appendingPathComponent("TaptionAvatarReferences/Legacy/Conflicts")
        moved += try movePreservingExistingItem(
            from: documents.appendingPathComponent(avatarsDirectoryName),
            to: support.appendingPathComponent(avatarsDirectoryName),
            archiveRoot: avatarArchive, fileManager: fileManager)
        let hubRoot = support.appendingPathComponent(huggingFaceDirectoryName)
        moved += try movePreservingExistingItem(
            from: documents.appendingPathComponent(huggingFaceDirectoryName),
            to: hubRoot,
            archiveRoot: hubRoot.appendingPathComponent(".legacy-conflicts"), fileManager: fileManager)
        var hubRootResource = hubRoot
        if fileManager.fileExists(atPath: hubRootResource.path) {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try hubRootResource.setResourceValues(values)
        }
        return moved
    }

    private static func restoreLegacyDiarizationModels(documents: URL, support: URL, fileManager: FileManager) throws {
        for id in SpeakerDiarizationEngineID.allCases {
            guard let manifest = SpeakerDiarizationEngineArtifacts.manifest(for: id) else { continue }
            let source = documents.appendingPathComponent("SpeakerDiarizationModels/\(id.rawValue)")
            let target = support.appendingPathComponent("SpeakerDiarizationModels/\(id.rawValue)")
            guard fileManager.fileExists(atPath: source.path), fileManager.fileExists(atPath: target.path),
                  SpeakerDiarizationEngineArtifactVerifier.verify(manifest: manifest,
                    installedAt: target.appendingPathComponent(manifest.modelSubdirectory), fileManager: fileManager) != .verified,
                  SpeakerDiarizationEngineArtifactVerifier.verify(manifest: manifest,
                    installedAt: source.appendingPathComponent(manifest.modelSubdirectory), fileManager: fileManager) == .verified else { continue }
            let archive = support.appendingPathComponent("SpeakerDiarizationModels/.legacy-conflicts")
            try movePreservingExistingItem(from: target, to: archive.appendingPathComponent(UUID().uuidString).appendingPathComponent(id.rawValue),
                archiveRoot: archive, fileManager: fileManager)
            try movePreservingExistingItem(from: source, to: target, archiveRoot: archive, fileManager: fileManager)
        }
    }

    /// Same-volume moves preserve bytes and avoid duplicating multi-GB models.
    /// A collision is archived privately, never overwritten or discarded. On
    /// failure, unmoved entries remain at their source and a later launch retries.
    @discardableResult
    static func movePreservingExistingItem(
        from source: URL, to destination: URL, archiveRoot: URL,
        fileManager: FileManager = .default,
        opaqueDirectoryNames: Set<String> = []
    ) throws -> Int {
        guard fileManager.fileExists(atPath: source.path) else { return 0 }
        let sourceValues = try source.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard sourceValues.isSymbolicLink != true,
              source.standardizedFileURL == source.resolvingSymlinksInPath().standardizedFileURL,
              destination.standardizedFileURL == destination.resolvingSymlinksInPath().standardizedFileURL,
              archiveRoot.standardizedFileURL == archiveRoot.resolvingSymlinksInPath().standardizedFileURL else {
            throw CocoaError(.fileReadNoPermission)
        }
        guard source.standardizedFileURL != destination.standardizedFileURL,
              !destination.standardizedFileURL.path.hasPrefix(source.standardizedFileURL.path + "/") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        if !fileManager.fileExists(atPath: destination.path) {
            try fileManager.createDirectory(at: destination.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try fileManager.moveItem(at: source, to: destination)
            return 1
        }
        let destinationValues = try destination.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard destinationValues.isSymbolicLink != true else { throw CocoaError(.fileWriteNoPermission) }
        if sourceValues.isDirectory == true && destinationValues.isDirectory == true,
           !opaqueDirectoryNames.contains(source.lastPathComponent) {
            var moved = 0
            for child in try fileManager.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) {
                moved += try movePreservingExistingItem(from: child,
                    to: destination.appendingPathComponent(child.lastPathComponent),
                    archiveRoot: archiveRoot, fileManager: fileManager, opaqueDirectoryNames: opaqueDirectoryNames)
            }
            // Remove only the now-empty old directory.
            try fileManager.removeItem(at: source)
            return moved
        }
        let archive = archiveRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fileManager.createDirectory(at: archive, withIntermediateDirectories: true)
        try fileManager.moveItem(at: source, to: archive.appendingPathComponent(source.lastPathComponent))
        return 1
    }
}
