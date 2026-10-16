import Foundation

/// A video transition that joins one ordered pair of stable clip identifiers.
///
/// Canonical clips remain non-overlapping. `NLEClipTransitionPlanner` projects
/// the overlap in the frame domain for playback and export without weakening
/// the single-track edit engine's non-overlap invariant.
@frozen
public struct NLEClipTransition: Codable, Equatable, Hashable, Sendable {
    public let leftClipID: String
    public let rightClipID: String
    public let kind: Kind
    public let audioMode: AudioMode
    public let durationFrames: Int

    /// Stable wire identity for a video transition effect.
    ///
    /// This is a value rather than a frozen enum so a project written by a
    /// newer Taption build can still be decoded, inspected and saved by an
    /// older build without discarding the unknown identifier. `allCases`
    /// intentionally exposes only effects implemented by this engine version.
    @frozen
    public struct Kind: RawRepresentable, Codable, CaseIterable,
        Equatable, Hashable, Sendable {
        public let rawValue: String

        public static let dissolve = Self(uncheckedRawValue: "dissolve")
        public static let dipToColor = Self(uncheckedRawValue: "dipToColor")
        public static let linearWipe = Self(uncheckedRawValue: "linearWipe")
        public static let push = Self(uncheckedRawValue: "push")
        public static let slide = Self(uncheckedRawValue: "slide")
        public static let crossZoom = Self(uncheckedRawValue: "crossZoom")
        public static let blurDissolve = Self(uncheckedRawValue: "blurDissolve")
        public static let lumaFade = Self(uncheckedRawValue: "lumaFade")
        public static let circleIris = Self(uncheckedRawValue: "circleIris")
        public static let reveal = Self(uncheckedRawValue: "reveal")
        public static let splitWipe = Self(uncheckedRawValue: "splitWipe")
        public static let boxIris = Self(uncheckedRawValue: "boxIris")
        public static let diagonalWipe = Self(uncheckedRawValue: "diagonalWipe")
        public static let allCases: [Self] = [
            .dissolve,
            .dipToColor,
            .linearWipe,
            .push,
            .slide,
            .crossZoom,
            .blurDissolve,
            .lumaFade,
            .circleIris,
            .reveal,
            .splitWipe,
            .boxIris,
            .diagonalWipe
        ]

        public init?(rawValue: String) {
            guard !rawValue.isEmpty else { return nil }
            self.rawValue = rawValue
        }

        public var isKnown: Bool {
            Self.allCases.contains(self)
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let rawValue = try container.decode(String.self)
            guard let value = Self(rawValue: rawValue) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Transition kind must not be empty."
                )
            }
            self = value
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }

        private init(uncheckedRawValue: String) {
            rawValue = uncheckedRawValue
        }
    }

    /// Stable wire identity for the transition's audio treatment.
    /// Unknown values survive round trips and deterministically render as
    /// `.none` until a future engine version implements them.
    @frozen
    public struct AudioMode: RawRepresentable, Codable, CaseIterable,
        Equatable, Hashable, Sendable {
        public let rawValue: String

        public static let none = Self(uncheckedRawValue: "none")
        public static let equalPower = Self(uncheckedRawValue: "equalPower")
        public static let allCases: [Self] = [.none, .equalPower]

        public init?(rawValue: String) {
            guard !rawValue.isEmpty else { return nil }
            self.rawValue = rawValue
        }

        public var isKnown: Bool {
            Self.allCases.contains(self)
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let rawValue = try container.decode(String.self)
            guard let value = Self(rawValue: rawValue) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Transition audio mode must not be empty."
                )
            }
            self = value
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }

        private init(uncheckedRawValue: String) {
            rawValue = uncheckedRawValue
        }
    }

    public init(
        leftClipID: String,
        rightClipID: String,
        kind: Kind = .dissolve,
        audioMode: AudioMode = .none,
        durationFrames: Int
    ) {
        self.leftClipID = leftClipID
        self.rightClipID = rightClipID
        self.kind = kind
        self.audioMode = audioMode
        self.durationFrames = durationFrames
    }

    public var pair: NLEClipTransitionPair {
        NLEClipTransitionPair(leftClipID: leftClipID, rightClipID: rightClipID)
    }

    public func replacing(
        kind: Kind? = nil,
        audioMode: AudioMode? = nil,
        durationFrames: Int? = nil
    ) -> Self {
        Self(
            leftClipID: leftClipID,
            rightClipID: rightClipID,
            kind: kind ?? self.kind,
            audioMode: audioMode ?? self.audioMode,
            durationFrames: durationFrames ?? self.durationFrames
        )
    }
}

