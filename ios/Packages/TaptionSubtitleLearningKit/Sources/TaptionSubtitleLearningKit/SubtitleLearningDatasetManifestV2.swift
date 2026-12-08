import CryptoKit
import Foundation

public nonisolated enum SubtitleLearningSTTEngine: String, Codable, CaseIterable, Sendable {
    case whisper
    case deepgram
    case auto
}

/// One recognized word with its time range in seconds, as the engine gave it.
public nonisolated struct SubtitleLearningRawWord: Codable, Equatable, Sendable {
    public let text: String
    public let start: Double
    public let end: Double
    public let prob: Double?

    public init(text: String, start: Double, end: Double, prob: Double? = nil) {
        self.text = text
        self.start = start
        self.end = end
        self.prob = prob
    }
}

/// One (first automatic caption, final edit) pair with its edit history:
/// dataset schema v2 (PERS1201A01 section 4.2). The field names are fixed and
/// shared with the trainer and, later, the relay.
///
/// A pair holds normalized text and metadata only. It never holds audio,
/// a waveform, a thumbnail, a file name or a project path.
public nonisolated struct SubtitleLearningEditPair: Codable, Equatable, Sendable {
    public let id: UUID
    public let sourceID: String
    public let rawText: String
    public let targetText: String
    public let startFrame: Int
    public let endFrame: Int
    public let originalStartFrame: Int?
    public let originalEndFrame: Int?
    public let split: SubtitleLearningDatasetSplit

    /// Identity of the pair, so the same pair is never trained on twice.
    public let pairID: UUID
    /// SHA-256 of the project identifier and a per-user salt. The project
    /// cannot be traced back from it.
    public let projectID: String
    /// BCP-47.
    public let language: String
    public let sttEngine: SubtitleLearningSTTEngine
    public let sttModelVersion: String
    public let avgLogprob: Double?
    public let rawWords: [SubtitleLearningRawWord]
    public let editCount: Int
    public let undoCount: Int
    public let reverted: Bool
    public let editDistance: Int
    public let editRatio: Double
    public let speakerTag: String?
    public let domainTag: String?
    public let glossaryHits: [String]
    public let reviewState: SubtitleLearningNoiseFilter.ReviewState
    public let rejectReason: String?
    /// Length of the editing session that produced the pair. Not in the 4.2
    /// table; 4.3 excludes sessions over 30 minutes and needs the duration.
    public let editSessionSeconds: Double?

    /// `editDistance` and `editRatio` are always derived from the two texts.
    public init(
        id: UUID = UUID(),
        sourceID: String,
        rawText: String,
        targetText: String,
        startFrame: Int,
        endFrame: Int,
        originalStartFrame: Int? = nil,
        originalEndFrame: Int? = nil,
        split: SubtitleLearningDatasetSplit = .train,
        pairID: UUID = UUID(),
        projectID: String,
        language: String,
        sttEngine: SubtitleLearningSTTEngine,
        sttModelVersion: String,
        avgLogprob: Double? = nil,
        rawWords: [SubtitleLearningRawWord] = [],
        editCount: Int,
        undoCount: Int = 0,
        reverted: Bool = false,
        speakerTag: String? = nil,
        domainTag: String? = nil,
        glossaryHits: [String] = [],
        reviewState: SubtitleLearningNoiseFilter.ReviewState = .reviewed,
        rejectReason: String? = nil,
        editSessionSeconds: Double? = nil
    ) {
        let metrics = SubtitleLearningNoiseFilter.editMetrics(rawText: rawText, targetText: targetText)
        self.id = id
        self.sourceID = sourceID
        self.rawText = rawText
        self.targetText = targetText
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.originalStartFrame = originalStartFrame
        self.originalEndFrame = originalEndFrame
        self.split = split
        self.pairID = pairID
        self.projectID = projectID
        self.language = language
        self.sttEngine = sttEngine
        self.sttModelVersion = sttModelVersion
        self.avgLogprob = avgLogprob
        self.rawWords = rawWords
        self.editCount = editCount
        self.undoCount = undoCount
        self.reverted = reverted
        self.editDistance = metrics.distance
        self.editRatio = metrics.ratio
        self.speakerTag = speakerTag
        self.domainTag = domainTag
        self.glossaryHits = glossaryHits
        self.reviewState = reviewState
        self.rejectReason = rejectReason
        self.editSessionSeconds = editSessionSeconds
    }

    /// The project identifier as it may leave the device: hashed with a
    /// per-user random salt of at least 16 bytes. Nil for a shorter salt.
    public static func hashedProjectID(projectID: UUID, salt: Data) -> String? {
        guard salt.count >= 16 else { return nil }
        var hasher = SHA256()
        hasher.update(data: Data(projectID.uuidString.lowercased().utf8))
        hasher.update(data: salt)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// What the noise filter reads from this pair.
    public var evidence: SubtitleLearningNoiseFilter.Evidence {
        .init(
            pairID: pairID,
            rawText: rawText,
            targetText: targetText,
            editCount: editCount,
            undoCount: undoCount,
            reverted: reverted,
            reviewState: reviewState,
            sttEngine: sttEngine.rawValue,
            averageLogProbability: avgLogprob,
            editSessionSeconds: editSessionSeconds,
            rejectReason: rejectReason
        )
    }

    /// The same pair as a schema v1 example, for the rules both schemas share.
    var legacyExample: SubtitleLearningDatasetExample {
        .init(
            id: id,
            sourceID: sourceID,
            rawText: rawText,
            targetText: targetText,
            startFrame: startFrame,
            endFrame: endFrame,
            originalStartFrame: originalStartFrame,
            originalEndFrame: originalEndFrame,
            groundTruth: reviewState == .reviewed ? .reviewed : .weak,
            split: split
        )
    }

    func with(split: SubtitleLearningDatasetSplit, rejectReason: String?) -> SubtitleLearningEditPair {
        .init(
            id: id, sourceID: sourceID, rawText: rawText, targetText: targetText,
            startFrame: startFrame, endFrame: endFrame,
            originalStartFrame: originalStartFrame, originalEndFrame: originalEndFrame,
            split: split, pairID: pairID, projectID: projectID, language: language,
            sttEngine: sttEngine, sttModelVersion: sttModelVersion, avgLogprob: avgLogprob,
            rawWords: rawWords, editCount: editCount, undoCount: undoCount, reverted: reverted,
            speakerTag: speakerTag, domainTag: domainTag, glossaryHits: glossaryHits,
            reviewState: reviewState, rejectReason: rejectReason,
            editSessionSeconds: editSessionSeconds
        )
    }
}

public nonisolated enum SubtitleLearningDatasetV2ValidationError: Error, Equatable, Sendable {
    case invalidSchema
    case invalidProjectID
    case invalidPairLanguage
    case invalidEditHistory
    case editMetricsMismatch
    case invalidRawWords
    case excludedPairInTrainingSplit
    case rejectionWithoutReason
    case rejectedCountMismatch
    case digestMismatch
    case body(SubtitleLearningDatasetValidationError)
}

/// Revision-pinned, tamper-evident dataset of edit pairs (schema v2).
///
/// The schema v1 export (`SubtitleLearningDatasetManifest`) is unchanged and
/// stays the format of the manual Export Dataset button. Nothing writes this
/// manifest automatically yet.
public nonisolated struct SubtitleLearningDatasetManifestV2: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_dataset.v2"

    public let schemaVersion: String
    public let datasetID: UUID
    public let language: String
    public let sourceRevision: Int
    public let examples: [SubtitleLearningEditPair]
    public let sourceKind: SubtitleLearningDatasetSourceKind
    public let mediaFPS: Double?
    public let timebase: SubtitleLearningTimebase
    public let rejectedExampleCount: Int
    public let manifestDigest: String

    /// Builds a manifest from collected pairs. Every pair passes the noise
    /// filter here: an excluded pair is kept, marked `rejected` with its
    /// reason, and never enters a training split. The rest are split by whole
    /// source, as in schema v1.
    public init(
        datasetID: UUID = UUID(),
        language: String,
        sourceRevision: Int,
        pairs: [SubtitleLearningEditPair],
        sourceKind: SubtitleLearningDatasetSourceKind = .currentProject,
        mediaFPS: Double? = nil,
        timebase: SubtitleLearningTimebase = .init()
    ) {
        let ordered = pairs.sorted {
            ($0.sourceID, $0.startFrame, $0.endFrame, $0.pairID.uuidString)
                < ($1.sourceID, $1.startFrame, $1.endFrame, $1.pairID.uuidString)
        }
        let verdicts = SubtitleLearningNoiseFilter.verdicts(language: language, pairs: ordered.map(\.evidence))
        let acceptedSources = Array(Set(zip(ordered, verdicts).filter { $0.1 == nil }.map(\.0.sourceID))).sorted()
        func split(for sourceID: String) -> SubtitleLearningDatasetSplit {
            guard acceptedSources.count >= 3, let index = acceptedSources.firstIndex(of: sourceID) else { return .train }
            return index == 0 ? .test : (index == 1 ? .validation : .train)
        }
        let examples = zip(ordered, verdicts).map { pair, verdict in
            verdict.map { pair.with(split: .rejected, rejectReason: $0.rawValue) }
                ?? pair.with(split: split(for: pair.sourceID), rejectReason: nil)
        }
        self.init(
            datasetID: datasetID, language: language, sourceRevision: sourceRevision,
            examples: examples, sourceKind: sourceKind, mediaFPS: mediaFPS, timebase: timebase,
            rejectedExampleCount: examples.filter { $0.split == .rejected }.count,
            manifestDigest: nil
        )
    }

    init(
        datasetID: UUID,
        schemaVersion: String = Self.schema,
        language: String,
        sourceRevision: Int,
        examples: [SubtitleLearningEditPair],
        sourceKind: SubtitleLearningDatasetSourceKind,
        mediaFPS: Double?,
        timebase: SubtitleLearningTimebase,
        rejectedExampleCount: Int,
        manifestDigest: String?
    ) {
        self.schemaVersion = schemaVersion
        self.datasetID = datasetID
        self.language = language
        self.sourceRevision = sourceRevision
        self.examples = examples
        self.sourceKind = sourceKind
        self.mediaFPS = mediaFPS
        self.timebase = timebase
        self.rejectedExampleCount = rejectedExampleCount
        self.manifestDigest = manifestDigest ?? Self.digest(
            datasetID: datasetID, language: language, sourceRevision: sourceRevision,
            examples: examples, sourceKind: sourceKind, mediaFPS: mediaFPS, timebase: timebase,
            rejectedExampleCount: rejectedExampleCount
        )
    }

    /// The pairs a trainer may learn from.
    public var trainableExamples: [SubtitleLearningEditPair] {
        examples.filter { $0.split != .rejected }
    }

    public var isValid: Bool { (try? validate()) != nil }

    public func validate() throws {
        guard schemaVersion == Self.schema else { throw SubtitleLearningDatasetV2ValidationError.invalidSchema }
        // The rules both schemas share: ids, source ids, text bounds, frame
        // ranges, order, source-disjoint splits, weak rows out of training.
        // A rejected pair sits beside trainable pairs of the same source, so
        // the two groups are checked separately.
        do {
            guard Set(examples.map(\.id)).count == examples.count else {
                throw SubtitleLearningDatasetValidationError.duplicateExampleID
            }
            let rejected = examples.filter { $0.split == .rejected }
            for group in [trainableExamples, rejected] where !group.isEmpty || group == trainableExamples {
                try SubtitleLearningDatasetManifest(
                    datasetID: datasetID, language: language, sourceRevision: sourceRevision,
                    examples: group.map(\.legacyExample), sourceKind: sourceKind,
                    mediaFPS: mediaFPS, timebase: timebase, rejectedExampleCount: rejectedExampleCount
                ).validate()
            }
        } catch let error as SubtitleLearningDatasetValidationError {
            throw SubtitleLearningDatasetV2ValidationError.body(error)
        }
        for pair in examples {
            guard pair.projectID.count == 64,
                  pair.projectID.allSatisfy({ "0123456789abcdef".contains($0) }) else {
                throw SubtitleLearningDatasetV2ValidationError.invalidProjectID
            }
            let pairLanguage = pair.language.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pairLanguage.isEmpty, pairLanguage.count <= 35 else {
                throw SubtitleLearningDatasetV2ValidationError.invalidPairLanguage
            }
            guard pair.editCount >= 0, pair.undoCount >= 0,
                  pair.sttModelVersion.count <= 128,
                  pair.glossaryHits.count <= 256,
                  pair.avgLogprob.map(\.isFinite) ?? true,
                  pair.editSessionSeconds.map({ $0.isFinite && $0 >= 0 }) ?? true else {
                throw SubtitleLearningDatasetV2ValidationError.invalidEditHistory
            }
            let metrics = SubtitleLearningNoiseFilter.editMetrics(rawText: pair.rawText, targetText: pair.targetText)
            guard pair.editDistance == metrics.distance,
                  Self.fixed(pair.editRatio) == Self.fixed(metrics.ratio) else {
                throw SubtitleLearningDatasetV2ValidationError.editMetricsMismatch
            }
            guard pair.rawWords.count <= 4_096,
                  pair.rawWords.allSatisfy({
                      $0.start.isFinite && $0.end.isFinite && $0.start >= 0 && $0.end >= $0.start
                          && ($0.prob.map(\.isFinite) ?? true)
                  }) else {
                throw SubtitleLearningDatasetV2ValidationError.invalidRawWords
            }
            if pair.split == .rejected,
               pair.rejectReason?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
                throw SubtitleLearningDatasetV2ValidationError.rejectionWithoutReason
            }
        }
        // The filter is run again on what was stored: a pair it excludes can
        // never sit in a training split, whatever wrote the file.
        let verdicts = SubtitleLearningNoiseFilter.verdicts(language: language, pairs: examples.map(\.evidence))
        for (pair, verdict) in zip(examples, verdicts) where verdict != nil && pair.split != .rejected {
            throw SubtitleLearningDatasetV2ValidationError.excludedPairInTrainingSplit
        }
        guard rejectedExampleCount == examples.filter({ $0.split == .rejected }).count else {
            throw SubtitleLearningDatasetV2ValidationError.rejectedCountMismatch
        }
        guard manifestDigest == Self.digest(
            datasetID: datasetID, language: language, sourceRevision: sourceRevision,
            examples: examples, sourceKind: sourceKind, mediaFPS: mediaFPS, timebase: timebase,
            rejectedExampleCount: rejectedExampleCount
        ) else {
            throw SubtitleLearningDatasetV2ValidationError.digestMismatch
        }
    }

    // MARK: Digest

    /// SHA-256 of the canonical payload. Every floating-point value is written
    /// as a six-decimal string, so the Mac trainer computes the same bytes.
    public static func digest(
        datasetID: UUID,
        language: String,
        sourceRevision: Int,
        examples: [SubtitleLearningEditPair],
        sourceKind: SubtitleLearningDatasetSourceKind,
        mediaFPS: Double?,
        timebase: SubtitleLearningTimebase,
        rejectedExampleCount: Int
    ) -> String {
        let payload = CanonicalPayload(
            schemaVersion: Self.schema,
            datasetID: datasetID.uuidString,
            language: language,
            sourceRevision: sourceRevision,
            examples: examples.map(CanonicalPair.init),
            sourceKind: sourceKind,
            mediaFPS: mediaFPS.map(fixed),
            timebase: timebase,
            rejectedExampleCount: rejectedExampleCount
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = (try? encoder.encode(payload)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func fixed(_ value: Double) -> String {
        String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private struct CanonicalPayload: Encodable {
        let schemaVersion: String
        let datasetID: String
        let language: String
        let sourceRevision: Int
        let examples: [CanonicalPair]
        let sourceKind: SubtitleLearningDatasetSourceKind
        let mediaFPS: String?
        let timebase: SubtitleLearningTimebase
        let rejectedExampleCount: Int
    }

    private struct CanonicalWord: Encodable {
        let text: String
        let start: String
        let end: String
        let prob: String?
    }

    private struct CanonicalPair: Encodable {
        let id: String
        let sourceID: String
        let rawText: String
        let targetText: String
        let startFrame: Int
        let endFrame: Int
        let originalStartFrame: Int?
        let originalEndFrame: Int?
        let split: SubtitleLearningDatasetSplit
        let pairID: String
        let projectID: String
        let language: String
        let sttEngine: SubtitleLearningSTTEngine
        let sttModelVersion: String
        let avgLogprob: String?
        let rawWords: [CanonicalWord]
        let editCount: Int
        let undoCount: Int
        let reverted: Bool
        let editDistance: Int
        let editRatio: String
        let speakerTag: String?
        let domainTag: String?
        let glossaryHits: [String]
        let reviewState: SubtitleLearningNoiseFilter.ReviewState
        let rejectReason: String?
        let editSessionSeconds: String?

        init(_ pair: SubtitleLearningEditPair) {
            id = pair.id.uuidString
            sourceID = pair.sourceID
            rawText = pair.rawText
            targetText = pair.targetText
            startFrame = pair.startFrame
            endFrame = pair.endFrame
            originalStartFrame = pair.originalStartFrame
            originalEndFrame = pair.originalEndFrame
            split = pair.split
            pairID = pair.pairID.uuidString
            projectID = pair.projectID
            language = pair.language
            sttEngine = pair.sttEngine
            sttModelVersion = pair.sttModelVersion
            avgLogprob = pair.avgLogprob.map(SubtitleLearningDatasetManifestV2.fixed)
            rawWords = pair.rawWords.map {
                CanonicalWord(
                    text: $0.text,
                    start: SubtitleLearningDatasetManifestV2.fixed($0.start),
                    end: SubtitleLearningDatasetManifestV2.fixed($0.end),
                    prob: $0.prob.map(SubtitleLearningDatasetManifestV2.fixed)
                )
            }
            editCount = pair.editCount
            undoCount = pair.undoCount
            reverted = pair.reverted
            editDistance = pair.editDistance
            editRatio = SubtitleLearningDatasetManifestV2.fixed(pair.editRatio)
            speakerTag = pair.speakerTag
            domainTag = pair.domainTag
            glossaryHits = pair.glossaryHits
            reviewState = pair.reviewState
            rejectReason = pair.rejectReason
            editSessionSeconds = pair.editSessionSeconds.map(SubtitleLearningDatasetManifestV2.fixed)
        }
    }
}
