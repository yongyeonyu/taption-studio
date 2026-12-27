import CryptoKit
import Foundation

/// Pure `-5 segment` rollback policy shared by in-process background auto-resume
/// and cold-relaunch checkpoint recovery (`BGRESM1224`).
///
/// Every rule is deterministic, monotonic (never moves past `0`), and preserves
/// manual user edits across the entire timeline.
nonisolated enum AnalysisSegmentRollbackPolicy {
    static let defaultRollbackCount = 5
    /// Cut analysis windows align to 64-frame boundaries (`VideoCutAnalysisWindow`).
    static let cutWindowAlignmentFrames = 64

    struct SubtitleRollbackAnchor: Equatable, Sendable {
        let anchorTime: TimeInterval
        let anchorFrame: Int
        let preservedPrefixCount: Int
        let totalCompletedCount: Int
        let rollbackSegmentID: UUID?
    }

    struct CutAnalysisRollbackAnchor: Equatable, Sendable {
        let rawAnchorFrame: Int
        let alignedStartFrame: Int
        let preservedBoundaryFrames: [Int]
        let totalConfirmedCount: Int
    }

    struct VADRollbackAnchor: Equatable, Sendable {
        let anchorTime: TimeInterval
        let preservedPrefixCount: Int
        let totalCompletedCount: Int
    }

    /// Rewinds 5 non-empty caption segments before the interruption point so
    /// no boundary word or partial sentence is lost.
    static func subtitleRollbackAnchor(
        completedSubtitles: [SubtitleSegment],
        fps: Double,
        rollbackCount: Int = defaultRollbackCount
    ) -> SubtitleRollbackAnchor {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let sorted = completedSubtitles
            .filter {
                !$0.isGap
                    && $0.end > $0.start
                    && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        guard !sorted.isEmpty else {
            return SubtitleRollbackAnchor(
                anchorTime: 0,
                anchorFrame: 0,
                preservedPrefixCount: 0,
                totalCompletedCount: 0,
                rollbackSegmentID: nil
            )
        }
        let step = max(1, rollbackCount)
        let targetIndex = max(0, sorted.count - step)
        let targetSegment = sorted[targetIndex]
        let anchorFrame = max(
            0,
            FrameClockSync.frame(for: targetSegment.start, fps: normalizedFPS, mode: .floor)
        )
        let anchorTime = FrameClockSync.time(for: anchorFrame, fps: normalizedFPS)
        return SubtitleRollbackAnchor(
            anchorTime: anchorTime,
            anchorFrame: anchorFrame,
            preservedPrefixCount: targetIndex,
            totalCompletedCount: sorted.count,
            rollbackSegmentID: targetSegment.id
        )
    }

    /// Rewinds 5 confirmed cut/clip start frames before the interruption point,
    /// snapped down to the 64-frame cut-analysis window boundary.
    static func cutAnalysisRollbackAnchor(
        confirmedCutFrames: [Int],
        clipStartFrames: [Int],
        totalFrames: Int,
        rollbackCount: Int = defaultRollbackCount
    ) -> CutAnalysisRollbackAnchor {
        let safeTotal = max(0, totalFrames)
        let merged = Array(
            Set(confirmedCutFrames + clipStartFrames)
                .filter { $0 > 0 && $0 < safeTotal }
        ).sorted()
        guard !merged.isEmpty else {
            return CutAnalysisRollbackAnchor(
                rawAnchorFrame: 0,
                alignedStartFrame: 0,
                preservedBoundaryFrames: [],
                totalConfirmedCount: 0
            )
        }
        let step = max(1, rollbackCount)
        let targetIndex = max(0, merged.count - step)
        let rawFrame = merged[targetIndex]
        let aligned = max(0, (rawFrame / cutWindowAlignmentFrames) * cutWindowAlignmentFrames)
        let preserved = merged.filter { $0 < aligned }
        return CutAnalysisRollbackAnchor(
            rawAnchorFrame: rawFrame,
            alignedStartFrame: aligned,
            preservedBoundaryFrames: preserved,
            totalConfirmedCount: merged.count
        )
    }

    /// Rewinds 5 speech regions before the interruption point for VAD resume.
    static func vadRollbackAnchor(
        completedRanges: [WaveformSpeechRange],
        rollbackCount: Int = defaultRollbackCount
    ) -> VADRollbackAnchor {
        let sorted = completedRanges
            .filter { $0.end > $0.start }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return lhs.end < rhs.end
            }
        guard !sorted.isEmpty else {
            return VADRollbackAnchor(
                anchorTime: 0,
                preservedPrefixCount: 0,
                totalCompletedCount: 0
            )
        }
        let step = max(1, rollbackCount)
        let targetIndex = max(0, sorted.count - step)
        return VADRollbackAnchor(
            anchorTime: max(0, sorted[targetIndex].start),
            preservedPrefixCount: targetIndex,
            totalCompletedCount: sorted.count
        )
    }

    /// Rewinds 5 completed caption translations before resuming the next batch.
    static func translationRollbackOffset(
        completedCaptionCount: Int,
        rollbackCount: Int = defaultRollbackCount
    ) -> Int {
        max(0, max(0, completedCaptionCount) - max(1, rollbackCount))
    }

    /// Merges preserved prefix subtitles + freshly recognized tail subtitles
    /// while preserving every user-edited/protected segment across the timeline.
    static func mergeSubtitlesPreservingManualEdits(
        existing: [SubtitleSegment],
        freshTail: [SubtitleSegment],
        anchorTime: TimeInterval,
        protectedIDs: Set<UUID>
    ) -> [SubtitleSegment] {
        var result: [SubtitleSegment] = []
        var protectedSegments: [SubtitleSegment] = []

        for segment in existing {
            if protectedIDs.contains(segment.id) {
                protectedSegments.append(segment)
                result.append(segment)
                continue
            }
            guard !segment.isGap,
                  !segment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            if segment.start < anchorTime - 0.000_1 {
                result.append(segment)
            }
        }

        for candidate in freshTail {
            guard !candidate.isGap,
                  !candidate.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            guard candidate.end > anchorTime else { continue }
            let collidesWithProtected = protectedSegments.contains {
                min($0.end, candidate.end) > max($0.start, candidate.start)
            }
            guard !collidesWithProtected else { continue }
            let collidesWithPrefix = result.contains {
                !protectedIDs.contains($0.id)
                    && $0.start < anchorTime
                    && min($0.end, candidate.end) > max($0.start, candidate.start)
            }
            if collidesWithPrefix && candidate.start < anchorTime {
                continue
            }
            result.append(candidate)
        }

        result.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return result.enumerated().map { offset, segment in
            SubtitleSegment(
                id: segment.id,
                index: offset + 1,
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speaker: segment.speaker,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                isGap: segment.isGap,
                source: segment.source
            )
        }
    }

    /// Merges preserved VAD ranges before `anchorTime` with fresh tail ranges.
    static func mergeVADRanges(
        existing: [WaveformSpeechRange],
        freshTail: [WaveformSpeechRange],
        anchorTime: TimeInterval
    ) -> [WaveformSpeechRange] {
        var merged = existing.filter { $0.end > $0.start && $0.start < anchorTime }
        merged.append(contentsOf: freshTail.filter { $0.end > $0.start && $0.end > anchorTime })
        merged.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }
        var collapsed: [WaveformSpeechRange] = []
        for range in merged {
            if let last = collapsed.last, range.start <= last.end + 0.001 {
                collapsed[collapsed.count - 1] = WaveformSpeechRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                collapsed.append(range)
            }
        }
        return collapsed
    }
}

