import AVFoundation
import Foundation

nonisolated enum VoiceScriptSegmentRecordingState: String, Equatable, Sendable {
    case idle
    case recording
    case recorded
}

nonisolated struct VoiceScriptRecordingExportItem: Equatable, Sendable {
    let segmentID: UUID
    let segmentIndex: Int
    let sourceURL: URL
    let outputFileName: String
    let formatRawValue: String
}

nonisolated struct VoiceScriptRecordingExportedFile: Equatable, Sendable {
    let segmentID: UUID
    let segmentIndex: Int
    let sourceURL: URL
    let outputURL: URL
    let formatRawValue: String
}

nonisolated struct VoiceScriptRecordingExportResult: Equatable, Sendable {
    let outputDirectoryURL: URL
    let files: [VoiceScriptRecordingExportedFile]
    let skippedMissingFileCount: Int
    let mixdownOutputURL: URL?
}

private enum VoiceScriptRecordingExportFailure: Error {
    case noAudioSegments
    case trackInsertionFailed
    case mixdownExportFailed
    case unsupportedDestinationFormat
}

nonisolated enum VoiceScriptRecordingExportError: Error {
    case noRecordings
    case emptyExport
}

nonisolated struct VoiceScriptRecordingArtifact: Equatable, Sendable {
    var temporaryFileURL: URL?
    var transcript: String
    var recordedDuration: TimeInterval
    var formatRawValue: String
    var recordedAt: Date
}

