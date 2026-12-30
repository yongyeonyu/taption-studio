import Foundation
import TaptionCoreEngine
import TaptionFileSupportKit
import FinalierProjectFormatKit

nonisolated struct SubtitleAutosaveBackupContext: Codable, Equatable, Sendable {
    let displayStem: String
    let stableID: String

    init(displayStem: String, rawIdentity: String) {
        self.displayStem = SubtitleAutosaveBackupStore.sanitizedStem(displayStem)
        self.stableID = SubtitleAutosaveBackupStore.stableIdentifier(for: rawIdentity)
    }

    init(displayStem: String, stableID: String) {
        self.displayStem = SubtitleAutosaveBackupStore.sanitizedStem(displayStem)
        self.stableID = stableID
    }
}

struct SubtitleAutosaveBackupMetadata: Codable, Equatable, Sendable {
    let savedAt: Date
    let trigger: String
    let sourceDisplayName: String
    let subtitleCount: Int
    let changedSegmentCount: Int
    let projectPath: String?
    let subtitlePath: String?
    let videoPath: String?
    let photoLibraryVideoIdentifier: String?
    let subtitleMetadata: SubtitleMetadataSidecar?
    /// Identity of the `.finalier` package the backup was captured from and the
    /// head generation the edits were made on top of. Nil for media sessions
    /// and for backups written before these fields existed.
    var projectID: UUID? = nil
    var parentGenerationID: UUID? = nil

    /// A backup may be re-applied over an opened package only when it was
    /// captured from that same project on top of exactly the opened head. A
    /// backup without the identity (written by an older build) is never
    /// re-applied: its age relative to the head cannot be proven, and applying
    /// a stale one silently reverts the saved timeline.
    nonisolated func isRestorable(
        overProjectID openedProjectID: UUID,
        headGenerationID: UUID
    ) -> Bool {
        projectID == openedProjectID && parentGenerationID == headGenerationID
    }
}

struct SubtitleAutosaveBackupEnvironment: Codable, Equatable, Sendable {
    let playheadFrame: Int
    let zoomScale: Double
    let editHistory: SubtitleEditHistory?
    let nleTimelineClips: [AISSProjectMappedClip]
    let timelineFillerState: TaptionTimelineFillerState
    let clipLinks: NLEClipLinks
    let linkedDecor: Data?
    let nleClipTransitions: [NLEClipTransition]
    let nleClipTransitionDetails: [NLEClipTransitionDetails]
    let selectedNLEClipID: String?
    let nleTimelinePrimaryFPS: Double?
    let cutBoundaries: [AISSProjectCutBoundary]
    let hasCutBoundaryPayload: Bool
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    let markers: [TaptionProjectMarkerRecord]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let hasVideoCanvasDisplaySettingsPayload: Bool
    /// REVFIX1128 #2: the subtitle rows at capture time, gaps included. The
    /// copy restores clips, and clip edits also move captions, so the rows
    /// have to come back with them. Nil in a copy written by an older build.
    let subtitles: [SubtitleSegment]?
    /// TYPFX1212: the jamo typing-effect lines and speed at capture time. An
    /// unsaved toggle lives only in memory, so the copy has to carry it. Nil
    /// in a copy written by an older build.
    let subtitleTypingEffect: SubtitleTypingEffectSettings?
    let subtitleEmphasis: SubtitleEmphasis?

