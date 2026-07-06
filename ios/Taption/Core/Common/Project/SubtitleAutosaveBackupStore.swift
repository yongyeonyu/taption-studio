import Foundation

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
}

struct SubtitleAutosaveBackupEnvironment: Codable, Equatable, Sendable {
    let playheadFrame: Int
    let zoomScale: Double
    let editHistory: SubtitleEditHistory?
    let nleTimelineClips: [AISSProjectMappedClip]
    let selectedNLEClipID: String?
    let nleTimelinePrimaryFPS: Double?
    let cutBoundaries: [AISSProjectCutBoundary]
    let hasCutBoundaryPayload: Bool
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    let markers: [AISSProjectMarker]
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let hasVideoCanvasDisplaySettingsPayload: Bool

    init(
        playheadFrame: Int,
        zoomScale: Double,
        editHistory: SubtitleEditHistory?,
        nleTimelineClips: [AISSProjectMappedClip] = [],
        selectedNLEClipID: String? = nil,
        nleTimelinePrimaryFPS: Double? = nil,
        cutBoundaries: [AISSProjectCutBoundary] = [],
        hasCutBoundaryPayload: Bool = true,
        markers: [AISSProjectMarker] = [],
        videoCanvasDisplaySettings: VideoCanvasDisplaySettings = .default,
        hasVideoCanvasDisplaySettingsPayload: Bool = true
    ) {
        self.playheadFrame = playheadFrame
        self.zoomScale = zoomScale
        self.editHistory = editHistory
        self.nleTimelineClips = nleTimelineClips
        self.selectedNLEClipID = selectedNLEClipID
        self.nleTimelinePrimaryFPS = nleTimelinePrimaryFPS
        self.cutBoundaries = cutBoundaries
        self.hasCutBoundaryPayload = hasCutBoundaryPayload
        self.markers = markers
        self.videoCanvasDisplaySettings = videoCanvasDisplaySettings
        self.hasVideoCanvasDisplaySettingsPayload = hasVideoCanvasDisplaySettingsPayload
    }

    private enum CodingKeys: String, CodingKey {
        case playheadFrame
        case zoomScale
        case editHistory
        case nleTimelineClips
        case selectedNLEClipID
        case nleTimelinePrimaryFPS
        case cutBoundaries
        case markers
        case videoCanvasDisplaySettings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        playheadFrame = try container.decode(Int.self, forKey: .playheadFrame)
        zoomScale = try container.decode(Double.self, forKey: .zoomScale)
        editHistory = try container.decodeIfPresent(SubtitleEditHistory.self, forKey: .editHistory)
        nleTimelineClips = try container.decodeIfPresent([AISSProjectMappedClip].self, forKey: .nleTimelineClips) ?? []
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
        markers = try container.decodeIfPresent([AISSProjectMarker].self, forKey: .markers) ?? []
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
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(playheadFrame, forKey: .playheadFrame)
        try container.encode(zoomScale, forKey: .zoomScale)
        try container.encodeIfPresent(editHistory, forKey: .editHistory)
        try container.encode(nleTimelineClips, forKey: .nleTimelineClips)
        try container.encodeIfPresent(selectedNLEClipID, forKey: .selectedNLEClipID)
        try container.encodeIfPresent(nleTimelinePrimaryFPS, forKey: .nleTimelinePrimaryFPS)
        try container.encode(cutBoundaries, forKey: .cutBoundaries)
        try container.encode(markers, forKey: .markers)
        try container.encode(videoCanvasDisplaySettings, forKey: .videoCanvasDisplaySettings)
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

struct SubtitleAutosaveBackupStore: Sendable {
    let baseDirectoryURL: URL

    nonisolated init(baseDirectoryURL: URL? = nil) {
        self.baseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
    }

    func fileSet(for context: SubtitleAutosaveBackupContext) -> SubtitleAutosaveBackupFileSet {
        let prefix = "\(context.displayStem)-\(context.stableID).autosave"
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
        let fileManager = FileManager.default
        let fileSet = fileSet(for: context)
        try fileManager.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        try srtContent.write(to: fileSet.srtURL, atomically: true, encoding: .utf8)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(metadata)
        try data.write(to: fileSet.metadataURL, options: .atomic)
        let envData = try encoder.encode(env)
        try envData.write(to: fileSet.envURL, options: .atomic)
        return fileSet
    }