nonisolated struct VoiceScriptAuthoringState: Equatable, Sendable {
    var isActive = false
    var selectedSegmentID: UUID?
    var recordingSegmentID: UUID?
    var recordedSegmentIDs: Set<UUID> = []
    var recordingArtifactsBySegmentID: [UUID: VoiceScriptRecordingArtifact] = [:]
    var archivedRecordingArtifactsBySegmentID: [UUID: [VoiceScriptRecordingArtifact]] = [:]

    func recordingState(for segmentID: UUID) -> VoiceScriptSegmentRecordingState {
        if recordingSegmentID == segmentID {
            return .recording
        }
        if recordedSegmentIDs.contains(segmentID) || recordingArtifactsBySegmentID[segmentID] != nil {
            return .recorded
        }
        return .idle
    }

    mutating func beginRecording(segmentID: UUID) {
        recordingSegmentID = segmentID
    }

    mutating func endRecording() {
        recordingSegmentID = nil
    }

    mutating func markRecordingCompleted(
        segmentID: UUID,
        artifact: VoiceScriptRecordingArtifact
    ) {
        if let existingURL = recordingArtifactsBySegmentID[segmentID]?.temporaryFileURL {
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(existingURL)
        }
        if let temporaryFileURL = artifact.temporaryFileURL {
            TaptionManagedCacheTransactionCoordinator.beginActiveStorage(temporaryFileURL)
        }
        recordingSegmentID = nil
        selectedSegmentID = segmentID
        recordedSegmentIDs.insert(segmentID)
        recordingArtifactsBySegmentID[segmentID] = artifact
    }

    mutating func clearRecording(for segmentID: UUID) {
        if let temporaryFileURL = recordingArtifactsBySegmentID[segmentID]?.temporaryFileURL {
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(temporaryFileURL)
        }
        for artifact in archivedRecordingArtifactsBySegmentID[segmentID] ?? [] {
            if let temporaryFileURL = artifact.temporaryFileURL {
                TaptionManagedCacheTransactionCoordinator.endActiveStorage(temporaryFileURL)
            }
        }
        recordedSegmentIDs.remove(segmentID)
        recordingArtifactsBySegmentID.removeValue(forKey: segmentID)
        archivedRecordingArtifactsBySegmentID.removeValue(forKey: segmentID)
        if recordingSegmentID == segmentID {
            recordingSegmentID = nil
        }
    }

    mutating func archiveAndClearCurrentRecording(for segmentID: UUID) {
        if var artifact = recordingArtifactsBySegmentID[segmentID] {
            artifact.temporaryFileURL = archiveRecordingFileIfPossible(
                artifact.temporaryFileURL,
                recordedAt: artifact.recordedAt,
                formatRawValue: artifact.formatRawValue
            )
            archivedRecordingArtifactsBySegmentID[segmentID, default: []].append(artifact)
            recordingArtifactsBySegmentID.removeValue(forKey: segmentID)
        }
        recordedSegmentIDs.remove(segmentID)
        if recordingSegmentID == segmentID {
            recordingSegmentID = nil
        }
    }

    mutating func moveRecording(from sourceID: UUID, to targetID: UUID) {
        guard sourceID != targetID else { return }

        if let artifact = recordingArtifactsBySegmentID.removeValue(forKey: sourceID) {
            if recordingArtifactsBySegmentID[targetID] == nil {
                recordingArtifactsBySegmentID[targetID] = artifact
            } else {
                archivedRecordingArtifactsBySegmentID[targetID, default: []].append(artifact)
            }
        }

        if let archived = archivedRecordingArtifactsBySegmentID.removeValue(forKey: sourceID),
           !archived.isEmpty {
            archivedRecordingArtifactsBySegmentID[targetID, default: []].append(contentsOf: archived)
        }

        if recordedSegmentIDs.remove(sourceID) != nil {
            recordedSegmentIDs.insert(targetID)
        }

        if selectedSegmentID == sourceID {
            selectedSegmentID = targetID
        }

        if recordingSegmentID == sourceID {
            recordingSegmentID = targetID
        }
    }

    mutating func moveAnyRecording(from sourceIDs: [UUID], to targetID: UUID) {
        for sourceID in sourceIDs where sourceID != targetID {
            if recordingArtifactsBySegmentID[targetID] != nil {
                break
            }
            moveRecording(from: sourceID, to: targetID)
            if recordingArtifactsBySegmentID[targetID] != nil {
                break
            }
        }
    }

    mutating func removeRecordings(for segmentIDs: [UUID]) {
        for segmentID in segmentIDs {
            clearRecording(for: segmentID)
        }
    }

    func releaseRecordingStorageLeases() {
        for artifact in recordingArtifactsBySegmentID.values {
            if let temporaryFileURL = artifact.temporaryFileURL {
                TaptionManagedCacheTransactionCoordinator.endActiveStorage(temporaryFileURL)
            }
        }
        for artifacts in archivedRecordingArtifactsBySegmentID.values {
            for artifact in artifacts {
                if let temporaryFileURL = artifact.temporaryFileURL {
                    TaptionManagedCacheTransactionCoordinator.endActiveStorage(temporaryFileURL)
                }
            }
        }
    }

    func recordingExportItems(
        for subtitles: [SubtitleSegment],
        baseName rawBaseName: String
    ) -> [VoiceScriptRecordingExportItem] {
        let trimmedBaseName = rawBaseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBaseName = trimmedBaseName.isEmpty ? "voice" : trimmedBaseName
        let recordedRows = subtitles
            .filter { !$0.isGap }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.index < rhs.index
            }

        var items: [VoiceScriptRecordingExportItem] = []
        items.reserveCapacity(recordedRows.count)

        var fileOrdinal = 0
        for segment in recordedRows {
            guard let artifact = recordingArtifactsBySegmentID[segment.id],
                  let sourceURL = artifact.temporaryFileURL,
                  !sourceURL.path.isEmpty else {
                continue
            }
            let rawFormat = artifact.formatRawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedFormat = rawFormat.isEmpty
                ? (sourceURL.pathExtension.isEmpty ? "m4a" : sourceURL.pathExtension)
                : rawFormat
            let fileName = String(
                format: "%@_%02d.%@",
                resolvedBaseName,
                fileOrdinal,
                resolvedFormat
            )
            items.append(
                VoiceScriptRecordingExportItem(
                    segmentID: segment.id,
                    segmentIndex: segment.index,
                    sourceURL: sourceURL,
                    outputFileName: fileName,
                    formatRawValue: resolvedFormat
                )
            )
            fileOrdinal += 1
        }
        return items
    }

    func exportRecordings(
        for subtitles: [SubtitleSegment],
        baseName rawBaseName: String,
        to parentDirectoryURL: URL,
        fileManager: FileManager = .default
    ) async throws -> VoiceScriptRecordingExportResult {
        let items = recordingExportItems(for: subtitles, baseName: rawBaseName)
        guard !items.isEmpty else {
            throw VoiceScriptRecordingExportError.noRecordings
        }
        let resolvedBaseName = {
            let trimmed = rawBaseName.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "voice" : trimmed
        }()

        let outputDirectory = uniqueExportDirectoryURL(
            in: parentDirectoryURL,
            preferredBaseName: rawBaseName,
            fileManager: fileManager
        )
        try fileManager.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )

        do {
            try Task.checkCancellation()
            var exportedFiles: [VoiceScriptRecordingExportedFile] = []
            exportedFiles.reserveCapacity(items.count)
            var missingCount = 0

            for item in items {
                try Task.checkCancellation()
                guard fileManager.fileExists(atPath: item.sourceURL.path) else {
                    missingCount += 1
                    continue
                }

                let outputURL = uniqueOutputFileURL(
                    in: outputDirectory,
                    desiredFilename: item.outputFileName,
                    fileManager: fileManager
                )
                try fileManager.copyItem(at: item.sourceURL, to: outputURL)
                try Task.checkCancellation()
                exportedFiles.append(
                    VoiceScriptRecordingExportedFile(
                        segmentID: item.segmentID,
                        segmentIndex: item.segmentIndex,
                        sourceURL: item.sourceURL,
                        outputURL: outputURL,
                        formatRawValue: item.formatRawValue
                    )
                )
            }

            guard !exportedFiles.isEmpty else {
                throw VoiceScriptRecordingExportError.emptyExport
            }

            let mixdownOutputURL: URL?
            do {
                mixdownOutputURL = try await exportMixdown(
                    using: exportedFiles,
                    baseName: resolvedBaseName,
                    in: outputDirectory,
                    fileManager: fileManager
                )
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                mixdownOutputURL = nil
            }

            return VoiceScriptRecordingExportResult(
                outputDirectoryURL: outputDirectory,
                files: exportedFiles,
                skippedMissingFileCount: missingCount,
                mixdownOutputURL: mixdownOutputURL
            )
        } catch {
            try? fileManager.removeItem(at: outputDirectory)
            throw error
        }
    }

    private func exportMixdown(
        using exportedFiles: [VoiceScriptRecordingExportedFile],
        baseName: String,
        in outputDirectory: URL,
        fileManager: FileManager
    ) async throws -> URL {
        var audioFiles: [VoiceScriptRecordingExportedFile] = []
        for file in exportedFiles {
            if await isLikelyReadableAudioFile(file.outputURL) {
                audioFiles.append(file)
            }
        }
        guard !audioFiles.isEmpty else {
            throw VoiceScriptRecordingExportFailure.noAudioSegments
        }

        let resolvedFormats = Set(audioFiles.map { $0.formatRawValue.lowercased() })
        let preferredMixdownFormat = resolvedFormats.count == 1
            ? resolvedFormats.first ?? "m4a"
            : "m4a"

        let composition = AVMutableComposition()
        guard let mixAudioTrack = composition.addMutableTrack(
            withMediaType: .audio,
            preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
            throw VoiceScriptRecordingExportFailure.trackInsertionFailed
        }

        var insertionTime = CMTime.zero
        for file in audioFiles {
            let asset = AVURLAsset(url: file.outputURL)
            let tracks = try? await asset.load(.tracks)
            guard let assetAudioTrack = tracks?.first(where: { $0.mediaType == .audio }) else {
                continue
            }
            guard let loadedDuration = try? await asset.load(.duration) else {
                continue
            }
            let audioDuration = max(loadedDuration, .zero)
            guard FrameTimeQuantizer.seconds(from: audioDuration) > 0 else {
                continue
            }

            do {
                try mixAudioTrack.insertTimeRange(
                    CMTimeRange(start: .zero, duration: audioDuration),
                    of: assetAudioTrack,
                    at: insertionTime
                )
                insertionTime = insertionTime + audioDuration
            } catch {
                throw VoiceScriptRecordingExportFailure.mixdownExportFailed
            }
        }

        guard FrameTimeQuantizer.seconds(from: insertionTime) > 0 else {
            throw VoiceScriptRecordingExportFailure.noAudioSegments
        }

        let finalMixdownURL = outputDirectory.appendingPathComponent(
            String(format: "%@_mixdown", baseName)
        )

        guard audioFiles.count > 1 else {
            let single = audioFiles[0]
            let fileType = chooseExportFileType(for: single.formatRawValue, asset: AVURLAsset(url: single.outputURL))
            let extensionName = mixdownFileExtension(for: fileType)
            let directMixdownURL = finalMixdownURL.appendingPathExtension(extensionName)
            let outputURL = uniqueOutputFileURL(
                in: outputDirectory,
                desiredFilename: directMixdownURL.lastPathComponent,
                fileManager: fileManager
            )

            try? fileManager.removeItem(at: outputURL)
            try fileManager.copyItem(at: single.outputURL, to: outputURL)
            return outputURL
        }

        try? fileManager.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true
        )

        let fileType = chooseExportFileType(for: preferredMixdownFormat, asset: composition)
        let finalMixdownExtension = mixdownFileExtension(for: fileType)
        let finalOutputFileName = String(format: "%@.%@", finalMixdownURL.lastPathComponent, finalMixdownExtension)
        let outputURL = uniqueOutputFileURL(
            in: outputDirectory,
            desiredFilename: finalOutputFileName,
            fileManager: fileManager
        )
        try? fileManager.removeItem(at: outputURL)
        let presetNames = chooseExportPresets()

        guard let exportSession = exportSession(
            for: composition,
            presetNames: presetNames,
            outputFileType: fileType
        ) else {
            throw VoiceScriptRecordingExportFailure.unsupportedDestinationFormat
        }

        exportSession.outputURL = outputURL
        exportSession.outputFileType = fileType
        exportSession.shouldOptimizeForNetworkUse = true

        do {
            try await exportSession.export(to: outputURL, as: fileType)
        } catch is CancellationError {
            try? fileManager.removeItem(at: outputURL)
            throw CancellationError()
        } catch {
            try? fileManager.removeItem(at: outputURL)
            throw VoiceScriptRecordingExportFailure.mixdownExportFailed
        }

        if !fileManager.fileExists(atPath: outputURL.path) {
            throw VoiceScriptRecordingExportFailure.mixdownExportFailed
        }

        return outputURL
    }

    private func isLikelyReadableAudioFile(_ url: URL) async -> Bool {
        guard fileHasAudioHeader(at: url) else {
            return false
        }

        let asset = AVURLAsset(url: url)
        let tracks = try? await asset.load(.tracks)
        return !(tracks?.filter { $0.mediaType == .audio }.isEmpty ?? true)
    }

    private func fileHasAudioHeader(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            return false
        }

        do {
            defer {
                try? handle.close()
            }
            let header = try handle.read(upToCount: 16) ?? Data()
            let ext = url.pathExtension.lowercased()
            switch ext {
            case "wav":
                return header.count >= 12
                && header[0] == 0x52 // R
                && header[1] == 0x49 // I
                && header[2] == 0x46 // F
                && header[3] == 0x46 // F
                && header[8] == 0x57 // W
                && header[9] == 0x41 // A
                && header[10] == 0x56 // V
                && header[11] == 0x45 // E
            case "m4a", "mp4", "m4b":
                return header.count >= 8
                && header[4] == 0x66 // f
                && header[5] == 0x74 // t
                && header[6] == 0x79 // y
                && header[7] == 0x70 // p
            default:
                return true
            }
        } catch {
            return false
        }
    }

    private func chooseExportFileType(
        for preferredFormat: String,
        asset: AVAsset
    ) -> AVFileType {
        let lowercase = preferredFormat.lowercased()
        let candidateFileTypes: [AVFileType] = {
            if lowercase == "wav" {
                return [.wav, .m4a]
            }
            return [.m4a, .wav]
        }()
        let presets = chooseExportPresets()

        for candidate in candidateFileTypes {
            for preset in presets {
                if let exportSession = AVAssetExportSession(asset: asset, presetName: preset),
                   exportSession.supportedFileTypes.contains(candidate) {
                    return candidate
                }
            }
        }

        return .m4a
    }

    private func chooseExportPresets() -> [String] {
        var presets: [String] = [
            AVAssetExportPresetAppleM4A,
            AVAssetExportPresetMediumQuality,
            AVAssetExportPresetHighestQuality
        ]
        if !presets.contains(AVAssetExportPresetPassthrough) {
            presets.insert(AVAssetExportPresetPassthrough, at: 0)
        }
        return presets
    }

    private func mixdownFileExtension(for fileType: AVFileType) -> String {
        switch fileType {
        case .wav:
            return "wav"
        case .m4a:
            return "m4a"
        default:
            return fileType.rawValue
                .split(separator: ".")
                .last
                .flatMap(String.init)
                ?? "m4a"
        }
    }

    private func exportSession(
        for asset: AVAsset,
        presetNames: [String],
        outputFileType: AVFileType
    ) -> AVAssetExportSession? {
        for preset in presetNames {
            guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
                continue
            }
            guard session.supportedFileTypes.contains(outputFileType) else {
                continue
            }
            return session
        }
        return nil
    }

    private func archiveRecordingFileIfPossible(
        _ sourceURL: URL?,
        recordedAt: Date,
        formatRawValue: String
    ) -> URL? {
        guard let sourceURL else { return nil }
        guard FileManager.default.fileExists(atPath: sourceURL.path) else { return sourceURL }

        let directory = sourceURL.deletingLastPathComponent()
        let sourceStem = sourceURL.deletingPathExtension().lastPathComponent
        let baseExtension = sourceURL.pathExtension.isEmpty ? formatRawValue : sourceURL.pathExtension
        let timestamp = VoiceScriptAuthoringState.archiveTimestampString(from: recordedAt)
        let fallbackExtension = baseExtension.isEmpty ? "m4a" : baseExtension

        var candidateURL = directory.appendingPathComponent(
            "\(sourceStem)-archive-\(timestamp).\(fallbackExtension)"
        )
        var suffix = 1
        while FileManager.default.fileExists(atPath: candidateURL.path) {
            candidateURL = directory.appendingPathComponent(
                "\(sourceStem)-archive-\(timestamp)-\(suffix).\(fallbackExtension)"
            )
            suffix += 1
        }

        TaptionManagedCacheTransactionCoordinator.beginActiveStorage(candidateURL)
        do {
            try FileManager.default.moveItem(at: sourceURL, to: candidateURL)
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(sourceURL)
            return candidateURL
        } catch {
            TaptionManagedCacheTransactionCoordinator.endActiveStorage(candidateURL)
            return sourceURL
        }
    }

    private static func archiveTimestampString(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }

    private func uniqueExportDirectoryURL(
        in parentDirectoryURL: URL,
        preferredBaseName rawBaseName: String,
        fileManager: FileManager
    ) -> URL {
        let trimmed = rawBaseName.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = trimmed.isEmpty ? "voice" : trimmed
        var candidateURL = parentDirectoryURL.appendingPathComponent(baseName, isDirectory: true)
        var suffix = 1
        while fileManager.fileExists(atPath: candidateURL.path) {
            candidateURL = parentDirectoryURL.appendingPathComponent(
                "\(baseName)_\(String(format: "%02d", suffix))",
                isDirectory: true
            )
            suffix += 1
        }
        return candidateURL
    }

    private func uniqueOutputFileURL(
        in directoryURL: URL,
        desiredFilename: String,
        fileManager: FileManager
    ) -> URL {
        let preferredURL = directoryURL.appendingPathComponent(desiredFilename)
        guard fileManager.fileExists(atPath: preferredURL.path) else {
            return preferredURL
        }

        let stem = preferredURL.deletingPathExtension().lastPathComponent
        let ext = preferredURL.pathExtension
        var suffix = 1
        while true {
            let candidateName = ext.isEmpty
                ? "\(stem)-\(suffix)"
                : "\(stem)-\(suffix).\(ext)"
            let candidateURL = directoryURL.appendingPathComponent(candidateName)
            if !fileManager.fileExists(atPath: candidateURL.path) {
                return candidateURL
            }
            suffix += 1
        }
    }
}