    init(
        playheadFrame: Int,
        zoomScale: Double,
        editHistory: SubtitleEditHistory?,
        nleTimelineClips: [AISSProjectMappedClip] = [],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        clipLinks: NLEClipLinks = .init(),
        linkedDecor: Data? = nil,
        nleClipTransitions: [NLEClipTransition] = [],
        nleClipTransitionDetails: [NLEClipTransitionDetails] = [],
        selectedNLEClipID: String? = nil,
        nleTimelinePrimaryFPS: Double? = nil,
        cutBoundaries: [AISSProjectCutBoundary] = [],
        hasCutBoundaryPayload: Bool = true,
        markers: [TaptionProjectMarkerRecord] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        hasVideoCanvasDisplaySettingsPayload: Bool = true,
        subtitles: [SubtitleSegment]? = nil,
        subtitleTypingEffect: SubtitleTypingEffectSettings? = nil,
        subtitleEmphasis: SubtitleEmphasis? = nil
    ) {
        self.playheadFrame = playheadFrame
        self.zoomScale = zoomScale
        self.editHistory = editHistory
        self.nleTimelineClips = nleTimelineClips
        self.timelineFillerState = timelineFillerState
        self.clipLinks = clipLinks
        self.linkedDecor = linkedDecor
        self.nleClipTransitions = nleClipTransitions
        self.nleClipTransitionDetails = nleClipTransitionDetails
        self.selectedNLEClipID = selectedNLEClipID
        self.nleTimelinePrimaryFPS = nleTimelinePrimaryFPS
        self.cutBoundaries = cutBoundaries
        self.hasCutBoundaryPayload = hasCutBoundaryPayload
        self.markers = markers
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.hasVideoCanvasDisplaySettingsPayload = hasVideoCanvasDisplaySettingsPayload
        self.subtitles = subtitles
        self.subtitleTypingEffect = subtitleTypingEffect
        self.subtitleEmphasis = subtitleEmphasis
    }

    private enum CodingKeys: String, CodingKey {
        case playheadFrame
        case zoomScale
        case editHistory
        case nleTimelineClips
        case timelineFillerState
        case clipLinks
        case linkedDecor
        case nleClipTransitions
        case nleClipTransitionDetails
        case selectedNLEClipID
        case nleTimelinePrimaryFPS
        case cutBoundaries
        case markers
        case videoCanvasDisplaySettings
        case subtitles
        case subtitleTypingEffect
        case subtitleEmphasis
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        playheadFrame = try container.decode(Int.self, forKey: .playheadFrame)
        zoomScale = try container.decode(Double.self, forKey: .zoomScale)
        editHistory = try container.decodeIfPresent(SubtitleEditHistory.self, forKey: .editHistory)
        nleTimelineClips = try container.decodeIfPresent([AISSProjectMappedClip].self, forKey: .nleTimelineClips) ?? []
        clipLinks = try container.decodeIfPresent(NLEClipLinks.self, forKey: .clipLinks) ?? .init()
        linkedDecor = try container.decodeIfPresent(Data.self, forKey: .linkedDecor)
        timelineFillerState = try container.decodeIfPresent(
            TaptionTimelineFillerState.self,
            forKey: .timelineFillerState
        ) ?? .empty
        nleClipTransitions = try container.decodeIfPresent(
            [NLEClipTransition].self,
            forKey: .nleClipTransitions
        ) ?? []
        nleClipTransitionDetails = try container.decodeIfPresent(
            [NLEClipTransitionDetails].self,
            forKey: .nleClipTransitionDetails
        ) ?? []
        selectedNLEClipID = try container.decodeIfPresent(String.self, forKey: .selectedNLEClipID)
        nleTimelinePrimaryFPS = try container.decodeIfPresent(Double.self, forKey: .nleTimelinePrimaryFPS)
        if let decodedCutBoundaries = try container.decodeIfPresent(
            [AISSProjectCutBoundary].self,
            forKey: .cutBoundaries
        ) {
            cutBoundaries = decodedCutBoundaries
            hasCutBoundaryPayload = true
        } else {
            cutBoundaries = []
            hasCutBoundaryPayload = false
        }
        markers = try container.decodeIfPresent([TaptionProjectMarkerRecord].self, forKey: .markers) ?? []
        if let decodedSettings = try container.decodeIfPresent(
            VideoCanvasDisplaySettings.self,
            forKey: .videoCanvasDisplaySettings
        ) {
            videoCanvasDisplaySettings = decodedSettings
            hasVideoCanvasDisplaySettingsPayload = true
        } else {
            videoCanvasDisplaySettings = .default
            hasVideoCanvasDisplaySettingsPayload = false
        }
        subtitles = try container.decodeIfPresent([SubtitleSegment].self, forKey: .subtitles)
        subtitleTypingEffect = try container.decodeIfPresent(
            SubtitleTypingEffectSettings.self,
            forKey: .subtitleTypingEffect
        )
        // EMPHDS1213: a backup whose emphasis does not decode keeps the rest.
        subtitleEmphasis = try? container.decodeIfPresent(
            SubtitleEmphasis.self,
            forKey: .subtitleEmphasis
        )
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(playheadFrame, forKey: .playheadFrame)
        try container.encode(zoomScale, forKey: .zoomScale)
        try container.encodeIfPresent(editHistory, forKey: .editHistory)
        try container.encode(nleTimelineClips, forKey: .nleTimelineClips)
        try container.encode(timelineFillerState, forKey: .timelineFillerState)
        if !clipLinks.isEmpty { try container.encode(clipLinks, forKey: .clipLinks) }
        try container.encodeIfPresent(linkedDecor, forKey: .linkedDecor)
        try container.encode(nleClipTransitions, forKey: .nleClipTransitions)
        try container.encode(nleClipTransitionDetails, forKey: .nleClipTransitionDetails)
        try container.encodeIfPresent(selectedNLEClipID, forKey: .selectedNLEClipID)
        try container.encodeIfPresent(nleTimelinePrimaryFPS, forKey: .nleTimelinePrimaryFPS)
        try container.encode(cutBoundaries, forKey: .cutBoundaries)
        try container.encode(markers, forKey: .markers)
        try container.encode(videoCanvasDisplaySettings, forKey: .videoCanvasDisplaySettings)
        try container.encodeIfPresent(subtitles, forKey: .subtitles)
        try container.encodeIfPresent(subtitleTypingEffect, forKey: .subtitleTypingEffect)
        try container.encodeIfPresent(subtitleEmphasis, forKey: .subtitleEmphasis)
    }
}