@frozen
public struct NLEClipTransitionPair: Codable, Equatable, Hashable, Sendable {
    public let leftClipID: String
    public let rightClipID: String

    public init(leftClipID: String, rightClipID: String) {
        self.leftClipID = leftClipID
        self.rightClipID = rightClipID
    }
}

@frozen
public struct NLEProjectedTimelineClip: Equatable, Hashable, Sendable {
    public let clip: NLETimelineClip
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int

    public init(
        clip: NLETimelineClip,
        timelineStartFrame: Int,
        timelineEndFrame: Int
    ) {
        self.clip = clip
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = timelineEndFrame
    }

    public var timelineFrameCount: Int {
        max(0, timelineEndFrame - timelineStartFrame)
    }
}

@frozen
public struct NLEClipTransitionOverlap: Equatable, Hashable, Sendable {
    public let transition: NLEClipTransition
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int
    public let editPointFrame: Int
    public let leftSideFrameCount: Int
    public let rightSideFrameCount: Int

    public init(
        transition: NLEClipTransition,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        editPointFrame: Int,
        leftSideFrameCount: Int,
        rightSideFrameCount: Int
    ) {
        self.transition = transition
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = timelineEndFrame
        self.editPointFrame = editPointFrame
        self.leftSideFrameCount = leftSideFrameCount
        self.rightSideFrameCount = rightSideFrameCount
    }

    public var durationFrames: Int {
        max(0, timelineEndFrame - timelineStartFrame)
    }
}

@frozen
public struct NLEClipTransitionProjection: Equatable, Sendable {
    public let clips: [NLEProjectedTimelineClip]
    public let overlaps: [NLEClipTransitionOverlap]
    public let acceptedTransitions: [NLEClipTransition]
    /// Well-formed adjacent-pair records whose effect identity is newer than
    /// this engine. They are retained for persistence but project as hard cuts.
    public let unsupportedTransitions: [NLEClipTransition]
    public let rejectedTransitions: [NLEClipTransition]
    public let totalFrames: Int

    public init(
        clips: [NLEProjectedTimelineClip],
        overlaps: [NLEClipTransitionOverlap],
        acceptedTransitions: [NLEClipTransition],
        unsupportedTransitions: [NLEClipTransition] = [],
        rejectedTransitions: [NLEClipTransition],
        totalFrames: Int
    ) {
        self.clips = clips
        self.overlaps = overlaps
        self.acceptedTransitions = acceptedTransitions
        self.unsupportedTransitions = unsupportedTransitions
        self.rejectedTransitions = rejectedTransitions
        self.totalFrames = totalFrames
    }

    /// Every valid record that may be written back to the project. Unsupported
    /// effects stay here without affecting overlap geometry or total length.
    public var retainedTransitions: [NLEClipTransition] {
        let orderByClipID = Dictionary(
            clips.enumerated().map {
                ($0.element.clip.id, $0.offset)
            },
            uniquingKeysWith: { first, _ in first }
        )
        return (acceptedTransitions + unsupportedTransitions).sorted {
            lhs, rhs in
            let lhsOrder = orderByClipID[lhs.leftClipID] ?? Int.max
            let rhsOrder = orderByClipID[rhs.leftClipID] ?? Int.max
            if lhsOrder != rhsOrder { return lhsOrder < rhsOrder }
            if lhs.leftClipID != rhs.leftClipID {
                return lhs.leftClipID < rhs.leftClipID
            }
            return lhs.rightClipID < rhs.rightClipID
        }
    }
}

@frozen
public struct NLEClipTransitionMutation: Equatable, Sendable {
    public let transitions: [NLEClipTransition]
    public let appliedTransition: NLEClipTransition?
    public let maximumDurationFrames: Int
    public let wasClamped: Bool

    public init(
        transitions: [NLEClipTransition],
        appliedTransition: NLEClipTransition?,
        maximumDurationFrames: Int,
        wasClamped: Bool
    ) {
        self.transitions = transitions
        self.appliedTransition = appliedTransition
        self.maximumDurationFrames = maximumDurationFrames
        self.wasClamped = wasClamped
    }
}

@frozen
public struct NLETransitionSubtitleSplit: Equatable, Hashable, Sendable {
    public let firstRange: Range<Int>
    public let secondRange: Range<Int>

    public init(firstRange: Range<Int>, secondRange: Range<Int>) {
        self.firstRange = firstRange
        self.secondRange = secondRange
    }
}

