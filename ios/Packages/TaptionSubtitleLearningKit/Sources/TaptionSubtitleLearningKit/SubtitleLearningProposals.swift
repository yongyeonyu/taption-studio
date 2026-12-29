import Foundation

public nonisolated enum SubtitleLearningProposalKind: String, Codable, Sendable {
    case boundaryTiming = "boundary_timing"
    case stylePolicy = "style_policy"
    case llmAdapter = "llm_adapter"
}

/// The package's app-independent canonical cue snapshot. A proposal carries a
/// copy of this value and can therefore be compared against the current
/// document without ever receiving a mutable document reference.
public nonisolated struct SubtitleLearningCueSnapshot: Codable, Equatable, Sendable {
    public let cueID: String
    public let text: String
    public let startFrame: Int
    public let endFrame: Int

    public init(cueID: String, text: String, startFrame: Int, endFrame: Int) {
        self.cueID = cueID
        self.text = text
        self.startFrame = startFrame
        self.endFrame = endFrame
    }

    public init(cueID: UUID, text: String, startFrame: Int, endFrame: Int) {
        self.init(cueID: cueID.uuidString, text: text, startFrame: startFrame, endFrame: endFrame)
    }

    public var id: String { cueID }
}

/// One reviewed, not-yet-applied change. Omitted fields mean “leave the
/// canonical value unchanged”; this makes a boundary-only proposal incapable
/// of silently replacing subtitle text.
public nonisolated struct SubtitleLearningCueChange: Codable, Equatable, Sendable {
    public let cueID: String
    public let text: String?
    public let startFrame: Int?
    public let endFrame: Int?
    public let confidence: Double?

    public init(
        cueID: String,
        text: String? = nil,
        startFrame: Int? = nil,
        endFrame: Int? = nil,
        confidence: Double? = nil
    ) {
        self.cueID = cueID
        self.text = text
        self.startFrame = startFrame
        self.endFrame = endFrame
        self.confidence = confidence
    }

    public init(
        cueID: UUID,
        text: String? = nil,
        startFrame: Int? = nil,
        endFrame: Int? = nil,
        confidence: Double? = nil
    ) {
        self.init(
            cueID: cueID.uuidString,
            text: text,
            startFrame: startFrame,
            endFrame: endFrame,
            confidence: confidence
        )
    }
}

public nonisolated struct SubtitleLearningCanonicalCueSnapshot: Codable, Equatable, Sendable {
    public let generation: UInt64
    public let sourceRevision: Int
    public let cues: [SubtitleLearningCueSnapshot]

    public init(generation: UInt64, sourceRevision: Int, cues: [SubtitleLearningCueSnapshot]) {
        self.generation = generation
        self.sourceRevision = sourceRevision
        self.cues = cues
    }
}

public nonisolated struct SubtitleLearningProposal: Codable, Equatable, Sendable {
    public static let schema = "taption.subtitle_learning_proposal.v1"

    public let schemaVersion: String
    public let proposalID: UUID
    public let generation: UInt64
    public let sourceRevision: Int
    public let language: String
    public let kind: SubtitleLearningProposalKind
    public let sourceCues: [SubtitleLearningCueSnapshot]
    public let cues: [SubtitleLearningCueChange]
    public let artifactID: UUID?

    public init(
        proposalID: UUID = UUID(),
        generation: UInt64,
        sourceRevision: Int,
        language: String,
        kind: SubtitleLearningProposalKind,
        sourceCues: [SubtitleLearningCueSnapshot],
        cues: [SubtitleLearningCueChange],
        artifactID: UUID? = nil,
        schemaVersion: String = Self.schema
    ) {
        self.schemaVersion = schemaVersion
        self.proposalID = proposalID
        self.generation = generation
        self.sourceRevision = sourceRevision
        self.language = language
        self.kind = kind
        self.sourceCues = sourceCues
        self.cues = cues
        self.artifactID = artifactID
    }

    public var proposedCues: [SubtitleLearningCueChange] { cues }
    public var generationID: String { String(generation) }
}

public nonisolated enum SubtitleLearningProposalValidationError: Error, Equatable, Sendable {
    case invalidSchema
    case invalidProposalID
    case invalidGeneration
    case generationMismatch
    case invalidSourceRevision
    case sourceRevisionMismatch
    case invalidLanguage
    case invalidSourceSnapshot
    case sourceSnapshotMismatch
    case emptyProposal
    case noOpProposal
    case duplicateCueID
    case cueOrderMismatch
    case unknownCueID
    case invalidFrameRange
    case emptyCueID
    case emptyText
    case canonicalTextMutation
    case canonicalFrameMutation
    case invalidConfidence
}

