import Foundation

/// Bridges the live subtitle/clip models to the pure `NLESubtitleClipSync`
/// source-frame math so a clip trim / ripple edit re-derives every subtitle's
/// timeline position from the **source content it covers** (item#3
/// `clip-trim-editing-and-subtitle-clip-relative-sync`).
///
/// `SubtitleSegment` is timeline-time-anchored, so each subtitle's source-frame
/// range is recovered from every clip portion it intersected in
/// `previousClips`, then re-placed across `updatedClips`:
/// - a subtitle trimmed out of every clip is dropped;
/// - a straddling subtitle is clipped to the clip boundary;
/// - a subtitle spanning a cut splits into one segment per clip, including a
///   boundary between different source files.
///
/// Gap rows and subtitles not owned by any previous clip (e.g. sitting in a gap)
/// are left untouched — they are timeline structure, not source-anchored content.
nonisolated enum NLESubtitleTrimSync {
    /// Precomputes subtitle-to-source ownership once at clip-reorder entry.
    /// Every live order then performs direct clip-ID bucket placement plus a
    /// linear gap merge, instead of rebuilding interval indexes, recovering
    /// source slices and sorting all rows on every display refresh.
    nonisolated struct ClipReorderPlan: Sendable {
        struct PreviewResult: Sendable {
            let subtitles: [SubtitleSegment]
            let frameRanges: [ClosedRange<Int>]
        }

        private struct SourcePiece: Sendable {
            let id: UUID
            let ownerClipID: String
            let sourceStartFrame: Int
            let sourceEndFrame: Int
        }

        private enum PreparedRow: Sendable {
            case passthrough(SubtitleSegment)
            case sourceOwned(SubtitleSegment, [SourcePiece])
        }

        private struct PreparedPlacement: Sendable {
            let id: UUID
            let subtitle: SubtitleSegment
            let start: TimeInterval
            let end: TimeInterval
            let startFrame: Int
            let endFrame: Int
            let sourceOrder: Int
        }

        private struct OwnedPlacementTemplate: Sendable {
            let id: UUID
            let subtitle: SubtitleSegment
            let sourceStartFrame: Int
            let sourceEndFrame: Int
            let sourceOrder: Int
        }

        private let previousClipsByID: [String: AISSProjectMappedClip]
        private let previousClipCount: Int
        private let sourceRows: [SubtitleSegment]
        private let sourceFrameRanges: [ClosedRange<Int>]
        private let preparedRows: [PreparedRow]
        private let ownedTemplatesByClipID: [String: [OwnedPlacementTemplate]]
        private let passthroughPlacements: [PreparedPlacement]
        private let supportsOrderedBucketPlacement: Bool
        private let hasSourceOwnedRows: Bool
        private let frameRateNumerator: Double
        private let frameRateDenominator: Double

        init?(
            previousClips: [AISSProjectMappedClip],
            subtitles: [SubtitleSegment],
            fps: Double
        ) {
            let rate = FrameTimeQuantizer.rate(for: fps)
            let numerator = Double(rate.numerator)
            let denominator = Double(rate.denominator)
            frameRateNumerator = numerator
            frameRateDenominator = denominator
            previousClipCount = previousClips.count
            let clipsByID = Dictionary(
                previousClips.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            guard clipsByID.count == previousClips.count else { return nil }
            previousClipsByID = clipsByID
            sourceRows = subtitles

            @inline(__always)
            func frame(for time: TimeInterval) -> Int {
                guard time.isFinite, time > 0 else { return 0 }
                return Int(
                    (time * numerator / denominator)
                        .rounded(.toNearestOrAwayFromZero)
                )
            }

            let previousTimelineIndex = TimelineClipIntervalIndex(clips: previousClips)
            var rows: [PreparedRow] = []
            rows.reserveCapacity(subtitles.count)
            var overlapCursor = 0
            var previousSubtitleStartFrame = Int.min
            var usesMonotonicOverlapCursor = true
            var containsSourceOwnedRow = false
            var ownedTemplates: [String: [OwnedPlacementTemplate]] = [:]
            var passthrough: [PreparedPlacement] = []
            var preparedSourceFrameRanges: [ClosedRange<Int>] = []
            preparedSourceFrameRanges.reserveCapacity(subtitles.count)
            var sourceOrder = 0

            for subtitle in subtitles {
                let startFrame = frame(for: subtitle.start)
                let endFrame = max(startFrame + 1, frame(for: subtitle.end))
                preparedSourceFrameRanges.append(startFrame...endFrame)
                let overlaps: ArraySlice<AISSProjectMappedClip>
                if usesMonotonicOverlapCursor,
                   startFrame >= previousSubtitleStartFrame {
                    overlaps = previousTimelineIndex.overlappingMonotonic(
                        startFrame: startFrame,
                        endFrame: endFrame,
                        cursor: &overlapCursor
                    )
                } else {
                    usesMonotonicOverlapCursor = false
                    overlaps = previousTimelineIndex.overlapping(
                        startFrame: startFrame,
                        endFrame: endFrame
                    )
                }
                previousSubtitleStartFrame = startFrame
                guard !subtitle.isGap,
                      overlaps.contains(where: {
                          $0.timelineStartFrame <= startFrame
                              && startFrame < $0.timelineEndFrame
                      }) else {
                    rows.append(.passthrough(subtitle))
                    passthrough.append(PreparedPlacement(
                        id: subtitle.id,
                        subtitle: subtitle,
                        start: subtitle.start,
                        end: subtitle.end,
                        startFrame: startFrame,
                        endFrame: endFrame,
                        sourceOrder: sourceOrder
                    ))
                    sourceOrder += 1
                    continue
                }

                containsSourceOwnedRow = true
                var pieces: [SourcePiece] = []
                pieces.reserveCapacity(overlaps.count)
                for previous in overlaps {
                    let overlapStartFrame = max(startFrame, previous.timelineStartFrame)
                    let overlapEndFrame = min(endFrame, previous.timelineEndFrame)
                    guard overlapEndFrame > overlapStartFrame else { continue }
                    let sourceStartFrame = previous.sourceStartFrame
                        + (overlapStartFrame - previous.timelineStartFrame)
                    pieces.append(SourcePiece(
                        id: subtitle.id,
                        ownerClipID: previous.id,
                        sourceStartFrame: sourceStartFrame,
                        sourceEndFrame: sourceStartFrame
                            + (overlapEndFrame - overlapStartFrame)
                    ))
                }
                let stablePieces = pieces.count > 1
                    ? pieces.map { piece in
                        SourcePiece(
                            id: UUID(),
                            ownerClipID: piece.ownerClipID,
                            sourceStartFrame: piece.sourceStartFrame,
                            sourceEndFrame: piece.sourceEndFrame
                        )
                    }
                    : pieces
                rows.append(.sourceOwned(subtitle, stablePieces))
                for piece in stablePieces {
                    ownedTemplates[piece.ownerClipID, default: []].append(
                        OwnedPlacementTemplate(
                            id: piece.id,
                            subtitle: subtitle,
                            sourceStartFrame: piece.sourceStartFrame,
                            sourceEndFrame: piece.sourceEndFrame,
                            sourceOrder: sourceOrder
                        )
                    )
                    sourceOrder += 1
                }
            }
            preparedRows = rows
            sourceFrameRanges = preparedSourceFrameRanges
            for clipID in Array(ownedTemplates.keys) {
                ownedTemplates[clipID]?.sort { lhs, rhs in
                    if lhs.sourceStartFrame != rhs.sourceStartFrame {
                        return lhs.sourceStartFrame < rhs.sourceStartFrame
                    }
                    return lhs.sourceOrder < rhs.sourceOrder
                }
            }
            ownedTemplatesByClipID = ownedTemplates
            passthroughPlacements = passthrough.sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                return lhs.sourceOrder < rhs.sourceOrder
            }
            let timelineOrderedClips = previousClips.sorted { lhs, rhs in
                if lhs.timelineStartFrame != rhs.timelineStartFrame {
                    return lhs.timelineStartFrame < rhs.timelineStartFrame
                }
                return lhs.timelineEndFrame < rhs.timelineEndFrame
            }
            supportsOrderedBucketPlacement = timelineOrderedClips.allSatisfy { clip in
                guard let first = timelineOrderedClips.first else { return false }
                return clip.timelineTrackID == first.timelineTrackID
                    && clip.timelineTrackType == first.timelineTrackType
                    && clip.timelineTrackOrder == first.timelineTrackOrder
            } && zip(timelineOrderedClips, timelineOrderedClips.dropFirst()).allSatisfy {
                $0.timelineEndFrame <= $1.timelineStartFrame
            }
            hasSourceOwnedRows = containsSourceOwnedRow
        }

        func recomputedSubtitles(
            updatedClips: [AISSProjectMappedClip]
        ) -> [SubtitleSegment]? {
            recomputedPreview(
                updatedClips: updatedClips,
                validatesSourceIdentity: true
            )?.subtitles
        }

        func recomputedPreview(
            updatedClips: [AISSProjectMappedClip]
        ) -> PreviewResult? {
            recomputedPreview(
                updatedClips: updatedClips,
                validatesSourceIdentity: true
            )
        }

        /// The cached clip-reorder layout plan already proves stable clip IDs
        /// and source bounds. Its display-refresh consumer can skip rebuilding
        /// the same identity dictionary while retaining the topology checks
        /// below and the regular fail-closed API for every other caller.
        func recomputedSubtitlesForValidatedClipReorder(
            updatedClips: [AISSProjectMappedClip]
        ) -> [SubtitleSegment]? {
            recomputedPreview(
                updatedClips: updatedClips,
                validatesSourceIdentity: false
            )?.subtitles
        }

        func recomputedPreviewForValidatedClipReorder(
            updatedClips: [AISSProjectMappedClip]
        ) -> PreviewResult? {
            recomputedPreview(
                updatedClips: updatedClips,
                validatesSourceIdentity: false
            )
        }

        private func recomputedPreview(
            updatedClips: [AISSProjectMappedClip],
            validatesSourceIdentity: Bool
        ) -> PreviewResult? {
            guard updatedClips.count == previousClipCount else { return nil }
            let updatedByID: [String: AISSProjectMappedClip]
            if validatesSourceIdentity || !supportsOrderedBucketPlacement {
                updatedByID = Dictionary(
                    updatedClips.map { ($0.id, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                guard updatedByID.count == previousClipsByID.count,
                      updatedByID.allSatisfy({ clipID, updated in
                          guard let previous = previousClipsByID[clipID] else { return false }
                          return previous.sourceStartFrame == updated.sourceStartFrame
                              && previous.sourceEndFrame == updated.sourceEndFrame
                              && previous.sourceInstanceID == updated.sourceInstanceID
                              && previous.sourceURL == updated.sourceURL
                      }) else {
                    return nil
                }
            } else {
                updatedByID = [:]
            }
            guard hasSourceOwnedRows else {
                return PreviewResult(
                    subtitles: sourceRows,
                    frameRanges: sourceFrameRanges
                )
            }

            @inline(__always)
            func time(for frame: Int) -> TimeInterval {
                guard frame > 0 else { return 0 }
                return Double(frame) * frameRateDenominator / frameRateNumerator
            }

            @inline(__always)
            func frame(for time: TimeInterval) -> Int {
                guard time.isFinite, time > 0 else { return 0 }
                return Int(
                    (time * frameRateNumerator / frameRateDenominator)
                        .rounded(.toNearestOrAwayFromZero)
                )
            }

            let orderedUpdatedClips: [AISSProjectMappedClip]? = {
                guard supportsOrderedBucketPlacement else { return nil }
                if !validatesSourceIdentity {
                    // The paired layout plan emits this exact canonical,
                    // non-overlapping single-track order.
                    return updatedClips
                }
                let isTimelineOrdered = updatedClips.indices.dropFirst().allSatisfy { index in
                    updatedClips[index - 1].timelineStartFrame
                        <= updatedClips[index].timelineStartFrame
                }
                let ordered = isTimelineOrdered
                    ? updatedClips
                    : updatedClips.sorted {
                        if $0.timelineStartFrame != $1.timelineStartFrame {
                            return $0.timelineStartFrame < $1.timelineStartFrame
                        }
                        return $0.timelineEndFrame < $1.timelineEndFrame
                    }
                guard let first = ordered.first,
                      ordered.allSatisfy({ clip in
                          clip.timelineTrackID == first.timelineTrackID
                              && clip.timelineTrackType == first.timelineTrackType
                              && clip.timelineTrackOrder == first.timelineTrackOrder
                      }),
                      zip(ordered, ordered.dropFirst()).allSatisfy({ pair in
                          pair.0.timelineEndFrame <= pair.1.timelineStartFrame
                      }) else {
                    return nil
                }
                return ordered
            }()
            var placements: [PreparedPlacement]
            if let orderedUpdatedClips {
                var ownedPlacements: [PreparedPlacement] = []
                ownedPlacements.reserveCapacity(sourceRows.count)
                for updatedClip in orderedUpdatedClips {
                    guard let templates = ownedTemplatesByClipID[updatedClip.id] else {
                        continue
                    }
                    for template in templates {
                        let timelineStartFrame = updatedClip.timelineStartFrame
                            + (template.sourceStartFrame - updatedClip.sourceStartFrame)
                        let timelineEndFrame = timelineStartFrame
                            + (template.sourceEndFrame - template.sourceStartFrame)
                        ownedPlacements.append(PreparedPlacement(
                            id: template.id,
                            subtitle: template.subtitle,
                            start: time(for: timelineStartFrame),
                            end: time(for: timelineEndFrame),
                            startFrame: timelineStartFrame,
                            endFrame: timelineEndFrame,
                            sourceOrder: template.sourceOrder
                        ))
                    }
                }
                if passthroughPlacements.isEmpty {
                    placements = ownedPlacements
                } else {
                    placements = []
                    placements.reserveCapacity(
                        ownedPlacements.count + passthroughPlacements.count
                    )
                    var ownedIndex = 0
                    var passthroughIndex = 0
                    while ownedIndex < ownedPlacements.count,
                          passthroughIndex < passthroughPlacements.count {
                        let owned = ownedPlacements[ownedIndex]
                        let passthrough = passthroughPlacements[passthroughIndex]
                        if owned.start < passthrough.start
                            || (owned.start == passthrough.start
                                && owned.sourceOrder < passthrough.sourceOrder) {
                            placements.append(owned)
                            ownedIndex += 1
                        } else {
                            placements.append(passthrough)
                            passthroughIndex += 1
                        }
                    }
                    placements.append(contentsOf: ownedPlacements[ownedIndex...])
                    placements.append(contentsOf: passthroughPlacements[passthroughIndex...])
                }
            } else {
                placements = []
                placements.reserveCapacity(sourceRows.count)
                var sourceOrder = 0
                for row in preparedRows {
                    switch row {
                    case .passthrough(let subtitle):
                        let startFrame = frame(for: subtitle.start)
                        let endFrame = max(
                            startFrame + 1,
                            frame(for: subtitle.end)
                        )
                        placements.append(PreparedPlacement(
                            id: subtitle.id,
                            subtitle: subtitle,
                            start: subtitle.start,
                            end: subtitle.end,
                            startFrame: startFrame,
                            endFrame: endFrame,
                            sourceOrder: sourceOrder
                        ))
                        sourceOrder += 1
                    case .sourceOwned(let subtitle, let pieces):
                        for piece in pieces {
                            guard let updatedClip = updatedByID[piece.ownerClipID] else {
                                return nil
                            }
                            let visibleStart = max(
                                piece.sourceStartFrame,
                                updatedClip.sourceStartFrame
                            )
                            let visibleEnd = min(
                                piece.sourceEndFrame,
                                updatedClip.sourceEndFrame
                            )
                            guard visibleStart < visibleEnd else { continue }
                            let timelineStartFrame = updatedClip.timelineStartFrame
                                + (visibleStart - updatedClip.sourceStartFrame)
                            let timelineEndFrame = timelineStartFrame
                                + (visibleEnd - visibleStart)
                            placements.append(PreparedPlacement(
                                id: piece.id,
                                subtitle: subtitle,
                                start: time(for: timelineStartFrame),
                                end: time(for: timelineEndFrame),
                                startFrame: timelineStartFrame,
                                endFrame: timelineEndFrame,
                                sourceOrder: sourceOrder
                            ))
                            sourceOrder += 1
                        }
                    }
                }

                let isAlreadyTimelineOrdered = placements.indices.dropFirst().allSatisfy { index in
                    placements[index - 1].start <= placements[index].start
                }
                if !isAlreadyTimelineOrdered {
                    placements.sort { lhs, rhs in
                        if lhs.start != rhs.start { return lhs.start < rhs.start }
                        return lhs.sourceOrder < rhs.sourceOrder
                    }
                }
            }
            var result: [SubtitleSegment] = []
            result.reserveCapacity(placements.count)
            var resultFrameRanges: [ClosedRange<Int>] = []
            resultFrameRanges.reserveCapacity(placements.count)
            for (offset, placement) in placements.enumerated() {
                let index = offset + 1
                let subtitle = placement.subtitle
                resultFrameRanges.append(
                    placement.startFrame...max(
                        placement.startFrame + 1,
                        placement.endFrame
                    )
                )
                if placement.id == subtitle.id,
                   index == subtitle.index,
                   placement.start == subtitle.start,
                   placement.end == subtitle.end {
                    result.append(subtitle)
                    continue
                }
                result.append(subtitle.relocatingForClipReorder(
                    id: placement.id,
                    index: index,
                    start: placement.start,
                    end: placement.end
                ))
            }
            return PreviewResult(
                subtitles: result,
                frameRanges: resultFrameRanges
            )
        }
    }

    nonisolated static func recomputedSubtitles(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment],
        fps: Double
    ) -> [SubtitleSegment] {
        let frameRate = FrameTimeQuantizer.rate(for: fps)
        let frameRateNumerator = Double(frameRate.numerator)
        let frameRateDenominator = Double(frameRate.denominator)
        @inline(__always)
        func frame(for time: TimeInterval) -> Int {
            guard time.isFinite, time > 0 else { return 0 }
            return Int(
                (time * frameRateNumerator / frameRateDenominator)
                    .rounded(.toNearestOrAwayFromZero)
            )
        }
        let previousTimelineIndex = TimelineClipIntervalIndex(clips: previousClips)
        let hasMatchingClipCount = previousClips.count == updatedClips.count
        let hasStableClipOrder =
            hasMatchingClipCount
            && zip(previousClips, updatedClips).allSatisfy {
                $0.0.id == $0.1.id
            }
        let hasClipOrderChange = hasMatchingClipCount && !hasStableClipOrder
        var isPureClipReorder = false
        if hasClipOrderChange {
            let previousByID = Dictionary(
                uniqueKeysWithValues: previousClips.map { ($0.id, $0) }
            )
            let isPureReorder = updatedClips.allSatisfy { updated in
                guard let previous = previousByID[updated.id] else { return false }
                return previous.sourceStartFrame == updated.sourceStartFrame
                    && previous.sourceEndFrame == updated.sourceEndFrame
                    && previous.sourceInstanceID == updated.sourceInstanceID
                    && previous.sourceURL == updated.sourceURL
            }
            if isPureReorder {
                isPureClipReorder = true
            }
        }
        // A trim keeps the clip IDs in the same order and only changes source /
        // timeline bounds. A pure reorder keeps each clip's source bounds. Both
        // cases can place subtitle slices directly by ID, avoiding construction
        // of the richer source-space interval index for all 300 clips on every
        // edit commit.
        let directPlacementIndex: DirectPlacementIndex? = {
            let updatedByID = Dictionary(
                uniqueKeysWithValues: updatedClips.map { ($0.id, $0) }
            )
            if hasStableClipOrder || isPureClipReorder {
                return DirectPlacementIndex(updatedByID: updatedByID)
            }
            return DirectPlacementIndex.singleTopologyChange(
                previousClips: previousClips,
                updatedClips: updatedClips,
                updatedByID: updatedByID
            )
        }()
        let fallbackSourceIndex: SourceClipIntervalIndex? =
            directPlacementIndex == nil
                ? SourceClipIntervalIndex(
                    previousClips: previousClips,
                    updatedClips: updatedClips
                )
                : nil

        var recomputed: [SubtitleSegment] = []
        recomputed.reserveCapacity(subtitles.count)
        var changed = false
        var previousOverlapCursor = 0
        var previousSubtitleStartFrame = Int.min
        var usesMonotonicOverlapCursor = true
        var cachedOwnerID: String?
        var cachedDirectPlacementCandidates: DirectPlacementCandidates?
        for subtitle in subtitles {
            let startFrame = frame(for: subtitle.start)
            let endFrame = max(
                startFrame + 1,
                frame(for: subtitle.end)
            )
            let previousOverlaps: ArraySlice<AISSProjectMappedClip>
            if usesMonotonicOverlapCursor,
               startFrame >= previousSubtitleStartFrame {
                previousOverlaps = previousTimelineIndex.overlappingMonotonic(
                    startFrame: startFrame,
                    endFrame: endFrame,
                    cursor: &previousOverlapCursor
                )
            } else {
                usesMonotonicOverlapCursor = false
                previousOverlaps = previousTimelineIndex.overlapping(
                    startFrame: startFrame,
                    endFrame: endFrame
                )
            }
            previousSubtitleStartFrame = startFrame
            guard !subtitle.isGap,
                  previousOverlaps.contains(where: {
                      $0.timelineStartFrame <= startFrame && startFrame < $0.timelineEndFrame
                  }) else {
                // Gap row, or not inside any clip → unaffected by the trim.
                recomputed.append(
                    subtitle.index == recomputed.count + 1
                        ? subtitle
                        : subtitle.updatingIndex(recomputed.count + 1)
                )
                continue
            }
            changed = true

            // Split the subtitle at every previous clip boundary first. Each
            // slice then owns an unambiguous source space, so a caption crossing
            // from file A to file B follows both clips after a reorder without
            // comparing or merging unrelated source-frame numbers.
            let placementStartIndex = recomputed.count
            for previous in previousOverlaps {
                let overlapStartFrame = max(startFrame, previous.timelineStartFrame)
                let overlapEndFrame = min(endFrame, previous.timelineEndFrame)
                guard overlapEndFrame > overlapStartFrame else { continue }
                let sourceStart = previous.sourceStartFrame
                    + (overlapStartFrame - previous.timelineStartFrame)
                let sourceEnd = sourceStart + (overlapEndFrame - overlapStartFrame)

                // Inline the tiny source-range intersection instead of
                // allocating an anchor, filtered clip array and placement array
                // for each of 1,000 rows. The math is identical to
                // `NLESubtitleClipSync.placements`.
                let directCandidates: DirectPlacementCandidates?
                if cachedOwnerID == previous.id {
                    directCandidates = cachedDirectPlacementCandidates
                } else {
                    directCandidates = directPlacementIndex?.candidates(for: previous)
                    cachedOwnerID = previous.id
                    cachedDirectPlacementCandidates = directCandidates
                }
                if let candidates = directCandidates {
                    switch candidates {
                    case .one(let updated):
                        appendVisiblePlacement(
                            subtitle: subtitle,
                            sourceStartFrame: sourceStart,
                            sourceEndFrame: sourceEnd,
                            updatedClip: updated,
                            frameRateNumerator: frameRateNumerator,
                            frameRateDenominator: frameRateDenominator,
                            to: &recomputed
                        )
                    case .many(let updatedClips):
                        for updated in updatedClips {
                            appendVisiblePlacement(
                                subtitle: subtitle,
                                sourceStartFrame: sourceStart,
                                sourceEndFrame: sourceEnd,
                                updatedClip: updated,
                                frameRateNumerator: frameRateNumerator,
                                frameRateDenominator: frameRateDenominator,
                                to: &recomputed
                            )
                        }
                    }
                } else {
                    fallbackSourceIndex?.forEachOverlapping(
                        sourceStartFrame: sourceStart,
                        sourceEndFrame: sourceEnd,
                        owner: previous
                    ) { updated in
                        appendVisiblePlacement(
                            subtitle: subtitle,
                            sourceStartFrame: sourceStart,
                            sourceEndFrame: sourceEnd,
                            updatedClip: updated,
                            frameRateNumerator: frameRateNumerator,
                            frameRateDenominator: frameRateDenominator,
                            to: &recomputed
                        )
                    }
                }
            }
            let placementCount = recomputed.count - placementStartIndex
            if placementCount > 1 {
                for index in placementStartIndex..<recomputed.count {
                    let segment = recomputed[index]
                    recomputed[index] = SubtitleSegment(
                        id: UUID(),
                        index: segment.index,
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
        }

        guard changed else { return subtitles }

        // Trim/cut/join normally emit rows in final timeline order already.
        // Avoid an unconditional O(n log n) sort over the 1,000-caption commit;
        // clip reorder still falls back to the exact existing sort whenever the
        // direct placement order is no longer monotonic.
        let isAlreadyTimelineOrdered = recomputed.indices.dropFirst().allSatisfy { index in
            recomputed[index - 1].start <= recomputed[index].start
        }
        if !isAlreadyTimelineOrdered {
            recomputed.sort { $0.start < $1.start }
            for index in recomputed.indices where recomputed[index].index != index + 1 {
                recomputed[index] = recomputed[index].updatingIndex(index + 1)
            }
        }
        return recomputed
    }

    private enum DirectPlacementCandidates {
        case one(AISSProjectMappedClip)
        case many([AISSProjectMappedClip])
    }

    /// Fast paths for the three common single-track topology edits:
    /// - stable IDs (trim/ripple);
    /// - the same IDs in a new order (move);
    /// - exactly one clip split or one adjacent split healed (cut/join).
    ///
    /// Any ambiguous topology returns `nil` and uses the general source-space
    /// interval index below.
    private struct DirectPlacementIndex {
        let updatedByID: [String: AISSProjectMappedClip]
        let specialOwnerID: String?
        let specialCandidates: [AISSProjectMappedClip]

        init(updatedByID: [String: AISSProjectMappedClip]) {
            self.updatedByID = updatedByID
            specialOwnerID = nil
            specialCandidates = []
        }

        private init(
            updatedByID: [String: AISSProjectMappedClip],
            specialOwnerID: String,
            specialCandidates: [AISSProjectMappedClip]
        ) {
            self.updatedByID = updatedByID
            self.specialOwnerID = specialOwnerID
            self.specialCandidates = specialCandidates
        }

        func candidates(for owner: AISSProjectMappedClip) -> DirectPlacementCandidates? {
            if owner.id == specialOwnerID {
                return .many(specialCandidates)
            }
            guard let updated = updatedByID[owner.id] else { return nil }
            return .one(updated)
        }

        static func singleTopologyChange(
            previousClips: [AISSProjectMappedClip],
            updatedClips: [AISSProjectMappedClip],
            updatedByID: [String: AISSProjectMappedClip]
        ) -> DirectPlacementIndex? {
            let previousByID = Dictionary(
                uniqueKeysWithValues: previousClips.map { ($0.id, $0) }
            )

            if updatedClips.count == previousClips.count + 1 {
                guard previousClips.allSatisfy({ updatedByID[$0.id] != nil }) else {
                    return nil
                }
                let added = updatedClips.filter { previousByID[$0.id] == nil }
                guard added.count == 1, let addedClip = added.first else { return nil }
                let owners = previousClips.filter { owner in
                    NLESubtitleTrimSync.sharesSourceSpace(owner, addedClip)
                        && owner.sourceStartFrame <= addedClip.sourceStartFrame
                        && owner.sourceEndFrame >= addedClip.sourceEndFrame
                }
                guard owners.count == 1,
                      let owner = owners.first,
                      let retained = updatedByID[owner.id] else {
                    return nil
                }
                let candidates: [AISSProjectMappedClip]
                if retained.sourceStartFrame < addedClip.sourceStartFrame
                    || (
                        retained.sourceStartFrame == addedClip.sourceStartFrame
                            && retained.sourceEndFrame <= addedClip.sourceEndFrame
                    ) {
                    candidates = [retained, addedClip]
                } else {
                    candidates = [addedClip, retained]
                }
                guard candidates[0].sourceStartFrame == owner.sourceStartFrame,
                      candidates[0].sourceEndFrame == candidates[1].sourceStartFrame,
                      candidates[1].sourceEndFrame == owner.sourceEndFrame,
                      candidates[0].timelineStartFrame == owner.timelineStartFrame,
                      candidates[0].timelineEndFrame == candidates[1].timelineStartFrame,
                      candidates[1].timelineEndFrame == owner.timelineEndFrame else {
                    return nil
                }
                return DirectPlacementIndex(
                    updatedByID: updatedByID,
                    specialOwnerID: owner.id,
                    specialCandidates: candidates
                )
            }

            if previousClips.count == updatedClips.count + 1 {
                guard updatedClips.allSatisfy({ previousByID[$0.id] != nil }) else {
                    return nil
                }
                let removed = previousClips.filter { updatedByID[$0.id] == nil }
                guard removed.count == 1, let removedClip = removed.first else { return nil }
                let healed = updatedClips.filter { updated in
                    guard let previous = previousByID[updated.id],
                          NLESubtitleTrimSync.sharesSourceSpace(previous, removedClip) else {
                        return false
                    }
                    return updated.sourceStartFrame
                            == min(previous.sourceStartFrame, removedClip.sourceStartFrame)
                        && updated.sourceEndFrame
                            == max(previous.sourceEndFrame, removedClip.sourceEndFrame)
                        && updated.timelineStartFrame
                            == min(previous.timelineStartFrame, removedClip.timelineStartFrame)
                        && updated.timelineEndFrame
                            == max(previous.timelineEndFrame, removedClip.timelineEndFrame)
                }
                guard healed.count == 1, let healedClip = healed.first else { return nil }
                return DirectPlacementIndex(
                    updatedByID: updatedByID,
                    specialOwnerID: removedClip.id,
                    specialCandidates: [healedClip]
                )
            }

            return nil
        }
    }

    @inline(__always)
    private static func appendVisiblePlacement(
        subtitle: SubtitleSegment,
        sourceStartFrame: Int,
        sourceEndFrame: Int,
        updatedClip: AISSProjectMappedClip,
        frameRateNumerator: Double,
        frameRateDenominator: Double,
        to result: inout [SubtitleSegment]
    ) {
        let visibleStart = max(sourceStartFrame, updatedClip.sourceStartFrame)
        let visibleEnd = min(sourceEndFrame, updatedClip.sourceEndFrame)
        guard visibleStart < visibleEnd else { return }
        let timelineStart = updatedClip.timelineStartFrame
            + (visibleStart - updatedClip.sourceStartFrame)
        @inline(__always)
        func time(for frame: Int) -> TimeInterval {
            guard frame > 0 else { return 0 }
            return Double(frame) * frameRateDenominator / frameRateNumerator
        }
        result.append(
            SubtitleSegment(
                id: subtitle.id,
                index: result.count + 1,
                start: time(for: timelineStart),
                end: time(for: timelineStart + (visibleEnd - visibleStart)),
                text: subtitle.text,
                speaker: subtitle.speaker,
                speakerLineAssignments: subtitle.speakerLineAssignments,
                speakerAvatarLinePerformances: subtitle.speakerAvatarLinePerformances,
                isGap: subtitle.isGap,
                source: subtitle.source
            )
        )
    }

    /// The clip lane is ordered once per commit instead of filtering and
    /// sorting all clips for every subtitle row.
    private struct TimelineClipIntervalIndex {
        let clips: [AISSProjectMappedClip]

        init(clips: [AISSProjectMappedClip]) {
            let isAlreadyOrdered = clips.indices.dropFirst().allSatisfy { index in
                let previous = clips[index - 1]
                let current = clips[index]
                return previous.timelineStartFrame < current.timelineStartFrame
                    || (
                        previous.timelineStartFrame == current.timelineStartFrame
                            && previous.timelineEndFrame <= current.timelineEndFrame
                    )
            }
            self.clips = isAlreadyOrdered
                ? clips
                : clips.sorted {
                    $0.timelineStartFrame == $1.timelineStartFrame
                        ? $0.timelineEndFrame < $1.timelineEndFrame
                        : $0.timelineStartFrame < $1.timelineStartFrame
                }
        }

        func overlapping(startFrame: Int, endFrame: Int) -> ArraySlice<AISSProjectMappedClip> {
            let upperBound = firstIndexWithTimelineStart(atLeast: endFrame)
            guard upperBound > 0 else { return clips[0..<0] }
            var lowerBound = upperBound
            while lowerBound > 0, clips[lowerBound - 1].timelineEndFrame > startFrame {
                lowerBound -= 1
            }
            return clips[lowerBound..<upperBound]
        }

        /// Subtitle rows are normally shipped in timeline order. Advancing a
        /// shared cursor removes a binary search per row while retaining the
        /// exact overlap semantics; callers fall back to `overlapping` as soon
        /// as an out-of-order row is observed.
        func overlappingMonotonic(
            startFrame: Int,
            endFrame: Int,
            cursor: inout Int
        ) -> ArraySlice<AISSProjectMappedClip> {
            while cursor < clips.count,
                  clips[cursor].timelineEndFrame <= startFrame {
                cursor += 1
            }
            var upperBound = cursor
            while upperBound < clips.count,
                  clips[upperBound].timelineStartFrame < endFrame {
                upperBound += 1
            }
            return clips[cursor..<upperBound]
        }

        private func firstIndexWithTimelineStart(atLeast frame: Int) -> Int {
            var lowerBound = 0
            var upperBound = clips.count
            while lowerBound < upperBound {
                let middle = lowerBound + (upperBound - lowerBound) / 2
                if clips[middle].timelineStartFrame < frame {
                    lowerBound = middle + 1
                } else {
                    upperBound = middle
                }
            }
            return lowerBound
        }
    }

    /// Same-source descendants are grouped once and source-range queried with a
    /// binary-search prefix. A 300-clip / 1,000-caption trim no longer performs
    /// a 300-element source filter for every caption slice.
    private struct SourceClipIntervalIndex {
        private let intervalsByOwnerID: [String: SourceClipIntervals]

        init(
            previousClips: [AISSProjectMappedClip],
            updatedClips: [AISSProjectMappedClip]
        ) {
            var grouped: [SourceSpaceKey: [AISSProjectMappedClip]] = [:]
            var byID: [String: AISSProjectMappedClip] = [:]
            var normalizedFPSByBits: [UInt64: Double] = [:]
            grouped.reserveCapacity(updatedClips.count)
            byID.reserveCapacity(updatedClips.count)
            normalizedFPSByBits.reserveCapacity(4)
            func sourceKey(_ clip: AISSProjectMappedClip) -> SourceSpaceKey {
                let bits = clip.fps.bitPattern
                let normalizedFPS: Double
                if let cached = normalizedFPSByBits[bits] {
                    normalizedFPS = cached
                } else {
                    normalizedFPS = FrameClockSync.normalizeFPS(clip.fps)
                    normalizedFPSByBits[bits] = normalizedFPS
                }
                return SourceSpaceKey(clip, normalizedFPS: normalizedFPS)
            }
            for clip in updatedClips {
                grouped[sourceKey(clip), default: []].append(clip)
                byID[clip.id] = clip
            }
            for key in Array(grouped.keys) {
                grouped[key]?.sort {
                    $0.sourceStartFrame == $1.sourceStartFrame
                        ? $0.sourceEndFrame < $1.sourceEndFrame
                    : $0.sourceStartFrame < $1.sourceStartFrame
                }
            }
            var groupedIntervals: [SourceSpaceKey: SourceClipIntervals] = [:]
            groupedIntervals.reserveCapacity(grouped.count)
            for (key, clips) in grouped {
                groupedIntervals[key] = SourceClipIntervals(clips: clips)
            }
            var byOwnerID: [String: SourceClipIntervals] = [:]
            byOwnerID.reserveCapacity(previousClips.count)
            for owner in previousClips {
                let key = sourceKey(owner)
                var intervals = groupedIntervals[key] ?? SourceClipIntervals(clips: [])
                if let sameID = byID[owner.id],
                   !intervals.clipIDs.contains(sameID.id),
                   NLESubtitleTrimSync.sharesSourceSpace(sameID, owner) {
                    var candidates = intervals.clips
                    candidates.append(sameID)
                    candidates.sort {
                        $0.sourceStartFrame == $1.sourceStartFrame
                            ? $0.sourceEndFrame < $1.sourceEndFrame
                            : $0.sourceStartFrame < $1.sourceStartFrame
                    }
                    intervals = SourceClipIntervals(clips: candidates)
                }
                byOwnerID[owner.id] = intervals
            }
            intervalsByOwnerID = byOwnerID
        }

        func forEachOverlapping(
            sourceStartFrame: Int,
            sourceEndFrame: Int,
            owner: AISSProjectMappedClip,
            _ body: (AISSProjectMappedClip) -> Void
        ) {
            guard let intervals = intervalsByOwnerID[owner.id] else { return }
            let sourceClips = intervals.clips
            var lowerBound = 0
            var upperBound = sourceClips.count
            while lowerBound < upperBound {
                let middle = lowerBound + (upperBound - lowerBound) / 2
                if sourceClips[middle].sourceStartFrame < sourceEndFrame {
                    lowerBound = middle + 1
                } else {
                    upperBound = middle
                }
            }
            let overlapUpperBound = lowerBound
            lowerBound = 0
            upperBound = overlapUpperBound
            while lowerBound < upperBound {
                let middle = lowerBound + (upperBound - lowerBound) / 2
                if intervals.prefixMaxSourceEndFrame[middle] <= sourceStartFrame {
                    lowerBound = middle + 1
                } else {
                    upperBound = middle
                }
            }
            for clip in sourceClips[lowerBound..<overlapUpperBound]
            where sourceStartFrame < clip.sourceEndFrame {
                body(clip)
            }
        }
    }

    private struct SourceClipIntervals {
        let clips: [AISSProjectMappedClip]
        let prefixMaxSourceEndFrame: [Int]
        let clipIDs: Set<String>

        init(clips: [AISSProjectMappedClip]) {
            self.clips = clips
            var prefix: [Int] = []
            prefix.reserveCapacity(clips.count)
            var maximumEndFrame = Int.min
            var ids = Set<String>()
            ids.reserveCapacity(clips.count)
            for clip in clips {
                maximumEndFrame = max(maximumEndFrame, clip.sourceEndFrame)
                prefix.append(maximumEndFrame)
                ids.insert(clip.id)
            }
            prefixMaxSourceEndFrame = prefix
            clipIDs = ids
        }
    }

    private struct SourceSpaceKey: Hashable {
        let sourceInstanceID: String
        let kind: String
        let timelineTrackID: String
        let timelineTrackType: String
        let timelineTrackOrder: Int
        let sourceURL: URL?
        let displayName: String
        let sourceMediaFrameCount: Int
        let normalizedFPS: Double

        init(_ clip: AISSProjectMappedClip, normalizedFPS: Double) {
            sourceInstanceID = clip.sourceInstanceID
            kind = clip.kind.rawValue
            timelineTrackID = clip.timelineTrackID
            timelineTrackType = clip.timelineTrackType
            timelineTrackOrder = clip.timelineTrackOrder
            sourceURL = clip.sourceURL
            displayName = clip.displayName
            sourceMediaFrameCount = clip.sourceMediaFrameCount
            self.normalizedFPS = normalizedFPS
        }
    }

    /// Mirrors `nleClipsShareSpeechRangeSource` (the shipped speech-range remap
    /// contract) but adds per-instance lineage (`sourceInstanceID`, KPD-154 #5):
    /// the same file added twice as two independent clips no longer cross-places
    /// (the file-identity fields match, but the minted lineage differs), while
    /// split-derived pieces still share because the derive path copies the
    /// lineage. The id match covers the trimmed clip itself, whose compared
    /// fields the planner preserves across trim/split/gap-snap. The file-identity
    /// checks are kept alongside the lineage check as defence in depth so a
    /// token collision can never cross-place across genuinely different files.
    private nonisolated static func sharesSourceSpace(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        lhs.id == rhs.id || (
            lhs.sourceInstanceID == rhs.sourceInstanceID &&
                lhs.kind == rhs.kind &&
                lhs.timelineTrackID == rhs.timelineTrackID &&
                lhs.timelineTrackType == rhs.timelineTrackType &&
                lhs.timelineTrackOrder == rhs.timelineTrackOrder &&
                lhs.sourceURL == rhs.sourceURL &&
                lhs.displayName == rhs.displayName &&
                lhs.sourceMediaFrameCount == rhs.sourceMediaFrameCount &&
                FrameClockSync.normalizeFPS(lhs.fps) == FrameClockSync.normalizeFPS(rhs.fps)
        )
    }
}