public enum NLEClipTransitionPlanner {
    /// Produces an overlap-only presentation timeline from canonical,
    /// non-overlapping video clips. Invalid, duplicate, non-adjacent or
    /// over-budget records are rejected rather than changing canonical clips.
    public static func project(
        clips: [NLETimelineClip],
        transitions: [NLEClipTransition]
    ) -> NLEClipTransitionProjection {
        project(
            clips: clips,
            transitions: transitions,
            detailsByPair: [:]
        )
    }

    /// Projects transitions using validated versioned placement details. A
    /// missing details record preserves the legacy centered split; an invalid
    /// or unsupported record is retained as a hard cut.
    public static func project(
        clips: [NLETimelineClip],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails]
    ) -> NLEClipTransitionProjection {
        let orderedClips = clips
            .filter(\.isVideo)
            .sorted(by: canonicalOrder)
        guard !orderedClips.isEmpty else {
            return NLEClipTransitionProjection(
                clips: [],
                overlaps: [],
                acceptedTransitions: [],
                rejectedTransitions: transitions,
                totalFrames: 0
            )
        }
        guard Set(orderedClips.map(\.id)).count == orderedClips.count else {
            var cursor = 0
            let projectedClips = orderedClips.map { clip -> NLEProjectedTimelineClip in
                let start = cursor
                cursor += clip.timelineFrameCount
                return NLEProjectedTimelineClip(
                    clip: clip,
                    timelineStartFrame: start,
                    timelineEndFrame: cursor
                )
            }
            return NLEClipTransitionProjection(
                clips: projectedClips,
                overlaps: [],
                acceptedTransitions: [],
                rejectedTransitions: transitions,
                totalFrames: cursor
            )
        }

        let adjacency = adjacencyIndex(orderedClips)
        var transitionByPair: [NLEClipTransitionPair: NLEClipTransition] = [:]
        var resolvedDetailsByPair:
            [NLEClipTransitionPair: NLEResolvedClipTransitionDetails] = [:]
        var unsupportedByPair: [NLEClipTransitionPair: NLEClipTransition] = [:]
        var rejected: [NLEClipTransition] = []
        for transition in transitions {
            guard transition.durationFrames > 0,
                  adjacency[transition.pair] != nil,
                  transitionByPair[transition.pair] == nil,
                  unsupportedByPair[transition.pair] == nil else {
                rejected.append(transition)
                continue
            }
            guard transition.kind.isKnown else {
                unsupportedByPair[transition.pair] = transition
                continue
            }
            let resolvedDetails = NLEClipTransitionDetailsResolver.resolve(
                detailsByPair[transition.pair],
                for: transition
            )
            guard resolvedDetails.isExecutable else {
                unsupportedByPair[transition.pair] = transition
                continue
            }
            transitionByPair[transition.pair] = transition
            resolvedDetailsByPair[transition.pair] = resolvedDetails
        }

        // Validate the whole chain before projecting it. For corrupt external
        // data, keep earlier transitions and reject only the first record that
        // would oversubscribe either adjacent clip.
        var usedFramesByClipID: [String: Int] = [:]
        var acceptedByPair: [NLEClipTransitionPair: NLEClipTransition] = [:]
        for index in orderedClips.indices.dropFirst() {
            let left = orderedClips[index - 1]
            let right = orderedClips[index]
            let pair = NLEClipTransitionPair(leftClipID: left.id, rightClipID: right.id)
            guard let transition = transitionByPair[pair] else { continue }
            let leftAvailable = max(0, left.timelineFrameCount - (usedFramesByClipID[left.id] ?? 0))
            let rightAvailable = max(0, right.timelineFrameCount - (usedFramesByClipID[right.id] ?? 0))
            guard transition.durationFrames <= min(leftAvailable, rightAvailable) else {
                rejected.append(transition)
                continue
            }
            acceptedByPair[pair] = transition
            usedFramesByClipID[left.id, default: 0] += transition.durationFrames
            usedFramesByClipID[right.id, default: 0] += transition.durationFrames
        }

        var projectedClips: [NLEProjectedTimelineClip] = []
        projectedClips.reserveCapacity(orderedClips.count)
        var overlaps: [NLEClipTransitionOverlap] = []
        overlaps.reserveCapacity(acceptedByPair.count)
        var cursor = 0

        for index in orderedClips.indices {
            let clip = orderedClips[index]
            if index > 0 {
                let previous = orderedClips[index - 1]
                let pair = NLEClipTransitionPair(
                    leftClipID: previous.id,
                    rightClipID: clip.id
                )
                cursor -= acceptedByPair[pair]?.durationFrames ?? 0
            }
            let start = cursor
            let end = start + clip.timelineFrameCount
            projectedClips.append(
                NLEProjectedTimelineClip(
                    clip: clip,
                    timelineStartFrame: start,
                    timelineEndFrame: end
                )
            )
            cursor = end
        }

        let projectedByID = Dictionary(uniqueKeysWithValues: projectedClips.map { ($0.clip.id, $0) })
        for index in orderedClips.indices.dropFirst() {
            let left = orderedClips[index - 1]
            let right = orderedClips[index]
            let pair = NLEClipTransitionPair(leftClipID: left.id, rightClipID: right.id)
            guard let transition = acceptedByPair[pair],
                  let projectedLeft = projectedByID[left.id],
                  let projectedRight = projectedByID[right.id] else {
                continue
            }
            let start = projectedRight.timelineStartFrame
            let end = projectedLeft.timelineEndFrame
            let resolvedDetails = resolvedDetailsByPair[pair]
                ?? NLEClipTransitionDetailsResolver.resolve(nil, for: transition)
            let leftSide = resolvedDetails.details.framesBeforeEditPoint
            let rightSide = resolvedDetails.details.framesAfterEditPoint
            overlaps.append(
                NLEClipTransitionOverlap(
                    transition: transition,
                    timelineStartFrame: start,
                    timelineEndFrame: end,
                    editPointFrame: start + leftSide,
                    leftSideFrameCount: leftSide,
                    rightSideFrameCount: rightSide
                )
            )
        }

        let accepted = orderedClips.indices.dropFirst().compactMap { index -> NLEClipTransition? in
            acceptedByPair[
                NLEClipTransitionPair(
                    leftClipID: orderedClips[index - 1].id,
                    rightClipID: orderedClips[index].id
                )
            ]
        }
        let unsupported = orderedClips.indices.dropFirst().compactMap {
            index -> NLEClipTransition? in
            unsupportedByPair[
                NLEClipTransitionPair(
                    leftClipID: orderedClips[index - 1].id,
                    rightClipID: orderedClips[index].id
                )
            ]
        }
        return NLEClipTransitionProjection(
            clips: projectedClips,
            overlaps: overlaps,
            acceptedTransitions: accepted,
            unsupportedTransitions: unsupported,
            rejectedTransitions: rejected,
            totalFrames: max(0, cursor)
        )
    }

    /// Inserts, replaces, or removes exactly one adjacent-pair transition while
    /// preserving every other valid transition. A new or increased duration is
    /// clamped to the unused head/tail budget of its two clips.
    public static func upserting(
        _ requested: NLEClipTransition?,
        for pair: NLEClipTransitionPair,
        in transitions: [NLEClipTransition],
        clips: [NLETimelineClip]
    ) -> NLEClipTransitionMutation {
        let orderedClips = clips.filter(\.isVideo).sorted(by: canonicalOrder)
        guard Set(orderedClips.map(\.id)).count == orderedClips.count else {
            return NLEClipTransitionMutation(
                transitions: transitions,
                appliedTransition: nil,
                maximumDurationFrames: 0,
                wasClamped: requested != nil
            )
        }
        let adjacency = adjacencyIndex(orderedClips)
        guard let rightIndex = adjacency[pair] else {
            return NLEClipTransitionMutation(
                transitions: transitions,
                appliedTransition: nil,
                maximumDurationFrames: 0,
                wasClamped: requested != nil
            )
        }
        let left = orderedClips[rightIndex - 1]
        let right = orderedClips[rightIndex]
        let others = transitions.filter { $0.pair != pair }
        // Only accepted neighboring records may consume head/tail budget. A
        // stale, non-adjacent or otherwise corrupt record must not shrink (or,
        // with a negative duration, expand) the duration available to the
        // requested transition.
        let otherProjection = project(
            clips: orderedClips,
            transitions: others
        )
        let validOthers = otherProjection.acceptedTransitions
        let unsupportedOthers = otherProjection.unsupportedTransitions
        let incomingToLeft = validOthers.first {
            $0.rightClipID == left.id
        }?.durationFrames ?? 0
        let outgoingFromRight = validOthers.first {
            $0.leftClipID == right.id
        }?.durationFrames ?? 0
        let maximum = max(
            0,
            min(
                left.timelineFrameCount - incomingToLeft,
                right.timelineFrameCount - outgoingFromRight
            )
        )

        guard let requested, requested.durationFrames > 0, maximum > 0 else {
            return NLEClipTransitionMutation(
                transitions: orderedTransitions(
                    validOthers + unsupportedOthers,
                    clips: orderedClips
                ),
                appliedTransition: nil,
                maximumDurationFrames: maximum,
                wasClamped: requested?.durationFrames ?? 0 > maximum
            )
        }
        guard requested.kind.isKnown else {
            let retainedRequest = NLEClipTransition(
                leftClipID: pair.leftClipID,
                rightClipID: pair.rightClipID,
                kind: requested.kind,
                audioMode: requested.audioMode,
                durationFrames: requested.durationFrames
            )
            return NLEClipTransitionMutation(
                transitions: orderedTransitions(
                    validOthers + unsupportedOthers + [retainedRequest],
                    clips: orderedClips
                ),
                appliedTransition: retainedRequest,
                maximumDurationFrames: maximum,
                wasClamped: false
            )
        }
        let applied = NLEClipTransition(
            leftClipID: pair.leftClipID,
            rightClipID: pair.rightClipID,
            kind: requested.kind,
            audioMode: requested.audioMode,
            durationFrames: min(requested.durationFrames, maximum)
        )
        return NLEClipTransitionMutation(
            transitions: orderedTransitions(
                validOthers + unsupportedOthers + [applied],
                clips: orderedClips
            ),
            appliedTransition: applied,
            maximumDurationFrames: maximum,
            wasClamped: applied.durationFrames != requested.durationFrames
        )
    }

    /// Returns transition records whose ordered pair is no longer adjacent in
    /// `reorderedClipIDs`. Reversal is invalid because transition direction is
    /// part of the stable pair identity.
    public static func transitionsInvalidated(
        by reorderedClipIDs: [String],
        transitions: [NLEClipTransition]
    ) -> [NLEClipTransition] {
        guard reorderedClipIDs.count > 1 else { return transitions }
        let adjacentPairs = Set(reorderedClipIDs.indices.dropFirst().map { index in
            NLEClipTransitionPair(
                leftClipID: reorderedClipIDs[index - 1],
                rightClipID: reorderedClipIDs[index]
            )
        })
        return transitions.filter { !adjacentPairs.contains($0.pair) }
    }

    public static func retainingValidTransitions(
        afterReorderingTo reorderedClipIDs: [String],
        transitions: [NLEClipTransition]
    ) -> [NLEClipTransition] {
        let invalid = Set(transitionsInvalidated(
            by: reorderedClipIDs,
            transitions: transitions
        ))
        return transitions.filter { !invalid.contains($0) }
    }

    /// Splits only a subtitle that crosses the visible transition midpoint.
    /// The half-open ranges meet at one frame boundary, so the same cue is never
    /// displayed twice. The caller copies text and metadata to both segments.
    public static func subtitleSplit(
        range: Range<Int>,
        atEditPoint editPointFrame: Int
    ) -> NLETransitionSubtitleSplit? {
        guard range.lowerBound < editPointFrame,
              editPointFrame < range.upperBound else {
            return nil
        }
        return NLETransitionSubtitleSplit(
            firstRange: range.lowerBound..<editPointFrame,
            secondRange: editPointFrame..<range.upperBound
        )
    }

    private static func adjacencyIndex(
        _ clips: [NLETimelineClip]
    ) -> [NLEClipTransitionPair: Int] {
        guard clips.count > 1 else { return [:] }
        return Dictionary(uniqueKeysWithValues: clips.indices.dropFirst().map { index in
            (
                NLEClipTransitionPair(
                    leftClipID: clips[index - 1].id,
                    rightClipID: clips[index].id
                ),
                index
            )
        })
    }

    private static func orderedTransitions(
        _ transitions: [NLEClipTransition],
        clips: [NLETimelineClip]
    ) -> [NLEClipTransition] {
        let indexByID = Dictionary(
            clips.enumerated().map { ($1.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return transitions.sorted { lhs, rhs in
            let leftIndex = indexByID[lhs.leftClipID] ?? Int.max
            let rightIndex = indexByID[rhs.leftClipID] ?? Int.max
            if leftIndex == rightIndex {
                if lhs.leftClipID == rhs.leftClipID {
                    return lhs.rightClipID < rhs.rightClipID
                }
                return lhs.leftClipID < rhs.leftClipID
            }
            return leftIndex < rightIndex
        }
    }

    private static func canonicalOrder(
        _ lhs: NLETimelineClip,
        _ rhs: NLETimelineClip
    ) -> Bool {
        if lhs.trackOrder != rhs.trackOrder {
            return lhs.trackOrder < rhs.trackOrder
        }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.order != rhs.order {
            return lhs.order < rhs.order
        }
        return lhs.id < rhs.id
    }
}