/// Validates a proposal without applying it. The source snapshot and document
/// identity must match exactly; the caller still owns the one reviewed
/// document/undo/save transaction after this check succeeds.
public nonisolated enum SubtitleLearningProposalValidator {
    public static func validate(
        proposal: SubtitleLearningProposal,
        against snapshot: SubtitleLearningCanonicalCueSnapshot
    ) throws {
        guard proposal.schemaVersion == SubtitleLearningProposal.schema else {
            throw SubtitleLearningProposalValidationError.invalidSchema
        }
        guard proposal.proposalID != UUID(uuidString: "00000000-0000-0000-0000-000000000000") else {
            throw SubtitleLearningProposalValidationError.invalidProposalID
        }
        guard proposal.generation > 0 else {
            throw SubtitleLearningProposalValidationError.invalidGeneration
        }
        guard proposal.generation == snapshot.generation else {
            throw SubtitleLearningProposalValidationError.generationMismatch
        }
        guard proposal.sourceRevision >= 0 else {
            throw SubtitleLearningProposalValidationError.invalidSourceRevision
        }
        guard proposal.sourceRevision == snapshot.sourceRevision else {
            throw SubtitleLearningProposalValidationError.sourceRevisionMismatch
        }
        guard CustomSubtitlePolicyLanguageKey.normalized(proposal.language) == proposal.language else {
            throw SubtitleLearningProposalValidationError.invalidLanguage
        }
        let sourceOffsets = try validateSourceCues(proposal.sourceCues)
        guard proposal.sourceCues == snapshot.cues else {
            // Preserve diagnostics for an invalid snapshot even on a mismatch.
            _ = try validateSourceCues(snapshot.cues)
            throw SubtitleLearningProposalValidationError.sourceSnapshotMismatch
        }

        guard !proposal.cues.isEmpty else {
            throw SubtitleLearningProposalValidationError.emptyProposal
        }
        guard Set(proposal.cues.lazy.map(\.cueID)).count == proposal.cues.count else {
            throw SubtitleLearningProposalValidationError.duplicateCueID
        }
        var offsets: [Int] = []
        offsets.reserveCapacity(proposal.cues.count)
        for change in proposal.cues {
            guard let offset = sourceOffsets[change.cueID] else {
                throw SubtitleLearningProposalValidationError.unknownCueID
            }
            offsets.append(offset)
        }
        guard zip(offsets, offsets.dropFirst()).allSatisfy({ $0 < $1 }) else {
            throw SubtitleLearningProposalValidationError.cueOrderMismatch
        }
        for (change, offset) in zip(proposal.cues, offsets) {
            guard !change.cueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw SubtitleLearningProposalValidationError.emptyCueID
            }
            if let text = change.text {
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw SubtitleLearningProposalValidationError.emptyText
                }
                if proposal.kind == .boundaryTiming {
                    throw SubtitleLearningProposalValidationError.canonicalTextMutation
                }
            }
            if proposal.kind == .llmAdapter,
               change.startFrame != nil || change.endFrame != nil {
                throw SubtitleLearningProposalValidationError.canonicalFrameMutation
            }
            if proposal.kind == .stylePolicy,
               change.startFrame != nil || change.endFrame != nil {
                throw SubtitleLearningProposalValidationError.canonicalFrameMutation
            }
            if let confidence = change.confidence,
               !confidence.isFinite || !(0...1).contains(confidence) {
                throw SubtitleLearningProposalValidationError.invalidConfidence
            }
            let source = snapshot.cues[offset]
            let start = change.startFrame ?? source.startFrame
            let end = change.endFrame ?? source.endFrame
            guard start >= 0, end > start else {
                throw SubtitleLearningProposalValidationError.invalidFrameRange
            }
            let changesText = change.text.map { $0 != source.text } ?? false
            guard changesText || start != source.startFrame || end != source.endFrame else {
                throw SubtitleLearningProposalValidationError.noOpProposal
            }
        }

        var previousEnd: Int?
        // The validated offsets are strictly increasing. Walk both lists
        // once, checking unchanged neighbours as well as edited cues.
        var next = 0
        for (offset, cue) in snapshot.cues.enumerated() {
            let change: SubtitleLearningCueChange?
            if next < offsets.count, offsets[next] == offset {
                change = proposal.cues[next]
                next += 1
            } else {
                change = nil
            }
            let start = change?.startFrame ?? cue.startFrame
            let end = change?.endFrame ?? cue.endFrame
            guard start >= 0, end > start,
                  previousEnd.map({ start >= $0 }) ?? true else {
                throw SubtitleLearningProposalValidationError.invalidFrameRange
            }
            previousEnd = end
        }
    }

    public static func validate(
        proposal: SubtitleLearningProposal,
        generation: UInt64,
        sourceRevision: Int,
        sourceCues: [SubtitleLearningCueSnapshot]
    ) throws {
        try validate(
            proposal: proposal,
            against: SubtitleLearningCanonicalCueSnapshot(
                generation: generation,
                sourceRevision: sourceRevision,
                cues: sourceCues
            )
        )
    }

    public static func isValid(
        proposal: SubtitleLearningProposal,
        against snapshot: SubtitleLearningCanonicalCueSnapshot
    ) -> Bool {
        (try? validate(proposal: proposal, against: snapshot)) != nil
    }

    fileprivate static func validateSourceCues(
        _ cues: [SubtitleLearningCueSnapshot]
    ) throws -> [String: Int] {
        guard !cues.isEmpty else {
            throw SubtitleLearningProposalValidationError.invalidSourceSnapshot
        }
        var offsets: [String: Int] = [:]
        offsets.reserveCapacity(cues.count)
        for (offset, cue) in cues.enumerated() {
            guard offsets.updateValue(offset, forKey: cue.cueID) == nil else {
                throw SubtitleLearningProposalValidationError.duplicateCueID
            }
        }
        var priorStart: Int?
        var priorEnd: Int?
        for cue in cues {
            guard !cue.cueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw SubtitleLearningProposalValidationError.emptyCueID
            }
            guard !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw SubtitleLearningProposalValidationError.emptyText
            }
            guard cue.startFrame >= 0, cue.endFrame > cue.startFrame,
                  priorStart.map({ cue.startFrame >= $0 }) ?? true,
                  priorEnd.map({ cue.startFrame >= $0 }) ?? true else {
                throw SubtitleLearningProposalValidationError.invalidFrameRange
            }
            priorStart = cue.startFrame
            priorEnd = cue.endFrame
        }
        return offsets
    }
}