struct SubtitleAutosaveBackupFileSet: Equatable, Sendable {
    let srtURL: URL
    let metadataURL: URL
    let envURL: URL
}

struct SubtitleAutosaveBackupSnapshot: Equatable, Sendable {
    let context: SubtitleAutosaveBackupContext
    let metadata: SubtitleAutosaveBackupMetadata
    let srtContent: String
    let env: SubtitleAutosaveBackupEnvironment?
    let fileSet: SubtitleAutosaveBackupFileSet
}

private struct SubtitleAutosaveBackupGenerationPointer: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 2

    let schemaVersion: Int
    let generationID: String

    init(generationID: String) {
        schemaVersion = Self.currentSchemaVersion
        self.generationID = generationID
    }
}

struct SubtitleAutosaveBackupStore: Sendable {
    private static let accessLock = NSLock()

    let baseDirectoryURL: URL

    nonisolated init(baseDirectoryURL: URL? = nil) {
        self.baseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
    }

    func fileSet(for context: SubtitleAutosaveBackupContext) -> SubtitleAutosaveBackupFileSet {
        withExclusiveAccess {
            publishedFileSet(for: context) ?? legacyFileSet(for: context)
        }
    }

    private func legacyFileSet(
        for context: SubtitleAutosaveBackupContext
    ) -> SubtitleAutosaveBackupFileSet {
        let prefix = backupPrefix(for: context)
        return SubtitleAutosaveBackupFileSet(
            srtURL: baseDirectoryURL.appendingPathComponent("\(prefix).srt"),
            metadataURL: baseDirectoryURL.appendingPathComponent("\(prefix).json"),
            envURL: baseDirectoryURL.appendingPathComponent("\(prefix).env.json")
        )
    }

    func writeBackup(
        for context: SubtitleAutosaveBackupContext,
        metadata: SubtitleAutosaveBackupMetadata,
        srtContent: String,
        env: SubtitleAutosaveBackupEnvironment
    ) throws -> SubtitleAutosaveBackupFileSet {
        try withExclusiveAccess {
            try writeBackupLocked(
                for: context,
                metadata: metadata,
                srtContent: srtContent,
                env: env
            )
        }
    }

    @discardableResult
    func removeBackup(for context: SubtitleAutosaveBackupContext) throws -> Bool {
        try withExclusiveAccess {
            let fileManager = FileManager.default
            let fileSet = legacyFileSet(for: context)
            var removed = false

            for url in [fileSet.srtURL, fileSet.metadataURL, fileSet.envURL]
            where fileManager.fileExists(atPath: url.path) {
                try fileManager.removeItem(at: url)
                removed = true
            }
            let pointerURL = pointerURL(for: context)
            if fileManager.fileExists(atPath: pointerURL.path) {
                try fileManager.removeItem(at: pointerURL)
                removed = true
            }
            let legacyPointerURL = baseDirectoryURL.appendingPathComponent(
                "\(backupPrefix(for: context)).current.json"
            )
            if fileManager.fileExists(atPath: legacyPointerURL.path) {
                try fileManager.removeItem(at: legacyPointerURL)
                removed = true
            }
            let generationsDirectoryURL = generationsDirectoryURL(for: context)
            if fileManager.fileExists(atPath: generationsDirectoryURL.path) {
                try fileManager.removeItem(at: generationsDirectoryURL)
                removed = true
            }

            return removed
        }
    }