    @discardableResult
    func removeBackup(for context: SubtitleAutosaveBackupContext) throws -> Bool {
        let fileManager = FileManager.default
        let fileSet = fileSet(for: context)
        var removed = false

        if fileManager.fileExists(atPath: fileSet.srtURL.path) {
            try fileManager.removeItem(at: fileSet.srtURL)
            removed = true
        }
        if fileManager.fileExists(atPath: fileSet.metadataURL.path) {
            try fileManager.removeItem(at: fileSet.metadataURL)
            removed = true
        }
        if fileManager.fileExists(atPath: fileSet.envURL.path) {
            try fileManager.removeItem(at: fileSet.envURL)
            removed = true
        }

        return removed
    }

    func latestBackup() throws -> SubtitleAutosaveBackupSnapshot? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: baseDirectoryURL.path) else {
            return nil
        }

        let directoryURLs = try fileManager.contentsOfDirectory(
            at: baseDirectoryURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let metadataURLs = directoryURLs.filter {
            $0.pathExtension == "json" && $0.lastPathComponent.hasSuffix(".autosave.json")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        var latestSnapshot: SubtitleAutosaveBackupSnapshot?

        for metadataURL in metadataURLs {
            guard let snapshot = try latestSnapshotIfReadable(
                metadataURL: metadataURL,
                decoder: decoder
            ) else {
                continue
            }
            if latestSnapshot == nil || snapshot.metadata.savedAt > latestSnapshot!.metadata.savedAt {
                latestSnapshot = snapshot
            }
        }

        return latestSnapshot
    }

    func backupMetadata(for context: SubtitleAutosaveBackupContext) throws -> SubtitleAutosaveBackupMetadata? {
        let fileSet = fileSet(for: context)
        guard FileManager.default.fileExists(atPath: fileSet.metadataURL.path),
              FileManager.default.fileExists(atPath: fileSet.srtURL.path) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try Data(contentsOf: fileSet.metadataURL)
        return try decoder.decode(SubtitleAutosaveBackupMetadata.self, from: data)
    }

    func backup(for context: SubtitleAutosaveBackupContext) throws -> SubtitleAutosaveBackupSnapshot? {
        let fileSet = fileSet(for: context)
        guard FileManager.default.fileExists(atPath: fileSet.metadataURL.path),
              FileManager.default.fileExists(atPath: fileSet.srtURL.path) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try latestSnapshotIfReadable(metadataURL: fileSet.metadataURL, decoder: decoder)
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
        metadataURL: URL,
        decoder: JSONDecoder
    ) throws -> SubtitleAutosaveBackupSnapshot? {
        guard let context = Self.context(forMetadataURL: metadataURL) else {
            return nil
        }

        let autosavePrefix = metadataURL.deletingPathExtension().lastPathComponent
        let srtURL = baseDirectoryURL.appendingPathComponent("\(autosavePrefix).srt")
        let envURL = baseDirectoryURL.appendingPathComponent("\(autosavePrefix).env.json")
        guard FileManager.default.fileExists(atPath: srtURL.path) else {
            return nil
        }

        do {
            let metadataData = try Data(contentsOf: metadataURL)
            let metadata = try decoder.decode(SubtitleAutosaveBackupMetadata.self, from: metadataData)
            let srtContent = try String(contentsOf: srtURL, encoding: .utf8)

            let env: SubtitleAutosaveBackupEnvironment?
            if FileManager.default.fileExists(atPath: envURL.path) {
                let envData = try Data(contentsOf: envURL)
                env = try decoder.decode(SubtitleAutosaveBackupEnvironment.self, from: envData)
            } else {
                env = nil
            }

            return SubtitleAutosaveBackupSnapshot(
                context: context,
                metadata: metadata,
                srtContent: srtContent,
                env: env,
                fileSet: SubtitleAutosaveBackupFileSet(
                    srtURL: srtURL,
                    metadataURL: metadataURL,
                    envURL: envURL
                )
            )
        } catch {
            return nil
        }
    }

    private static func context(forMetadataURL metadataURL: URL) -> SubtitleAutosaveBackupContext? {
        let autosavePrefix = metadataURL.deletingPathExtension().lastPathComponent
        guard autosavePrefix.hasSuffix(".autosave") else {
            return nil
        }

        let basename = String(autosavePrefix.dropLast(".autosave".count))
        guard let separatorIndex = basename.lastIndex(of: "-") else {
            return nil
        }

        let displayStem = String(basename[..<separatorIndex])
        let stableID = String(basename[basename.index(after: separatorIndex)...])
        guard !displayStem.isEmpty, !stableID.isEmpty else {
            return nil
        }

        return SubtitleAutosaveBackupContext(displayStem: displayStem, stableID: stableID)
    }
}