nonisolated struct AnalysisResumeTranslationPartialItem: Codable, Equatable, Sendable {
    let clientIdentifier: String
    let translatedText: String
}

nonisolated struct AnalysisResumeTranslationCheckpoint: Codable, Equatable, Sendable {
    var sourceRevision: Int
    var sourceLanguageTag: String
    var targetLanguageTags: [String]
    var completedTargetTracks: [SubtitleTranslationTrack]
    var activeTargetLanguageTag: String?
    var activeTargetItems: [AnalysisResumeTranslationPartialItem]
}

nonisolated enum AnalysisResumeRunMode: String, Codable, Equatable, Sendable {
    case combined
    case autoCaptionOnly = "auto_caption_only"
    case cutAnalysisOnly = "cut_analysis_only"
    case vadOnly = "vad_only"
    case speakerOnly = "speaker_only"
    case translationOnly = "translation_only"
}

/// Durable checkpoint for both saved `.finalier` projects and unsaved direct
/// videos (`A3`). Written periodically during analysis and immediately when the
/// OS expires background execution; cleared on completion or explicit user stop.
nonisolated struct AnalysisResumeCheckpoint: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let mediaFingerprint: String
    let isSavedProject: Bool
    let runMode: AnalysisResumeRunMode
    let plannedStages: [AutoCaptionMenuRunStage]
    var completedStages: [AutoCaptionMenuRunStage]
    var activeStage: AutoCaptionMenuRunStage?
    var pendingDeferredCutSubtitleAlignment: Bool
    let fps: Double
    let totalFrames: Int
    let mediaDuration: TimeInterval
    var preferredModelIDRawValue: String?
    /// Tracks whether the user already confirmed cloud STT for this exact media
    /// session so an automatic foreground resume does not re-prompt redundantly.
    var cloudConsentConfirmedForMedia: Bool
    /// Preserved subtitle snapshot from the interrupted run (stable + manual).
    var preservedSubtitles: [SubtitleSegment]
    var protectedSubtitleIDs: [UUID]
    /// Rollback anchors computed using `AnalysisSegmentRollbackPolicy` (-5 units).
    var subtitleRollbackTime: TimeInterval
    var cutAnalysisRollbackAlignedFrame: Int
    var confirmedCutFrames: [Int]
    var manualCutFrames: [Int]
    var vadRollbackTime: TimeInterval
    var completedVADRanges: [WaveformSpeechRange]
    var speakerRollbackTime: TimeInterval
    var translationCheckpoint: AnalysisResumeTranslationCheckpoint?
    var updatedAtEpochSeconds: TimeInterval

    init(
        schemaVersion: Int = Self.currentSchemaVersion,
        mediaFingerprint: String,
        isSavedProject: Bool,
        runMode: AnalysisResumeRunMode,
        plannedStages: [AutoCaptionMenuRunStage],
        completedStages: [AutoCaptionMenuRunStage] = [],
        activeStage: AutoCaptionMenuRunStage? = nil,
        pendingDeferredCutSubtitleAlignment: Bool = false,
        fps: Double,
        totalFrames: Int,
        mediaDuration: TimeInterval,
        preferredModelIDRawValue: String? = nil,
        cloudConsentConfirmedForMedia: Bool = false,
        preservedSubtitles: [SubtitleSegment] = [],
        protectedSubtitleIDs: [UUID] = [],
        subtitleRollbackTime: TimeInterval = 0,
        cutAnalysisRollbackAlignedFrame: Int = 0,
        confirmedCutFrames: [Int] = [],
        manualCutFrames: [Int] = [],
        vadRollbackTime: TimeInterval = 0,
        completedVADRanges: [WaveformSpeechRange] = [],
        speakerRollbackTime: TimeInterval = 0,
        translationCheckpoint: AnalysisResumeTranslationCheckpoint? = nil,
        updatedAtEpochSeconds: TimeInterval = Date().timeIntervalSince1970
    ) {
        self.schemaVersion = schemaVersion
        self.mediaFingerprint = mediaFingerprint
        self.isSavedProject = isSavedProject
        self.runMode = runMode
        self.plannedStages = plannedStages
        self.completedStages = completedStages
        self.activeStage = activeStage
        self.pendingDeferredCutSubtitleAlignment = pendingDeferredCutSubtitleAlignment
        self.fps = fps
        self.totalFrames = totalFrames
        self.mediaDuration = mediaDuration
        self.preferredModelIDRawValue = preferredModelIDRawValue
        self.cloudConsentConfirmedForMedia = cloudConsentConfirmedForMedia
        self.preservedSubtitles = preservedSubtitles
        self.protectedSubtitleIDs = protectedSubtitleIDs
        self.subtitleRollbackTime = subtitleRollbackTime
        self.cutAnalysisRollbackAlignedFrame = cutAnalysisRollbackAlignedFrame
        self.confirmedCutFrames = confirmedCutFrames
        self.manualCutFrames = manualCutFrames
        self.vadRollbackTime = vadRollbackTime
        self.completedVADRanges = completedVADRanges
        self.speakerRollbackTime = speakerRollbackTime
        self.translationCheckpoint = translationCheckpoint
        self.updatedAtEpochSeconds = updatedAtEpochSeconds
    }

    var remainingStages: [AutoCaptionMenuRunStage] {
        let done = Set(completedStages)
        return plannedStages.filter { !done.contains($0) }
    }

    var hasIncompleteWork: Bool {
        !remainingStages.isEmpty || pendingDeferredCutSubtitleAlignment
    }
}