    func backupMetadata(for context: SubtitleAutosaveBackupContext) throws -> SubtitleAutosaveBackupMetadata? {
        try withExclusiveAccess {
            if let fileSet = publishedFileSet(for: context),
               let snapshot = try latestSnapshotIfReadable(
                context: context,
                fileSet: fileSet,
                decoder: Self.makeDecoder()
               ) {
                return snapshot.metadata
            }
            return migrateLegacySnapshotIfReadable(for: context)?.metadata
        }
    }

    func backup(for context: SubtitleAutosaveBackupContext) throws -> SubtitleAutosaveBackupSnapshot? {
        try withExclusiveAccess {
            if let fileSet = publishedFileSet(for: context),
               let snapshot = try latestSnapshotIfReadable(
                context: context,
                fileSet: fileSet,
                decoder: Self.makeDecoder()
               ) {
                return snapshot
            }
            return migrateLegacySnapshotIfReadable(for: context)
        }
    }

    static func projectContext(for url: URL) -> SubtitleAutosaveBackupContext {
        let standardized = url.standardizedFileURL
        return SubtitleAutosaveBackupContext(
            displayStem: standardized.deletingPathExtension().lastPathComponent,
            rawIdentity: standardized.path
        )
    }

    nonisolated static func defaultBaseDirectoryURL() -> URL {
        let fileManager = FileManager.default
        let baseDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return baseDirectory.appendingPathComponent("TaptionAutosaveBackups", isDirectory: true)
    }

    nonisolated static func sanitizedStem(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "subtitle" }

        let scalars = trimmed.unicodeScalars.map { scalar -> Character in
            let allowed = CharacterSet.alphanumerics.contains(scalar) || scalar == "-" || scalar == "_"
            return allowed ? Character(String(scalar)) : "-"
        }
        let collapsed = String(scalars)
            .replacingOccurrences(of: "-{2,}", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_"))
        return collapsed.isEmpty ? "subtitle" : collapsed
    }

