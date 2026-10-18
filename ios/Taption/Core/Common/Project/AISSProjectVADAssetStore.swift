import Foundation

/// Persists the combined waveform+VAD analysis (`TPWVAD01` binary) as a project
/// asset so reopening the project skips the full VAD re-analysis.
///
/// Layout inside the app-private working set (`FinalierProjectPaths.workingDirectory`,
/// published as blobs of the next `.finalier` generation):
/// - `waveform-vad.tpwvad` — gzip-compressed exported disk-cache entry. After
///   expansion the payload remains self-validating (magic + schema + embedded
///   key); restore also accepts the legacy uncompressed payload.
/// - `waveform-vad.key` — the exact resolved cache key the entry was stored
///   under. The key encodes detector, sensitivity settings, noise-suppression
///   state, and duration, so restoring seeds the cache under that same key: if
///   the user's VAD settings changed since the save, the live resolved key no
///   longer matches and the loader correctly falls through to a fresh analysis.
nonisolated enum AISSProjectVADAssetStore {
    private static let accessLock = NSRecursiveLock()
    static let assetFilename = "waveform-vad.tpwvad"
    static let keySidecarFilename = "waveform-vad.key"
    static let maximumExpandedPayloadByteCount: Int64 = 64 * 1024 * 1024
    static let maximumCompressedPayloadByteCount: Int64 = 96 * 1024 * 1024

    static func assetURL(projectURL: URL) -> URL {
        FinalierProjectPaths.workingDirectory(for: projectURL)
            .appendingPathComponent(assetFilename)
    }

    static func keySidecarURL(projectURL: URL) -> URL {
        FinalierProjectPaths.workingDirectory(for: projectURL)
            .appendingPathComponent(keySidecarFilename)
    }

    /// Exports the current cache entry for `resolvedCacheKey` into the project
    /// assets directory. No-op (false) when the cache has no valid entry —
    /// e.g. VAD has not run for this source yet.
    @discardableResult
    static func saveAsset(resolvedCacheKey: String, projectURL: URL) -> Bool {
        guard !resolvedCacheKey.isEmpty else { return false }
        let assetURL = assetURL(projectURL: projectURL)
        let keyURL = keySidecarURL(projectURL: projectURL)
        let directory = assetURL.deletingLastPathComponent()
        let token = UUID().uuidString
        let rawTempURL = directory.appendingPathComponent("\(assetFilename).raw.tmp-\(token)")
        let assetTempURL = directory.appendingPathComponent("\(assetFilename).tmp-\(token)")
        let verifyTempURL = directory.appendingPathComponent("\(assetFilename).verify.tmp-\(token)")
        let keyTempURL = directory.appendingPathComponent("\(keySidecarFilename).tmp-\(token)")
        let assetBackupURL = directory.appendingPathComponent("\(assetFilename).backup-\(token)")
        let keyBackupURL = directory.appendingPathComponent("\(keySidecarFilename).backup-\(token)")
        let fileManager = FileManager.default
        defer {
            for url in [
                rawTempURL,
                assetTempURL,
                verifyTempURL,
                keyTempURL,
                assetBackupURL,
                keyBackupURL
            ] {
                try? fileManager.removeItem(at: url)
            }
        }
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            guard WaveformSpeechRegionCombinedDiskCache.exportFile(
                for: resolvedCacheKey,
                to: rawTempURL
            ) else {
                return false
            }
            try TaptionGzip.compressFile(
                at: rawTempURL,
                to: assetTempURL,
                maximumInputByteCount: maximumExpandedPayloadByteCount
            )
            // Verify the staged gzip through the bounded CRC/ISIZE path before
            // either live file is replaced.
            try TaptionGzip.decompressFile(
                at: assetTempURL,
                to: verifyTempURL,
                maximumCompressedByteCount: maximumCompressedPayloadByteCount,
                maximumOutputByteCount: maximumExpandedPayloadByteCount
            )
            try Data(resolvedCacheKey.utf8).write(to: keyTempURL)
            accessLock.lock()
            defer { accessLock.unlock() }
            let hadAsset = fileManager.fileExists(atPath: assetURL.path)
            let hadKey = fileManager.fileExists(atPath: keyURL.path)
            if hadAsset {
                try fileManager.copyItem(at: assetURL, to: assetBackupURL)
            }
            if hadKey {
                try fileManager.copyItem(at: keyURL, to: keyBackupURL)
            }
            do {
                try atomicallyReplace(at: assetURL, with: assetTempURL, fileManager: fileManager)
                try atomicallyReplace(at: keyURL, with: keyTempURL, fileManager: fileManager)
            } catch {
                try? fileManager.removeItem(at: assetURL)
                try? fileManager.removeItem(at: keyURL)
                if hadAsset {
                    try? fileManager.moveItem(at: assetBackupURL, to: assetURL)
                }
                if hadKey {
                    try? fileManager.moveItem(at: keyBackupURL, to: keyURL)
                }
                return false
            }
            return true
        } catch {
            return false
        }
    }

    /// Seeds the VAD disk cache from the project asset (if present) so the
    /// next combined waveform/VAD load is a cache hit. Safe to call on every
    /// project open: missing asset, already-cached key, or a corrupt file all
    /// degrade to the normal fresh-analysis path.
    @discardableResult
    static func restoreAsset(projectURL: URL) -> Bool {
        accessLock.lock()
        defer { accessLock.unlock() }
        let sidecarURL = keySidecarURL(projectURL: projectURL)
        guard let keyData = try? Data(contentsOf: sidecarURL),
              let key = String(data: keyData, encoding: .utf8),
              !key.isEmpty else {
            return false
        }
        let assetURL = assetURL(projectURL: projectURL)
        guard AISSProjectCacheCompression.isGzipFile(assetURL) else {
            // Backward-compatible read of generation-1 project caches.
            let restored = WaveformSpeechRegionCombinedDiskCache.importFileIfAbsent(
                from: assetURL,
                for: key
            )
            if restored {
                _ = saveAsset(resolvedCacheKey: key, projectURL: projectURL)
            }
            return restored
        }
        let fileManager = FileManager.default
        let restoreRoot = fileManager.temporaryDirectory
            .appendingPathComponent("TaptionProjectCacheRestore", isDirectory: true)
        let rawURL = restoreRoot
            .appendingPathComponent("waveform-vad-\(UUID().uuidString).tpwvad")
        defer { try? fileManager.removeItem(at: rawURL) }
        do {
            try fileManager.createDirectory(at: restoreRoot, withIntermediateDirectories: true)
            try TaptionGzip.decompressFile(
                at: assetURL,
                to: rawURL,
                maximumCompressedByteCount: maximumCompressedPayloadByteCount,
                maximumOutputByteCount: maximumExpandedPayloadByteCount
            )
            return WaveformSpeechRegionCombinedDiskCache.importFileIfAbsent(
                from: rawURL,
                for: key
            )
        } catch {
            return false
        }
    }

    private static func atomicallyReplace(
        at destinationURL: URL,
        with stagedURL: URL,
        fileManager: FileManager
    ) throws {
        if fileManager.fileExists(atPath: destinationURL.path) {
            _ = try fileManager.replaceItemAt(destinationURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: destinationURL)
        }
    }
}
