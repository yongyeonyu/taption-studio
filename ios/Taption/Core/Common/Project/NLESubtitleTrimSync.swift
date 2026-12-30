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
/// - a new cut splits a caption, but moving an existing cut does not duplicate
///   a sentence whose pieces still form a single run.
///
/// Silence inside media follows the same source slices as captions. Only rows
/// not owned by any previous clip remain timeline-anchored and untouched.
nonisolated enum NLESubtitleTrimSync {
    /// Diagnostic accounting for the Clip Edit subtitle materialization seam.
    /// A piece is never silently dropped: an uncertain contiguous split is
    /// collapsed to its source row, while a non-contiguous source row rejects
    /// the preview so the prior document remains visible and recoverable.
    nonisolated struct ClipEditSubtitleReconciliationMetrics: Equatable, Sendable {
        let inputPieceCount: Int
        let outputSubtitleCount: Int
        let mergedUncertainPieceCount: Int
        let acceptedWordSplitCount: Int
        let missingWordTimingSourceCount: Int
        let rejectedWordTimingSourceCount: Int
        let unsafeNonContiguousSourceCount: Int
        let vadObservedBoundaryCount: Int

        var requiresReview: Bool {
            missingWordTimingSourceCount > 0
                || rejectedWordTimingSourceCount > 0
                || unsafeNonContiguousSourceCount > 0
        }
    }

    nonisolated struct ClipEditSubtitleReconciliationResult: Equatable, Sendable {
        let subtitles: [SubtitleSegment]
        let metrics: ClipEditSubtitleReconciliationMetrics
        let isSafeToCommit: Bool
    }

    /// Reconciles frame-only Clip Edit pieces before the app reattaches the
    /// source subtitle text. The package deliberately carries only
    /// `sourceSubtitleID`; without this seam every piece receives the complete
    /// sentence and a cut inside one caption becomes a full-text duplicate.
    ///
    /// Only contiguous pieces from one source row may be collapsed. Distinct
    /// source IDs remain distinct, so real repeated speech and manual repeats
    /// survive. A trusted acoustic word record can split the text once per
    /// piece; VAD is observed for diagnostics only and never authorizes text
    /// segmentation.
    nonisolated static func reconcileClipEditSubtitlePieces(
        subtitles: [SubtitleSegment],
        sourceSubtitleIDBySegmentID: [UUID: UUID],
        wordTimingsBySourceSubtitleID: [UUID: [SubtitleWordTiming]] = [:],
        vadSpeechRanges: [WaveformSpeechRange] = [],
        preservedSplitSourceSubtitleIDs: Set<UUID> = [],
        fps: Double
    ) -> ClipEditSubtitleReconciliationResult {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)

        @inline(__always)
        func frame(for time: TimeInterval) -> Int {
            FrameClockSync.frame(for: time, fps: normalizedFPS, mode: .nearest)
        }

        let frameRanges = subtitles.map { subtitle in
            let start = max(0, frame(for: subtitle.start))
            return start...max(start + 1, frame(for: subtitle.end))
        }
        let sourceIDs = subtitles.map { sourceSubtitleIDBySegmentID[$0.id] }
        var positionsBySourceID: [UUID: [Int]] = [:]
        for (index, sourceID) in sourceIDs.enumerated() {
            if let sourceID {
                positionsBySourceID[sourceID, default: []].append(index)
            }
        }

        let unsafeSourceIDs = Set<UUID>(
            positionsBySourceID.compactMap { sourceID, positions -> UUID? in
                guard positions.count > 1,
                      !preservedSplitSourceSubtitleIDs.contains(sourceID) else {
                    return nil
                }
                let isOneTimelineRun = zip(positions, positions.dropFirst()).allSatisfy {
                    $0 + 1 == $1
                        && frameRanges[$0].upperBound == frameRanges[$1].lowerBound
                }
                return isOneTimelineRun ? nil : sourceID
            }
        )
        if !unsafeSourceIDs.isEmpty {
            let metrics = ClipEditSubtitleReconciliationMetrics(
                inputPieceCount: subtitles.count,
                outputSubtitleCount: subtitles.count,
                mergedUncertainPieceCount: 0,
                acceptedWordSplitCount: 0,
                missingWordTimingSourceCount: 0,
                rejectedWordTimingSourceCount: 0,
                unsafeNonContiguousSourceCount: unsafeSourceIDs.count,
                vadObservedBoundaryCount: 0
            )
            return ClipEditSubtitleReconciliationResult(
                subtitles: subtitles,
                metrics: metrics,
                isSafeToCommit: false
            )
        }

        var output: [SubtitleSegment] = []
        output.reserveCapacity(subtitles.count)
        var mergedUncertainPieceCount = 0
        var acceptedWordSplitCount = 0
        var missingWordTimingSourceCount = 0
        var rejectedWordTimingSourceCount = 0
        var vadObservedBoundaryCount = 0

        func append(_ subtitle: SubtitleSegment) {
            let expectedIndex = output.count + 1
            output.append(
                subtitle.index == expectedIndex
                    ? subtitle
                    : subtitle.updatingIndex(expectedIndex)
            )
        }

        var cursor = 0
        while cursor < subtitles.count {
            guard let sourceID = sourceIDs[cursor], !subtitles[cursor].isGap else {
                append(subtitles[cursor])
                cursor += 1
                continue
            }

            let runStart = cursor
            var runEnd = cursor + 1
            while runEnd < subtitles.count,
                  sourceIDs[runEnd] == sourceID,
                  !subtitles[runEnd].isGap,
                  frameRanges[runEnd - 1].upperBound == frameRanges[runEnd].lowerBound {
                runEnd += 1
            }
            let run = Array(runStart..<runEnd)
            guard run.count > 1 else {
                append(subtitles[cursor])
                cursor = runEnd
                continue
            }

            let sourceSubtitle = subtitles[runStart]
            let preservesSourceTextAndMetadata = run.allSatisfy { index in
                let piece = subtitles[index]
                return piece.text == sourceSubtitle.text
                    && piece.speaker == sourceSubtitle.speaker
                    && piece.speakerLineAssignments == sourceSubtitle.speakerLineAssignments
                    && piece.speakerAvatarLinePerformances
                        == sourceSubtitle.speakerAvatarLinePerformances
                    && piece.source == sourceSubtitle.source
            }
            guard preservesSourceTextAndMetadata else {
                // A same-lineage text mutation is a user edit, not a decoder
                // repeat. Keep every row and do not infer a new sentence split.
                for index in run { append(subtitles[index]) }
                cursor = runEnd
                continue
            }

            if preservedSplitSourceSubtitleIDs.contains(sourceID) {
                for index in run { append(subtitles[index]) }
                acceptedWordSplitCount += run.count - 1
                cursor = runEnd
                continue
            }

            let seams = run.dropLast().map { index in frameRanges[index].upperBound }
            let wordTimings = wordTimingsBySourceSubtitleID[sourceID] ?? []
            let trustedTexts = trustedWordSplitTexts(
                subtitle: sourceSubtitle,
                pieceIndices: run,
                frameRanges: frameRanges,
                wordTimings: wordTimings,
                vadSpeechRanges: vadSpeechRanges,
                fps: normalizedFPS
            )
            if let trustedTexts {
                for (offset, index) in run.enumerated() {
                    append(subtitles[index].updatingText(trustedTexts[offset]))
                }
                acceptedWordSplitCount += seams.count
            } else {
                let hasWordEvidence = !wordTimings.isEmpty
                if hasWordEvidence {
                    rejectedWordTimingSourceCount += 1
                } else {
                    missingWordTimingSourceCount += 1
                }
                let merged = sourceSubtitle.relocatingForClipReorder(
                    id: sourceSubtitle.id,
                    index: output.count + 1,
                    start: sourceSubtitle.start,
                    end: subtitles[runEnd - 1].end
                )
                append(merged)
                mergedUncertainPieceCount += run.count - 1
            }

            for seam in seams {
                let seamTime = FrameClockSync.time(for: seam, fps: normalizedFPS)
                if vadSpeechRanges.contains(where: { $0.start <= seamTime && seamTime < $0.end }) {
                    vadObservedBoundaryCount += 1
                }
            }
            cursor = runEnd
        }

        let metrics = ClipEditSubtitleReconciliationMetrics(
            inputPieceCount: subtitles.count,
            outputSubtitleCount: output.count,
            mergedUncertainPieceCount: mergedUncertainPieceCount,
            acceptedWordSplitCount: acceptedWordSplitCount,
            missingWordTimingSourceCount: missingWordTimingSourceCount,
            rejectedWordTimingSourceCount: rejectedWordTimingSourceCount,
            unsafeNonContiguousSourceCount: 0,
            vadObservedBoundaryCount: vadObservedBoundaryCount
        )
        return ClipEditSubtitleReconciliationResult(
            subtitles: output,
            metrics: metrics,
            isSafeToCommit: true
        )
    }

    /// Converts the reopen-safe speech asset into the word evidence consumed by
    /// Clip Edit. Only acoustically aligned word units are eligible; estimated
    /// grapheme/VAD units never become text split authority.
    nonisolated static func wordTimingsBySubtitleID(
        from analysis: SpeechTimelineAnalysis
    ) -> [UUID: [SubtitleWordTiming]] {
        let fps = analysis.canonicalFrameRate.framesPerSecond
        guard fps.isFinite, fps > 0 else { return [:] }
        let strategyByProvenanceID = Dictionary(
            uniqueKeysWithValues: analysis.provenanceTable.map {
                ($0.id, $0.provenance.strategyID)
            }
        )
        var result: [UUID: [SubtitleWordTiming]] = [:]
        for unit in analysis.units where unit.kind == .word {
            guard unit.timingQuality == .alignedAcoustic,
                  let parentID = unit.parentID,
                  parentID.hasPrefix("cue:"),
                  let subtitleID = UUID(uuidString: String(parentID.dropFirst(4))),
                  unit.canonicalFrameRange.end > unit.canonicalFrameRange.start else {
                continue
            }
            let range = unit.canonicalFrameRange
            result[subtitleID, default: []].append(
                SubtitleWordTiming(
                    text: unit.text,
                    tokenIDs: unit.tokenIDs,
                    provenanceStrategyID: unit.provenanceID.flatMap {
                        strategyByProvenanceID[$0]
                    },
                    start: FrameClockSync.time(for: range.start, fps: fps),
                    end: FrameClockSync.time(for: range.end, fps: fps),
                    probability: unit.confidence ?? 0
                )
            )
        }
        for sourceID in Array(result.keys) {
            result[sourceID]?.sort {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.end < $1.end
            }
        }
        return result
    }

    private nonisolated static func trustedWordSplitTexts(
        subtitle: SubtitleSegment,
        pieceIndices: [Int],
        frameRanges: [ClosedRange<Int>],
        wordTimings: [SubtitleWordTiming],
        vadSpeechRanges: [WaveformSpeechRange],
        fps: Double
    ) -> [String]? {
        guard let firstPiece = pieceIndices.first,
              let lastPiece = pieceIndices.last,
              frameRanges.indices.contains(firstPiece),
              frameRanges.indices.contains(lastPiece),
              wordTimings.count >= pieceIndices.count,
              wordTimings.allSatisfy({ timing in
                  timing.start.isFinite
                      && timing.end.isFinite
                      && timing.end > timing.start
                      && timing.probability >= SubtitleTimingPolicy.shippingDefault
                          .wordBoundaryMinimumProbability
                      && timing.provenanceStrategyID != nil
              }) else {
            return nil
        }
        let words = wordTimings.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            return $0.end < $1.end
        }
        let subtitleStartFrame = frameRanges[firstPiece].lowerBound
        let subtitleEndFrame = frameRanges[lastPiece].upperBound
        let wordFrames = words.map { timing in
            (
                start: FrameClockSync.frame(for: timing.start, fps: fps, mode: .nearest),
                end: FrameClockSync.frame(for: timing.end, fps: fps, mode: .nearest)
            )
        }
        guard wordFrames.allSatisfy({ word in
                  word.end > word.start
                      && word.end > subtitleStartFrame
                      && word.start < subtitleEndFrame
              }),
              zip(wordFrames, wordFrames.dropFirst()).allSatisfy({ pair in
                  pair.0.end > pair.0.start
                      && pair.0.start <= pair.1.start
                      && pair.0.end <= pair.1.end
              }) else {
            return nil
        }

        if !vadSpeechRanges.isEmpty {
            guard words.allSatisfy({ timing in
                vadSpeechRanges.contains { range in
                    max(timing.start, range.start) < min(timing.end, range.end)
                }
            }) else {
                return nil
            }
        }

        let normalizedText = subtitle.text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let recognizedText = words.map(\.text)
            .joined()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard normalizedText == recognizedText else { return nil }

        var owners: [Int] = []
        owners.reserveCapacity(words.count)
        for word in wordFrames {
            let owner = pieceIndices.indices.max { lhs, rhs in
                let lhsOverlap = overlap(word, with: frameRanges[pieceIndices[lhs]])
                let rhsOverlap = overlap(word, with: frameRanges[pieceIndices[rhs]])
                if lhsOverlap != rhsOverlap { return lhsOverlap < rhsOverlap }
                return lhs > rhs
            }
            guard let owner,
                  overlap(word, with: frameRanges[pieceIndices[owner]]) > 0 else {
                return nil
            }
            owners.append(owner)
        }
        guard owners == owners.sorted(),
              Set(owners) == Set(pieceIndices.indices) else {
            return nil
        }
        var wordCounts: [Int] = []
        for seamIndex in pieceIndices.indices.dropLast() {
            guard let firstWordAfterSeam = owners.firstIndex(where: { $0 > seamIndex }) else {
                return nil
            }
            wordCounts.append(
                words.prefix(firstWordAfterSeam).reduce(0) {
                    $0 + $1.text.filter { !$0.isWhitespace }.count
                }
            )
        }
        return splitText(
            subtitle.text,
            compactCharacterCounts: wordCounts
        )
    }

    private nonisolated static func overlap(
        _ word: (start: Int, end: Int),
        with piece: ClosedRange<Int>
    ) -> Int {
        max(0, min(word.end, piece.upperBound) - max(word.start, piece.lowerBound))
    }

    private nonisolated static func splitText(
        _ text: String,
        compactCharacterCounts: [Int]
    ) -> [String]? {
        guard !compactCharacterCounts.isEmpty,
              compactCharacterCounts.allSatisfy({ $0 > 0 }),
              compactCharacterCounts == compactCharacterCounts.sorted() else {
            return nil
        }
        let characters = Array(text)
        let totalCompactCount = characters.reduce(0) {
            $0 + ($1.isWhitespace ? 0 : 1)
        }
        guard compactCharacterCounts.allSatisfy({ $0 < totalCompactCount }) else {
            return nil
        }
        var pieces: [String] = []
        var start = 0
        var compactCount = 0
        for target in compactCharacterCounts {
            var end = start
            while end < characters.count, compactCount < target {
                if !characters[end].isWhitespace { compactCount += 1 }
                end += 1
            }
            while end < characters.count, characters[end].isWhitespace { end += 1 }
            let piece = String(characters[start..<end])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !piece.isEmpty else { return nil }
            pieces.append(piece)
            start = end
        }
        let tail = String(characters[start...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tail.isEmpty else { return nil }
        pieces.append(tail)
        return pieces
    }

    /// Precomputes subtitle-to-source ownership once at clip-reorder entry.
    /// Every live order then performs direct clip-ID bucket placement plus a
    /// linear gap merge, instead of rebuilding interval indexes, recovering
    /// source slices and sorting all rows on every display refresh.
    nonisolated struct ClipReorderPlan: Sendable {
        struct PreviewResult: Sendable {
            let subtitles: [SubtitleSegment]
            let frameRanges: [ClosedRange<Int>]
            let sourceSubtitleIDBySegmentID: [UUID: UUID]
            let subtitleReconciliationMetrics: ClipEditSubtitleReconciliationMetrics
        }

        private struct SourcePiece: Sendable {
            let id: UUID
            let ownerClipID: String
            let timelineStartFrame: Int
            let timelineEndFrame: Int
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
        private let wordTimingsBySourceSubtitleID: [UUID: [SubtitleWordTiming]]
        private let vadSpeechRanges: [WaveformSpeechRange]
        private let preservedSplitSourceSubtitleIDs: Set<UUID>
        private let preSplitTextByPieceID: [UUID: String]
        private let frameRateNumerator: Double
        private let frameRateDenominator: Double

        init?(
            previousClips: [AISSProjectMappedClip],
            subtitles: [SubtitleSegment],
            fps: Double,
            speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
            vadSpeechRanges: [WaveformSpeechRange] = []
        ) {
            guard Set(subtitles.map(\.id)).count == subtitles.count else { return nil }
            let rate = FrameTimeQuantizer.rate(for: fps)
            let numerator = Double(rate.numerator)
            let denominator = Double(rate.denominator)
            let wordEvidenceBySourceID = speechTimelineAnalysis.map {
                NLESubtitleTrimSync.wordTimingsBySubtitleID(from: $0)
            } ?? [:]
            frameRateNumerator = numerator
            frameRateDenominator = denominator
            previousClipCount = previousClips.count
            wordTimingsBySourceSubtitleID = wordEvidenceBySourceID
            self.vadSpeechRanges = vadSpeechRanges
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

            @inline(__always)
            func time(for frame: Int) -> TimeInterval {
                guard frame > 0 else { return 0 }
                return Double(frame) * denominator / numerator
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
            var preservedSplitSourceSubtitleIDs = Set<UUID>()
            var preSplitTextByPieceID: [UUID: String] = [:]
            let resolvedVADSpeechRanges = vadSpeechRanges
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
                        timelineStartFrame: overlapStartFrame,
                        timelineEndFrame: overlapEndFrame,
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
                            timelineStartFrame: piece.timelineStartFrame,
                            timelineEndFrame: piece.timelineEndFrame,
                            sourceStartFrame: piece.sourceStartFrame,
                            sourceEndFrame: piece.sourceEndFrame
                        )
                    }
                    : pieces
                rows.append(.sourceOwned(subtitle, stablePieces))
                let preSplitTexts: [UUID: String] = {
                    guard stablePieces.count > 1,
                          let wordTimings = wordEvidenceBySourceID[subtitle.id],
                          !wordTimings.isEmpty else {
                        return [:]
                    }
                    let evidencePieces = stablePieces.map { piece in
                        SubtitleSegment(
                            id: piece.id,
                            index: 1,
                            start: time(for: piece.timelineStartFrame),
                            end: time(for: piece.timelineEndFrame),
                            text: subtitle.text,
                            speaker: subtitle.speaker,
                            speakerLineAssignments: subtitle.speakerLineAssignments,
                            speakerAvatarLinePerformances: subtitle.speakerAvatarLinePerformances,
                            source: subtitle.source
                        )
                    }
                    let evidence = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
                        subtitles: evidencePieces,
                        sourceSubtitleIDBySegmentID: Dictionary(
                            uniqueKeysWithValues: evidencePieces.map {
                                ($0.id, subtitle.id)
                            }
                        ),
                        wordTimingsBySourceSubtitleID: [subtitle.id: wordTimings],
                        vadSpeechRanges: resolvedVADSpeechRanges,
                        fps: numerator / denominator
                    )
                    guard evidence.isSafeToCommit,
                          evidence.subtitles.count == stablePieces.count,
                          evidence.metrics.acceptedWordSplitCount == stablePieces.count - 1 else {
                        return [:]
                    }
                    return Dictionary(
                        uniqueKeysWithValues: evidence.subtitles.map { ($0.id, $0.text) }
                    )
                }()
                if preSplitTexts.count == stablePieces.count {
                    preservedSplitSourceSubtitleIDs.insert(subtitle.id)
                    preSplitTextByPieceID.merge(preSplitTexts) { _, latest in latest }
                }
                for piece in stablePieces {
                    ownedTemplates[piece.ownerClipID, default: []].append(
                        OwnedPlacementTemplate(
                            id: piece.id,
                            subtitle: preSplitTexts[piece.id].map {
                                subtitle.updatingText($0)
                            } ?? subtitle,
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
            self.preservedSplitSourceSubtitleIDs = preservedSplitSourceSubtitleIDs
            self.preSplitTextByPieceID = preSplitTextByPieceID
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
            func unsplitPreview(
                _ rows: [SubtitleSegment], ranges: [ClosedRange<Int>], sourceIDs: [UUID: UUID]
            ) -> PreviewResult {
                return PreviewResult(
                    subtitles: rows,
                    frameRanges: ranges,
                    sourceSubtitleIDBySegmentID: sourceIDs,
                    subtitleReconciliationMetrics: ClipEditSubtitleReconciliationMetrics(
                        inputPieceCount: rows.count,
                        outputSubtitleCount: rows.count,
                        mergedUncertainPieceCount: 0,
                        acceptedWordSplitCount: 0,
                        missingWordTimingSourceCount: 0,
                        rejectedWordTimingSourceCount: 0,
                        unsafeNonContiguousSourceCount: 0,
                        vadObservedBoundaryCount: 0
                    )
                )
            }

            guard hasSourceOwnedRows else {
                return unsplitPreview(
                    sourceRows, ranges: sourceFrameRanges,
                    sourceIDs: Dictionary(uniqueKeysWithValues: sourceRows.map { ($0.id, $0.id) })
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
                            let pieceSubtitle = preSplitTextByPieceID[piece.id].map {
                                subtitle.updatingText($0)
                            } ?? subtitle
                            placements.append(PreparedPlacement(
                                id: piece.id,
                                subtitle: pieceSubtitle,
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
            var sourceSubtitleIDBySegmentID: [UUID: UUID] = [:]
            sourceSubtitleIDBySegmentID.reserveCapacity(placements.count)
            var allIDsUnchanged = true
            for (offset, placement) in placements.enumerated() {
                let index = offset + 1
                let subtitle = placement.subtitle
                // Reconciliation keeps the first piece's ID. A sentence without
                // a proven word split must keep its original links after a move.
                let keepsSourceID = placement.id != subtitle.id
                    && !preservedSplitSourceSubtitleIDs.contains(subtitle.id)
                    && sourceSubtitleIDBySegmentID[subtitle.id] == nil
                let resultID = keepsSourceID ? subtitle.id : placement.id
                if placement.id == subtitle.id,
                   index == subtitle.index,
                   placement.start == subtitle.start,
                   placement.end == subtitle.end {
                    result.append(subtitle)
                } else {
                    result.append(subtitle.relocatingForClipReorder(
                        id: resultID,
                        index: index,
                        start: placement.start,
                        end: placement.end
                    ))
                }
                if placement.id != subtitle.id { allIDsUnchanged = false }
                sourceSubtitleIDBySegmentID[resultID] = subtitle.id
            }

            func ranges(for rows: [SubtitleSegment]) -> [ClosedRange<Int>] {
                rows.map { subtitle in
                    let startFrame = frame(for: subtitle.start)
                    return startFrame...max(startFrame + 1, frame(for: subtitle.end))
                }
            }

            // Each original occurs exactly once. These rows already have final
            // indices, so there is no seam to merge, split, or reject.
            if allIDsUnchanged && sourceSubtitleIDBySegmentID.count == result.count {
                return unsplitPreview(result, ranges: ranges(for: result), sourceIDs: sourceSubtitleIDBySegmentID)
            }

            let reconciliation = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
                subtitles: result,
                sourceSubtitleIDBySegmentID: sourceSubtitleIDBySegmentID,
                wordTimingsBySourceSubtitleID: [:],
                vadSpeechRanges: vadSpeechRanges,
                preservedSplitSourceSubtitleIDs: preservedSplitSourceSubtitleIDs,
                fps: frameRateNumerator / frameRateDenominator
            )
            guard reconciliation.isSafeToCommit else { return nil }
            let presentedIDs = Set(reconciliation.subtitles.map(\.id))
            return PreviewResult(
                subtitles: reconciliation.subtitles,
                frameRanges: ranges(for: reconciliation.subtitles),
                sourceSubtitleIDBySegmentID: sourceSubtitleIDBySegmentID.filter { presentedIDs.contains($0.key) },
                subtitleReconciliationMetrics: reconciliation.metrics
            )
        }
    }

    nonisolated static func recomputedSubtitles(
        previousClips: [AISSProjectMappedClip],
        updatedClips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment],
        fps: Double,
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        vadSpeechRanges: [WaveformSpeechRange] = []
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
        // Re-evaluating the same cuts still needs the normal row ordering pass.
        var isPureClipReorder = hasStableClipOrder && previousClips == updatedClips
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
        lazy var wordEvidence = speechTimelineAnalysis.map { wordTimingsBySubtitleID(from: $0) } ?? [:]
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
            guard previousOverlaps.contains(where: {
                      $0.timelineStartFrame <= startFrame && startFrame < $0.timelineEndFrame
                  }) else {
                // A structural timeline gap outside media has no source slice.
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
            // One source silence can span several analyzed clips. Coalesce
            // only its touching surviving pieces, preserving one visible row
            // and its identity; never bridge a real timeline hole or caption.
            if subtitle.isGap, recomputed.count - placementStartIndex > 1 {
                let placementEndIndex = recomputed.count
                var writeIndex = placementStartIndex
                for readIndex in placementStartIndex..<placementEndIndex {
                    let piece = recomputed[readIndex]
                    if writeIndex > placementStartIndex,
                       frame(for: recomputed[writeIndex - 1].end)
                            == frame(for: piece.start) {
                        let previous = recomputed[writeIndex - 1]
                        recomputed[writeIndex - 1] = previous.updatingTiming(
                            start: previous.start,
                            end: piece.end
                        )
                    } else {
                        recomputed[writeIndex] = piece
                        writeIndex += 1
                    }
                }
                recomputed.removeLast(placementEndIndex - writeIndex)
            }
            let placementCount = recomputed.count - placementStartIndex
            if placementCount > 1 {
                // As in ClipReorderPlan, allocate words on the original clock,
                // then reconcile one source row in *destination* frame order.
                // A new cut, trim or deletion still uses the ordinary split below.
                var splitTexts: [String]?
                if isPureClipReorder, !subtitle.isGap {
                    if let words = wordEvidence[subtitle.id] {
                        let ranges = previousOverlaps.compactMap { clip -> ClosedRange<Int>? in
                            let a = max(startFrame, clip.timelineStartFrame)
                            let b = min(endFrame, clip.timelineEndFrame)
                            return a < b ? a...b : nil
                        }
                        if ranges.count == placementCount,
                           zip(ranges, ranges.dropFirst()).allSatisfy({ $0.upperBound == $1.lowerBound }) {
                            splitTexts = trustedWordSplitTexts(
                                subtitle: subtitle, pieceIndices: Array(ranges.indices), frameRanges: ranges,
                                wordTimings: words, vadSpeechRanges: vadSpeechRanges, fps: fps
                            )
                        }
                    }
                    if splitTexts == nil {
                        // All placements still carry the source ID here. Don't mint
                        // new IDs for an intact cue or detach its linked artwork.
                        let result = reconcileClipEditSubtitlePieces(
                            subtitles: recomputed[placementStartIndex...].sorted { $0.start < $1.start },
                            sourceSubtitleIDBySegmentID: [subtitle.id: subtitle.id],
                            fps: fps
                        )
                        if result.isSafeToCommit, result.subtitles.count == 1, let merged = result.subtitles.first {
                            recomputed.removeLast(placementCount)
                            recomputed.append(subtitle.relocatingForClipReorder(
                                id: subtitle.id, index: placementStartIndex + 1,
                                start: merged.start, end: merged.end
                            ))
                            continue
                        }
                    }
                }
                for index in placementStartIndex..<recomputed.count {
                    let segment = recomputed[index]
                    recomputed[index] = SubtitleSegment(
                        id: subtitle.isGap && index == placementStartIndex
                            ? subtitle.id : UUID(),
                        index: segment.index,
                        start: segment.start,
                        end: segment.end,
                        text: splitTexts?[index - placementStartIndex] ?? segment.text,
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