    nonisolated static func stableIdentifier(for raw: String) -> String {
        let source = raw.isEmpty ? "untitled" : raw
        var hash: UInt64 = 1_469_598_103_934_665_603
        for byte in source.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    private func latestSnapshotIfReadable(
        context: SubtitleAutosaveBackupContext,
        fileSet: SubtitleAutosaveBackupFileSet,
        decoder: JSONDecoder
    ) throws -> SubtitleAutosaveBackupSnapshot? {
        guard FileManager.default.fileExists(atPath: fileSet.srtURL.path) else {
            return nil
        }

        do {
            let metadataData = try Self.readCompressed(
                fileSet.metadataURL,
                maximumByteCount: 16 * 1_024 * 1_024
            )
            let metadata = try decoder.decode(SubtitleAutosaveBackupMetadata.self, from: metadataData)
            let srtContent = try String(
                decoding: Self.readCompressed(
                    fileSet.srtURL,
                    maximumByteCount: 16 * 1_024 * 1_024
                ),
                as: UTF8.self
            )

            let envData = try Self.readCompressed(
                fileSet.envURL,
                maximumByteCount: 32 * 1_024 * 1_024
            )
            let env = try decoder.decode(SubtitleAutosaveBackupEnvironment.self, from: envData)

            return SubtitleAutosaveBackupSnapshot(
                context: context,
                metadata: metadata,
                srtContent: srtContent,
                env: env,
                fileSet: fileSet
            )
        } catch {
            return nil
        }
    }

    private func migrateLegacySnapshotIfReadable(
        for context: SubtitleAutosaveBackupContext
    ) -> SubtitleAutosaveBackupSnapshot? {
        let fileSet = legacyFileSet(for: context)
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileSet.srtURL.path),
              fileManager.fileExists(atPath: fileSet.metadataURL.path),
              fileManager.fileExists(atPath: fileSet.envURL.path),
              let metadataData = try? Self.readCompressed(
                fileSet.metadataURL,
                maximumByteCount: 16 * 1_024 * 1_024
              ),
              let srtData = try? Self.readCompressed(
                fileSet.srtURL,
                maximumByteCount: 16 * 1_024 * 1_024
              ),
              let envData = try? Self.readCompressed(
                fileSet.envURL,
                maximumByteCount: 32 * 1_024 * 1_024
              ),
              let metadata = try? Self.makeDecoder().decode(
                SubtitleAutosaveBackupMetadata.self,
                from: metadataData
              ),
              let env = try? Self.makeDecoder().decode(
                SubtitleAutosaveBackupEnvironment.self,
                from: envData
              ),
              let srtContent = String(data: srtData, encoding: .utf8) else {
            return nil
        }
        do {
            let compressedFileSet = try writeBackupLocked(
                for: context,
                metadata: metadata,
                srtContent: srtContent,
                env: env
            )
            return SubtitleAutosaveBackupSnapshot(
                context: context,
                metadata: metadata,
                srtContent: srtContent,
                env: env,
                fileSet: compressedFileSet
            )
        } catch {
            // The legacy (uncompressed) file set below is the existing
            // fallback, so behaviour is unchanged; only the silence goes away.
            AutomationLogger.shared.log(
                "subtitle_autosave_backup_write_failed",
                fields: [
                    "status": .string("error"),
                    "reason": .string(error.localizedDescription)
                ]
            )
        }
        return SubtitleAutosaveBackupSnapshot(
            context: context,
            metadata: metadata,
            srtContent: srtContent,
            env: env,
            fileSet: fileSet
        )
    }

    private func writeBackupLocked(
        for context: SubtitleAutosaveBackupContext,
        metadata: SubtitleAutosaveBackupMetadata,
        srtContent: String,
        env: SubtitleAutosaveBackupEnvironment
    ) throws -> SubtitleAutosaveBackupFileSet {
        let fileManager = FileManager.default
        let generationID = UUID().uuidString.lowercased()
        let generationDirectoryURL = generationsDirectoryURL(for: context)
            .appendingPathComponent(generationID, isDirectory: true)
        let fileSet = generationFileSet(at: generationDirectoryURL)
        try fileManager.createDirectory(
            at: baseDirectoryURL,
            withIntermediateDirectories: true
        )
        try fileManager.createDirectory(
            at: generationDirectoryURL,
            withIntermediateDirectories: true
        )

        do {
            let encoder = Self.makeEncoder()
            let srtData = Data(srtContent.utf8)
            let metadataData = try encoder.encode(metadata)
            let envData = try encoder.encode(env)
            try Self.writeCompressed(
                srtData,
                to: fileSet.srtURL,
                maximumByteCount: 16 * 1_024 * 1_024
            )
            try Self.writeCompressed(
                metadataData,
                to: fileSet.metadataURL,
                maximumByteCount: 16 * 1_024 * 1_024
            )
            try Self.writeCompressed(
                envData,
                to: fileSet.envURL,
                maximumByteCount: 32 * 1_024 * 1_024
            )

            guard try Self.readCompressed(
                fileSet.srtURL,
                maximumByteCount: 16 * 1_024 * 1_024
            ) == srtData,
            try Self.readCompressed(
                fileSet.metadataURL,
                maximumByteCount: 16 * 1_024 * 1_024
            ) == metadataData,
            try Self.readCompressed(
                fileSet.envURL,
                maximumByteCount: 32 * 1_024 * 1_024
            ) == envData else {
                throw CocoaError(.fileWriteUnknown)
            }

            let pointer = SubtitleAutosaveBackupGenerationPointer(
                generationID: generationID
            )
            try Self.writeCompressed(
                encoder.encode(pointer),
                to: pointerURL(for: context),
                maximumByteCount: 1 * 1_024 * 1_024
            )
        } catch {
            try? fileManager.removeItem(at: generationDirectoryURL)
            throw error
        }

        removeLegacyFilesIfPresent(for: context)
        removeStaleGenerations(for: context, keeping: generationID)
        return fileSet
    }

