import Foundation

public enum NLEClipEditProjectionCacheFailure: Error, Equatable, Sendable {
    case invalidClipSet
    case invalidPermutation
    case invalidSubtitleRange
    case frameOverflow
}

public struct NLEClipEditProjectionMaterialization: Equatable, Sendable {
    public let clips: [NLETimelineClip]
    public let subtitles: [NLEClipEditSubtitleSlice]
    public let transitions: [NLEClipTransition]
    public let transitionDetails: [NLEClipTransitionDetails]

    public init(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = []
    ) {
        self.clips = clips
        self.subtitles = subtitles
        self.transitions = transitions
        self.transitionDetails = transitionDetails
    }
}

/// Immutable frame-only projection prepared once for a Clip Edit document.
///
/// The value stores the stable video slots and source-local subtitle pieces
/// needed to materialize any valid permutation in linear passes. It contains no
/// UI, URL, media, player, Undo or persistence state and is safe to serialize as
/// a rebuildable project cache.
public struct NLEClipEditProjectionCache: Codable, Equatable, Sendable {
    private struct ClipRecord: Codable, Equatable, Sendable {
        let id: String
        let trackID: String
        let trackType: String
        let trackOrder: Int
        let order: Int
        let timelineStartFrame: Int
        let timelineEndFrame: Int
        let sourceStartFrame: Int
        let sourceEndFrame: Int
        let sourceMediaFrameCount: Int
        let sourceFPS: Double
        let sourceInstanceID: String
        let isVideo: Bool
        /// A tombstone survives a projection round trip (FEAT-027 step 2).
        ///
        /// Decoded with `decodeIfPresent ?? false` rather than the synthesized
        /// decoder, because archives written before engine 01.30.00 have no such
        /// key and every clip in them was footage. Defaulting a missing key to
        /// `true` would resurrect the opposite bug — a whole timeline of
        /// tombstones — so the fallback direction is load-bearing, not cosmetic.
        let isDeleted: Bool

        init(_ clip: NLETimelineClip) {
            id = clip.id
            trackID = clip.trackID
            trackType = clip.trackType
            trackOrder = clip.trackOrder
            order = clip.order
            timelineStartFrame = clip.timelineStartFrame
            timelineEndFrame = clip.timelineEndFrame
            sourceStartFrame = clip.sourceStartFrame
            sourceEndFrame = clip.sourceEndFrame
            sourceMediaFrameCount = clip.sourceMediaFrameCount
            sourceFPS = clip.sourceFPS
            sourceInstanceID = clip.sourceInstanceID
            isVideo = clip.isVideo
            isDeleted = clip.isDeleted
        }

        private enum CodingKeys: String, CodingKey {
            case id, trackID, trackType, trackOrder, order
            case timelineStartFrame, timelineEndFrame
            case sourceStartFrame, sourceEndFrame, sourceMediaFrameCount, sourceFPS
            case sourceInstanceID, isVideo, isDeleted
        }

        /// Written out by hand only because of the `isDeleted` fallback; every
        /// other field decodes exactly as the synthesized version would, and
        /// `encode(to:)` stays synthesized.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            trackID = try container.decode(String.self, forKey: .trackID)
            trackType = try container.decode(String.self, forKey: .trackType)
            trackOrder = try container.decode(Int.self, forKey: .trackOrder)
            order = try container.decode(Int.self, forKey: .order)
            timelineStartFrame = try container.decode(Int.self, forKey: .timelineStartFrame)
            timelineEndFrame = try container.decode(Int.self, forKey: .timelineEndFrame)
            sourceStartFrame = try container.decode(Int.self, forKey: .sourceStartFrame)
            sourceEndFrame = try container.decode(Int.self, forKey: .sourceEndFrame)
            sourceMediaFrameCount = try container.decode(Int.self, forKey: .sourceMediaFrameCount)
            sourceFPS = try container.decode(Double.self, forKey: .sourceFPS)
            sourceInstanceID = try container.decode(String.self, forKey: .sourceInstanceID)
            isVideo = try container.decode(Bool.self, forKey: .isVideo)
            isDeleted = try container.decodeIfPresent(Bool.self, forKey: .isDeleted) ?? false
        }