/// A boundary request binds every model input to the stable IDs and source
/// frames it was derived from. It is immutable and contains no document/store.
public nonisolated struct SubtitleLearningBoundaryTimingCueInput: Equatable, Sendable {
    public let leftCueID: String
    public let rightCueID: String
    public let input: SubtitleLearningBoundaryTimingRuntimeInput

    public init(
        leftCueID: String,
        rightCueID: String,
        input: SubtitleLearningBoundaryTimingRuntimeInput
    ) {
        self.leftCueID = leftCueID
        self.rightCueID = rightCueID
        self.input = input
    }
}

public enum SubtitleLearningBoundaryTimingProposalRuntime {
    public static func propose(
        model: SubtitleLearningBoundaryTimingModel,
        generation: UInt64,
        sourceRevision: Int,
        language: String,
        sourceCues: [SubtitleLearningCueSnapshot],
        boundaries: [SubtitleLearningBoundaryTimingCueInput],
        artifactID: UUID? = nil
    ) -> SubtitleLearningProposal? {
        guard generation > 0,
              sourceRevision >= 0,
              CustomSubtitlePolicyLanguageKey.normalized(language) == language,
              !boundaries.isEmpty else { return nil }
        let source = SubtitleLearningCanonicalCueSnapshot(
            generation: generation,
            sourceRevision: sourceRevision,
            cues: sourceCues
        )
        guard let indexes = try? SubtitleLearningProposalValidator.validateSourceCues(sourceCues) else {
            return nil
        }
        var generated: [String: (start: Int?, end: Int?, confidence: Double?)] = [:]
        for boundary in boundaries {
            guard let leftIndex = indexes[boundary.leftCueID],
                  indexes[boundary.rightCueID] == leftIndex + 1 else { return nil }
            let left = sourceCues[leftIndex]
            let right = sourceCues[leftIndex + 1]
            guard boundary.input.leftEndFrame == left.endFrame,
                  boundary.input.rightStartFrame == right.startFrame,
                  let prediction = try? model.prediction(for: boundary.input) else {
                return nil
            }
            let frame = prediction.boundaryFrame
            guard frame > left.startFrame, frame <= left.endFrame + max(1, right.startFrame - left.endFrame),
                  frame < right.endFrame else { return nil }
            if frame != left.endFrame {
                var leftChange = generated[boundary.leftCueID] ?? (nil, nil, nil)
                leftChange.end = frame
                generated[boundary.leftCueID] = leftChange
            }
            if frame != right.startFrame {
                var rightChange = generated[boundary.rightCueID] ?? (nil, nil, nil)
                rightChange.start = frame
                generated[boundary.rightCueID] = rightChange
            }
        }
        let orderedChanges = sourceCues.compactMap { cue -> SubtitleLearningCueChange? in
            guard let change = generated[cue.cueID] else { return nil }
            return SubtitleLearningCueChange(
                cueID: cue.cueID,
                startFrame: change.start,
                endFrame: change.end,
                confidence: change.confidence
            )
        }
        let proposal = SubtitleLearningProposal(
            generation: generation,
            sourceRevision: sourceRevision,
            language: language,
            kind: .boundaryTiming,
            sourceCues: sourceCues,
            cues: orderedChanges,
            artifactID: artifactID
        )
        return (try? SubtitleLearningProposalValidator.validate(proposal: proposal, against: source))
            .map { proposal }
    }
}

public typealias BoundaryTimingCueInput = SubtitleLearningBoundaryTimingCueInput
public typealias SubtitleLearningProposalDTO = SubtitleLearningProposal