    private func backupPrefix(for context: SubtitleAutosaveBackupContext) -> String {
        "\(context.displayStem)-\(context.stableID).autosave"
    }

    private func pointerURL(for context: SubtitleAutosaveBackupContext) -> URL {
        baseDirectoryURL.appendingPathComponent("\(backupPrefix(for: context)).current.json.gz")
    }

    private func generationsDirectoryURL(for context: SubtitleAutosaveBackupContext) -> URL {
        baseDirectoryURL.appendingPathComponent(
            "\(backupPrefix(for: context)).generations",
            isDirectory: true
        )
    }

    private func generationFileSet(at directoryURL: URL) -> SubtitleAutosaveBackupFileSet {
        SubtitleAutosaveBackupFileSet(
            srtURL: directoryURL.appendingPathComponent("backup.srt.gz"),
            metadataURL: directoryURL.appendingPathComponent("metadata.json.gz"),
            envURL: directoryURL.appendingPathComponent("environment.json.gz")
        )
    }

    private func publishedFileSet(
        for context: SubtitleAutosaveBackupContext
    ) -> SubtitleAutosaveBackupFileSet? {
        let pointerURL = pointerURL(for: context)
        guard let pointerData = try? Self.readCompressed(
                pointerURL,
                maximumByteCount: 1 * 1_024 * 1_024
              ),
              let pointer = try? Self.makeDecoder().decode(
                SubtitleAutosaveBackupGenerationPointer.self,
                from: pointerData
              ),
              pointer.schemaVersion == SubtitleAutosaveBackupGenerationPointer.currentSchemaVersion,
              UUID(uuidString: pointer.generationID) != nil else {
            return nil
        }
        let generationDirectoryURL = generationsDirectoryURL(for: context)
            .appendingPathComponent(pointer.generationID, isDirectory: true)
        return generationFileSet(at: generationDirectoryURL)
    }

    private static func readCompressed(
        _ url: URL,
        maximumByteCount: Int64
    ) throws -> Data {
        guard maximumByteCount >= 0,
              maximumByteCount <= Int64(Int.max) else {
            throw TaptionGzip.StreamError.sizeLimitExceeded
        }
        let stored = try TaptionManagedCacheTransactionCoordinator
            .withActiveStorage(url) {
                let values = try url.resourceValues(forKeys: [
                    .isRegularFileKey,
                    .fileSizeKey
                ])
                guard values.isRegularFile == true,
                      let fileSize = values.fileSize,
                      Int64(fileSize) <= maximumByteCount * 2 + 65_536 else {
                    throw TaptionGzip.StreamError.sizeLimitExceeded
                }
                return try Data(contentsOf: url, options: .mappedIfSafe)
            }
        guard let decoded = TaptionGzip.decodeCompatible(
            stored,
            maximumOutputByteCount: Int(maximumByteCount)
        ) else {
            throw TaptionGzip.StreamError.invalidArchive
        }
        return decoded
    }

    private static func writeCompressed(
        _ data: Data,
        to url: URL,
        maximumByteCount: Int64
    ) throws {
        try TaptionManagedCacheTransactionCoordinator.withActiveStorage(url) {
            _ = try TaptionGzip.writeVersionedCompressedAtomically(
                data,
                to: url,
                maximumInputByteCount: maximumByteCount
            )
        }
    }

    private func removeLegacyFilesIfPresent(for context: SubtitleAutosaveBackupContext) {
        let fileManager = FileManager.default
        let fileSet = legacyFileSet(for: context)
        for url in [fileSet.srtURL, fileSet.metadataURL, fileSet.envURL]
        where fileManager.fileExists(atPath: url.path) {
            try? fileManager.removeItem(at: url)
        }
    }

    private func removeStaleGenerations(
        for context: SubtitleAutosaveBackupContext,
        keeping generationID: String
    ) {
        let fileManager = FileManager.default
        let directoryURL = generationsDirectoryURL(for: context)
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for url in contents where url.lastPathComponent != generationID {
            try? fileManager.removeItem(at: url)
        }
    }

    private func withExclusiveAccess<T>(_ operation: () throws -> T) rethrows -> T {
        Self.accessLock.lock()
        defer { Self.accessLock.unlock() }
        return try operation()
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

}