        var value: NLETimelineClip {
            NLETimelineClip(
                id: id,
                trackID: trackID,
                trackType: trackType,
                trackOrder: trackOrder,
                order: order,
                timelineStartFrame: timelineStartFrame,
                timelineEndFrame: timelineEndFrame,
                sourceStartFrame: sourceStartFrame,
                sourceEndFrame: sourceEndFrame,
                sourceMediaFrameCount: sourceMediaFrameCount,
                sourceFPS: sourceFPS,
                sourceInstanceID: sourceInstanceID,
                isVideo: isVideo,
                isDeleted: isDeleted
            )
        }
    }

    private struct SubtitleRecord: Codable, Equatable, Sendable {
        let id: UUID
        let sourceSubtitleID: UUID
        let startFrame: Int
        let endFrame: Int

        init(_ subtitle: NLEClipEditSubtitleSlice) {
            id = subtitle.id
            sourceSubtitleID = subtitle.sourceSubtitleID
            startFrame = subtitle.startFrame
            endFrame = subtitle.endFrame
        }

        var value: NLEClipEditSubtitleSlice {
            NLEClipEditSubtitleSlice(
                id: id,
                sourceSubtitleID: sourceSubtitleID,
                startFrame: startFrame,
                endFrame: endFrame
            )
        }
    }

    private struct SubtitlePiece: Codable, Equatable, Sendable {
        let id: UUID
        let sourceSubtitleID: UUID
        let ownerClipID: String?
        let startFrame: Int
        let endFrame: Int
    }

    private struct Archive: Codable, Equatable, Sendable {
        let sourceClips: [ClipRecord]
        let sourceSubtitles: [SubtitleRecord]
        let sourceTransitions: [NLEClipTransition]
        let sourceTransitionDetails: [NLEClipTransitionDetails]?
        let subtitlePieces: [SubtitlePiece]
        let timelineFPS: Double
    }

    private let sourceClips: [NLETimelineClip]
    private let orderedVideoClips: [NLETimelineClip]
    private let sourceSubtitles: [NLEClipEditSubtitleSlice]
    private let sourceTransitions: [NLEClipTransition]
    private let sourceTransitionDetails: [NLEClipTransitionDetails]
    private let subtitlePieces: [SubtitlePiece]
    private let videoIndexByID: [String: Int]
    private let slotOrders: [Int]
    private let slotGaps: [Int]
    private let firstTimelineStartFrame: Int
    private let timelineFPS: Double
    private let containsOnlyVideo: Bool

    public var sourceClipIDs: [String] { orderedVideoClips.map(\.id) }
    public var clipCount: Int { orderedVideoClips.count }
    public var subtitleCount: Int { sourceSubtitles.count }
    public var subtitlePieceCount: Int { subtitlePieces.count }
    public var transitionCount: Int { sourceTransitions.count }
    public var transitionDetailCount: Int { sourceTransitionDetails.count }
    public var sourceTotalFrames: Int {
        max(
            sourceClips.map(\.timelineEndFrame).max() ?? 0,
            sourceSubtitles.map(\.endFrame).max() ?? 0
        )
    }

    var normalizedSourceSubtitles: [NLEClipEditSubtitleSlice] { sourceSubtitles }

    public init?(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        timelineFPS: Double
    ) {
        let orderedVideo = clips.filter(\.isVideo).sorted(by: Self.timelineOrder)
        guard !orderedVideo.isEmpty,
              Set(clips.map(\.id)).count == clips.count,
              let first = orderedVideo.first,
              orderedVideo.allSatisfy({ clip in
                  clip.trackIdentity == first.trackIdentity
                      && clip.timelineStartFrame >= 0
                      && clip.timelineEndFrame > clip.timelineStartFrame
                      && clip.sourceStartFrame >= 0
                      && clip.sourceEndFrame >= clip.sourceStartFrame
                      && clip.sourceFPS.isFinite
                      && clip.sourceFPS > 0
              }),
              zip(orderedVideo, orderedVideo.dropFirst()).allSatisfy({ pair in
                  pair.0.timelineEndFrame <= pair.1.timelineStartFrame
              }),
              subtitles.allSatisfy({ subtitle in
                  subtitle.startFrame >= 0 && subtitle.endFrame > subtitle.startFrame
              }),
              NLEClipTransitionDetailsResolver.validatedIndex(
                  transitionDetails,
                  matching: transitions
              ) != nil else {
            return nil
        }

        let normalizedSubtitles = Self.normalizeIdentities(subtitles)
        let pieces = Self.makeSubtitlePieces(
            subtitles: normalizedSubtitles,
            orderedVideoClips: orderedVideo
        )
        sourceClips = clips
        orderedVideoClips = orderedVideo
        sourceSubtitles = normalizedSubtitles
        sourceTransitions = transitions
        sourceTransitionDetails = Self.retainedDetails(
            transitionDetails,
            for: transitions
        )
        subtitlePieces = pieces
        videoIndexByID = Dictionary(
            uniqueKeysWithValues: orderedVideo.enumerated().map {
                ($0.element.id, $0.offset)
            }
        )
        slotOrders = orderedVideo.map(\.order)
        slotGaps = zip(orderedVideo, orderedVideo.dropFirst()).map { previous, next in
            max(0, next.timelineStartFrame - previous.timelineEndFrame)
        }
        firstTimelineStartFrame = first.timelineStartFrame
        self.timelineFPS = timelineFPS.isFinite && timelineFPS > 0 ? timelineFPS : 30
        containsOnlyVideo = clips.allSatisfy(\.isVideo)
    }

    public func matches(
        clips: [NLETimelineClip],
        subtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        timelineFPS: Double
    ) -> Bool {
        let normalizedFPS = timelineFPS.isFinite && timelineFPS > 0
            ? timelineFPS
            : 30
        guard NLEClipTransitionDetailsResolver.validatedIndex(
            transitionDetails,
            matching: transitions
        ) != nil else {
            return false
        }
        return sourceClips == clips
            && (sourceSubtitles == subtitles || sourceSubtitles == Self.normalizeIdentities(subtitles))
            && sourceTransitions == transitions
            && sourceTransitionDetails == Self.retainedDetails(
                transitionDetails,
                for: transitions
            )
            && self.timelineFPS == normalizedFPS
    }

    public func materialize(
        orderedClipIDs: [String]
    ) -> Result<NLEClipEditProjectionMaterialization, NLEClipEditProjectionCacheFailure> {
        guard orderedClipIDs.count == orderedVideoClips.count else {
            return .failure(.invalidPermutation)
        }

        // A slot per source both validates the permutation and maps each
        // subtitle piece back to its moved owner without copying the clips.
        var slotBySource = Array(repeating: -1, count: orderedVideoClips.count)
        var reorderedVideo: [NLETimelineClip] = []
        reorderedVideo.reserveCapacity(orderedClipIDs.count)
        var cursor = firstTimelineStartFrame
        for (slotIndex, clipID) in orderedClipIDs.enumerated() {
            guard let sourceIndex = videoIndexByID[clipID], slotBySource[sourceIndex] == -1 else {
                return .failure(.invalidPermutation)
            }
            slotBySource[sourceIndex] = slotIndex
            let source = orderedVideoClips[sourceIndex]
            let (endFrame, endOverflow) = cursor.addingReportingOverflow(
                max(1, source.timelineFrameCount)
            )
            guard !endOverflow else { return .failure(.frameOverflow) }
            reorderedVideo.append(source.remapped(
                order: slotOrders[slotIndex],
                timelineStartFrame: cursor,
                timelineEndFrame: endFrame
            ))
            cursor = endFrame
            if slotGaps.indices.contains(slotIndex) {
                let (nextCursor, gapOverflow) = cursor.addingReportingOverflow(
                    slotGaps[slotIndex]
                )
                guard !gapOverflow else { return .failure(.frameOverflow) }
                cursor = nextCursor
            }
        }

        let clips: [NLETimelineClip]
        if containsOnlyVideo {
            clips = reorderedVideo
        } else {
            clips = sourceClips.map { clip in
                guard let index = videoIndexByID[clip.id] else { return clip }
                return reorderedVideo[slotBySource[index]]
            }.sorted(by: Self.canonicalTimelineOrder)
        }

        var subtitles: [NLEClipEditSubtitleSlice] = []
        subtitles.reserveCapacity(subtitlePieces.count)
        for piece in subtitlePieces {
            let start: Int
            let end: Int
            if let ownerClipID = piece.ownerClipID,
               let sourceIndex = videoIndexByID[ownerClipID] {
                let clip = reorderedVideo[slotBySource[sourceIndex]]
                let (mappedStart, startOverflow) = clip.timelineStartFrame
                    .addingReportingOverflow(piece.startFrame)
                let (mappedEnd, endOverflow) = clip.timelineStartFrame
                    .addingReportingOverflow(piece.endFrame)
                guard !startOverflow, !endOverflow else {
                    return .failure(.frameOverflow)
                }
                start = mappedStart
                end = mappedEnd
            } else {
                start = piece.startFrame
                end = piece.endFrame
            }
            guard end > start else { continue }
            subtitles.append(NLEClipEditSubtitleSlice(
                id: piece.id,
                sourceSubtitleID: piece.sourceSubtitleID,
                startFrame: start,
                endFrame: end
            ))
        }
        let normalizedSubtitles = Self.normalizeIdentities(subtitles)
        let transitions = sourceTransitions.isEmpty ? [] : NLEClipTransitionPlanner.retainingValidTransitions(
            afterReorderingTo: orderedClipIDs,
            transitions: sourceTransitions
        )
        let transitionDetails = Self.retainedDetails(
            sourceTransitionDetails,
            for: transitions
        )
        return .success(NLEClipEditProjectionMaterialization(
            clips: clips,
            subtitles: normalizedSubtitles,
            transitions: transitions,
            transitionDetails: transitionDetails
        ))
    }

    public func timelineStartFrame(
        for clipID: String,
        orderedClipIDs: [String]
    ) -> Int? {
        guard orderedClipIDs.count == orderedVideoClips.count else { return nil }
        var cursor = firstTimelineStartFrame
        for (slotIndex, orderedID) in orderedClipIDs.enumerated() {
            guard let sourceIndex = videoIndexByID[orderedID] else { return nil }
            if orderedID == clipID { return cursor }
            let source = orderedVideoClips[sourceIndex]
            let (endFrame, overflow) = cursor.addingReportingOverflow(
                max(1, source.timelineFrameCount)
            )
            guard !overflow else { return nil }
            cursor = endFrame
            if slotGaps.indices.contains(slotIndex) {
                let (next, gapOverflow) = cursor.addingReportingOverflow(slotGaps[slotIndex])
                guard !gapOverflow else { return nil }
                cursor = next
            }
        }
        return nil
    }

    public func encode(to encoder: Encoder) throws {
        try Archive(
            sourceClips: sourceClips.map(ClipRecord.init),
            sourceSubtitles: sourceSubtitles.map(SubtitleRecord.init),
            sourceTransitions: sourceTransitions,
            sourceTransitionDetails: sourceTransitionDetails,
            subtitlePieces: subtitlePieces,
            timelineFPS: timelineFPS
        ).encode(to: encoder)
    }

    public init(from decoder: Decoder) throws {
        let archive = try Archive(from: decoder)
        let clips = archive.sourceClips.map(\.value)
        let subtitles = archive.sourceSubtitles.map(\.value)
        guard let rebuilt = Self(
            clips: clips,
            subtitles: subtitles,
            transitions: archive.sourceTransitions,
            transitionDetails: archive.sourceTransitionDetails ?? [],
            timelineFPS: archive.timelineFPS
        ), rebuilt.subtitlePieces == archive.subtitlePieces else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: decoder.codingPath,
                    debugDescription: "Invalid NLE Clip Edit projection cache."
                )
            )
        }
        self = rebuilt
    }

    private static func retainedDetails(
        _ details: [NLEClipTransitionDetails],
        for transitions: [NLEClipTransition]
    ) -> [NLEClipTransitionDetails] {
        let retainedPairs = Set(transitions.map(\.pair))
        return details.filter { retainedPairs.contains($0.pair) }
    }

    private static func makeSubtitlePieces(
        subtitles: [NLEClipEditSubtitleSlice],
        orderedVideoClips: [NLETimelineClip]
    ) -> [SubtitlePiece] {
        var output: [SubtitlePiece] = []
        output.reserveCapacity(subtitles.count)
        var firstCandidateClipIndex = 0
        for subtitle in subtitles {
            while firstCandidateClipIndex < orderedVideoClips.count,
                  orderedVideoClips[firstCandidateClipIndex].timelineEndFrame
                    <= subtitle.startFrame {
                firstCandidateClipIndex += 1
            }
            var pieces: [(String?, Int, Int)] = []
            var cursor = subtitle.startFrame
            var clipIndex = firstCandidateClipIndex
            while clipIndex < orderedVideoClips.count {
                let clip = orderedVideoClips[clipIndex]
                guard clip.timelineStartFrame < subtitle.endFrame else { break }
                if cursor < min(subtitle.endFrame, clip.timelineStartFrame) {
                    pieces.append((
                        nil,
                        cursor,
                        min(subtitle.endFrame, clip.timelineStartFrame)
                    ))
                }
                let overlapStart = max(subtitle.startFrame, clip.timelineStartFrame)
                let overlapEnd = min(subtitle.endFrame, clip.timelineEndFrame)
                if overlapEnd > overlapStart {
                    pieces.append((
                        clip.id,
                        overlapStart - clip.timelineStartFrame,
                        overlapEnd - clip.timelineStartFrame
                    ))
                    cursor = max(cursor, overlapEnd)
                }
                clipIndex += 1
            }
            if cursor < subtitle.endFrame {
                pieces.append((nil, cursor, subtitle.endFrame))
            }
            if pieces.isEmpty {
                pieces.append((nil, subtitle.startFrame, subtitle.endFrame))
            }
            for (pieceIndex, piece) in pieces.enumerated() where piece.2 > piece.1 {
                output.append(SubtitlePiece(
                    id: pieceIndex == 0
                        ? subtitle.id
                        : derivedIdentity(from: subtitle.id, ordinal: pieceIndex),
                    sourceSubtitleID: subtitle.sourceSubtitleID,
                    ownerClipID: piece.0,
                    startFrame: piece.1,
                    endFrame: piece.2
                ))
            }
        }
        return output
    }

    static func normalizeIdentities(
        _ subtitles: [NLEClipEditSubtitleSlice]
    ) -> [NLEClipEditSubtitleSlice] {
        var ordered = subtitles.filter { $0.endFrame > $0.startFrame }
        ordered.sort {
            if $0.startFrame != $1.startFrame { return $0.startFrame < $1.startFrame }
            if $0.endFrame != $1.endFrame { return $0.endFrame < $1.endFrame }
            return $0.id.uuidString < $1.id.uuidString
        }
        var usedIDs = Set<UUID>()
        usedIDs.reserveCapacity(ordered.count)
        var duplicateOrdinals: [UUID: Int] = [:]
        for index in ordered.indices {
            let subtitle = ordered[index]
            guard !usedIDs.insert(subtitle.id).inserted else { continue }
            var identity: UUID
            repeat {
                let ordinal = duplicateOrdinals[subtitle.id, default: 0] + 1
                duplicateOrdinals[subtitle.id] = ordinal
                identity = derivedIdentity(from: subtitle.id, ordinal: ordinal)
            } while !usedIDs.insert(identity).inserted
            ordered[index] = NLEClipEditSubtitleSlice(
                id: identity,
                sourceSubtitleID: subtitle.sourceSubtitleID,
                startFrame: subtitle.startFrame,
                endFrame: subtitle.endFrame
            )
        }
        return ordered
    }

    private static func derivedIdentity(from sourceID: UUID, ordinal: Int) -> UUID {
        let input = Array("\(sourceID.uuidString)#\(ordinal)".utf8)
        func fnv1a(seed: UInt64) -> UInt64 {
            input.reduce(seed) { partial, byte in
                (partial ^ UInt64(byte)) &* 1_099_511_628_211
            }
        }
        let high = fnv1a(seed: 14_695_981_039_346_656_037)
        let low = fnv1a(seed: 7_803_984_229_866_677_507)
        var bytes = Array(repeating: UInt8.zero, count: 16)
        for index in 0..<8 {
            let shift = UInt64((7 - index) * 8)
            bytes[index] = UInt8(truncatingIfNeeded: high >> shift)
            bytes[index + 8] = UInt8(truncatingIfNeeded: low >> shift)
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private static func timelineOrder(
        _ lhs: NLETimelineClip,
        _ rhs: NLETimelineClip
    ) -> Bool {
        if lhs.trackOrder != rhs.trackOrder { return lhs.trackOrder < rhs.trackOrder }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.id < rhs.id
    }

    private static func canonicalTimelineOrder(
        _ lhs: NLETimelineClip,
        _ rhs: NLETimelineClip
    ) -> Bool {
        if lhs.trackOrder != rhs.trackOrder { return lhs.trackOrder < rhs.trackOrder }
        if lhs.trackType != rhs.trackType { return lhs.trackType < rhs.trackType }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.id < rhs.id
    }
}