/// Atomic disk store for `AnalysisResumeCheckpoint`, keyed by a SHA-256 digest
/// of either the `.finalier` package path or the direct media fingerprint
/// (file path + size + mtime, or Photos localIdentifier + frame count).
nonisolated final class AnalysisResumeCheckpointStore: @unchecked Sendable {
    static let shared = AnalysisResumeCheckpointStore()

    private let rootURL: URL
    private let fileManager: FileManager
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let rootURL {
            self.rootURL = rootURL
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.rootURL = base.appendingPathComponent("AnalysisResumeCheckpoints", isDirectory: true)
        }
        encoder.outputFormatting = [.sortedKeys]
    }

    static func mediaFingerprint(
        projectURL: URL?,
        videoURL: URL?,
        photoLibraryIdentifier: String?,
        totalFrames: Int
    ) -> String {
        let rawKey: String
        if let projectURL {
            rawKey = "project|\(projectURL.standardizedFileURL.path)"
        } else if let videoURL, videoURL.isFileURL {
            let path = videoURL.standardizedFileURL.path
            let attrs = try? FileManager.default.attributesOfItem(atPath: path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? -1
            let mtime = (attrs?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
            rawKey = "direct_file|\(path)|size=\(size)|mtime_ms=\(Int64((mtime * 1000).rounded()))|frames=\(totalFrames)"
        } else if let photoLibraryIdentifier, !photoLibraryIdentifier.isEmpty {
            rawKey = "direct_photos|\(photoLibraryIdentifier)|frames=\(totalFrames)"
        } else if let videoURL {
            rawKey = "direct_url|\(videoURL.absoluteString)|frames=\(totalFrames)"
        } else {
            rawKey = "unknown|frames=\(totalFrames)"
        }
        return SHA256.hash(data: Data(rawKey.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    func fileURL(for fingerprint: String) -> URL {
        let safe = fingerprint.filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
        return rootURL.appendingPathComponent("\(safe.isEmpty ? "unknown" : safe).json", isDirectory: false)
    }

    func save(_ checkpoint: AnalysisResumeCheckpoint) {
        let target = fileURL(for: checkpoint.mediaFingerprint)
        do {
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
            let data = try encoder.encode(checkpoint)
            try data.write(to: target, options: .atomic)
        } catch {
            AutomationLogger.shared.log(
                "analysis_resume_checkpoint_save_failed",
                fields: [
                    "reason": .string(error.localizedDescription),
                    "status": .string("failed")
                ]
            )
        }
    }

    func load(for fingerprint: String) -> AnalysisResumeCheckpoint? {
        let target = fileURL(for: fingerprint)
        guard fileManager.fileExists(atPath: target.path),
              let data = try? Data(contentsOf: target),
              let decoded = try? decoder.decode(AnalysisResumeCheckpoint.self, from: data),
              decoded.schemaVersion == AnalysisResumeCheckpoint.currentSchemaVersion,
              decoded.hasIncompleteWork else {
            return nil
        }
        return decoded
    }

    /// Only a manual Apple translation retry may recover across a sandbox URL change.
    /// Never restore project state, media authorizations or other analysis stages here.
    func interruptedTranslation(for request: SubtitleTranslationRunRequest) -> AnalysisResumeTranslationCheckpoint? {
        guard request.providerID == .apple,
              let files = try? fileManager.contentsOfDirectory(
                at: rootURL, includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
              ) else { return nil }
        let source = request.normalizedSourceSegments
        guard !source.isEmpty else { return nil }
        let candidates = files.filter { $0.pathExtension == "json" }.map { url in
            (url, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }.sorted { $0.1 > $1.1 }
        for (url, _) in candidates {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                  let saved = try? JSONDecoder().decode(AnalysisResumeCheckpoint.self, from: data),
                  saved.schemaVersion == AnalysisResumeCheckpoint.currentSchemaVersion,
                  saved.isSavedProject, saved.runMode == .translationOnly, saved.hasIncompleteWork,
                  var checkpoint = saved.translationCheckpoint else { continue }
            let original = saved.preservedSubtitles.filter {
                !$0.isGap && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            guard original.count == source.count,
                  zip(original, source).allSatisfy({ $0.0.id == $0.1.id && $0.0.text == $0.1.text })
            else { continue }
            guard checkpoint.completedTargetTracks.count < request.targetLanguageTags.count else { return nil }
            checkpoint.sourceRevision = request.sourceRevision
            return request.verifiedResume(checkpoint)
        }
        return nil
    }

    func clear(for fingerprint: String) {
        let target = fileURL(for: fingerprint)
        guard fileManager.fileExists(atPath: target.path) else { return }
        try? fileManager.removeItem(at: target)
    }

    func clearAll() {
        guard fileManager.fileExists(atPath: rootURL.path) else { return }
        try? fileManager.removeItem(at: rootURL)
    }
}
