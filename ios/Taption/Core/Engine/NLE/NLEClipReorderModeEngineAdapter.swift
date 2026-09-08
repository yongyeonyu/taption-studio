import TaptionCoreEngine

/// App-facing seam for the package-owned clip reorder session policy.
nonisolated enum NLEClipReorderModeEngineAdapter {
    nonisolated struct Snapshot: Equatable, Sendable {
        fileprivate var packaged: NLEClipReorderModeSnapshot

        var orderedClipIDs: [String] { packaged.orderedClipIDs }
        var sourceClipIDs: [String] { packaged.sourceClipIDs }
        var canReorder: Bool { packaged.canReorder }
        var hasChanges: Bool { packaged.hasChanges }
        var revision: Int { packaged.revision }

        mutating func move(
            clipID: String,
            to targetIndex: Int,
            expectedRevision: Int
        ) -> Bool? {
            switch NLEClipReorderModePolicy.move(
                clipID: clipID,
                to: targetIndex,
                expectedRevision: expectedRevision,
                in: &packaged
            ) {
            case .success(let changed):
                return changed
            case .failure:
                return nil
            }
        }

        mutating func reset() -> Bool {
            guard packaged.hasChanges else { return false }
            packaged = NLEClipReorderModePolicy.cancel(packaged)
            return true
        }
    }

    static func begin(clipIDs: [String]) -> Snapshot? {
        guard case let .success(snapshot) = NLEClipReorderModePolicy.begin(
            clipIDs: clipIDs
        ) else {
            return nil
        }
        return Snapshot(packaged: snapshot)
    }

    static func moving(
        clipID: String,
        to targetIndex: Int,
        expectedRevision: Int,
        in snapshot: Snapshot
    ) -> Snapshot? {
        guard case let .success(updated) = NLEClipReorderModePolicy.moving(
            clipID: clipID,
            to: targetIndex,
            expectedRevision: expectedRevision,
            in: snapshot.packaged
        ) else {
            return nil
        }
        return Snapshot(packaged: updated)
    }
}

/// App-model conversion seam for the package-owned Clip Edit session.
nonisolated enum NLEClipEditSessionEngineAdapter {
    typealias ProjectionCache = NLEClipEditProjectionCache

    nonisolated struct ProjectionCacheMetrics: Equatable, Sendable {
        let sourceTotalFrames: Int
        let clipCount: Int
        let subtitleCount: Int
        let subtitlePieceCount: Int
        let transitionCount: Int
        let transitionDetailCount: Int
    }

    private nonisolated struct PrecomputedSubtitleFragments: Sendable {
        let textBySegmentID: [UUID: String]
        let sourceSubtitleIDs: Set<UUID>

        static let empty = PrecomputedSubtitleFragments(
            textBySegmentID: [:],
            sourceSubtitleIDs: []
        )
    }

    nonisolated struct PreviewPlan: Equatable, Sendable {
        let clips: [AISSProjectMappedClip]
        let subtitles: [SubtitleSegment]
        let sourceSubtitleIDBySegmentID: [UUID: UUID]
        let subtitleReconciliationMetrics:
            NLESubtitleTrimSync.ClipEditSubtitleReconciliationMetrics
        let transitions: [NLEClipTransition]
        let transitionDetails: [NLEClipTransitionDetails]
        let selectedClipID: String?
        let focusFrame: Int
        let deletedClipIDs: Set<String>
        let removedTransitionCount: Int
        let hasChanges: Bool
    }

    nonisolated struct Snapshot: Equatable, Sendable {
        fileprivate var packaged: NLEClipEditSessionSnapshot
        fileprivate let sourceClips: [AISSProjectMappedClip]
        fileprivate let sourceVideoClipIDs: [String]
        fileprivate let sourceSubtitlesByID: [UUID: SubtitleSegment]
        fileprivate let timelineFPS: Double
        fileprivate let vadSpeechRanges: [WaveformSpeechRange]
        fileprivate let preSplitTextBySegmentID: [UUID: String]
        fileprivate let preservedSplitSourceSubtitleIDs: Set<UUID>

        var orderedClipIDs: [String] { packaged.orderedClipIDs }
        var sourceClipIDs: [String] { sourceVideoClipIDs }
        var selectedClipID: String? { packaged.selectedClipID }
        var focusFrame: Int { packaged.focusFrame }
        var canReorder: Bool { packaged.clipCount > 1 }
        var canDeleteSelection: Bool { packaged.canDeleteSelection }
        var hasChanges: Bool { packaged.hasChanges }
        var revision: Int { packaged.revision }
        var usedProjectionCache: Bool { packaged.usedPreparedProjectionCache }

        mutating func select(clipID: String) -> Bool {
            switch NLEClipEditSessionPolicy.select(
                clipID: clipID,
                expectedRevision: packaged.revision,
                in: packaged
            ) {
            case .failure:
                return false
            case .success(let updated):
                packaged = updated
                return true
            }
        }

        mutating func move(clipID: String, to targetIndex: Int) -> Bool? {
            switch NLEClipEditSessionPolicy.move(
                clipID: clipID,
                to: targetIndex,
                expectedRevision: packaged.revision,
                in: &packaged
            ) {
            case .failure:
                return nil
            case .success(let changed):
                return changed
            }
        }

        mutating func stageDeleteSelected() -> PreviewPlan? {
            guard let selectedClipID else { return nil }
            switch NLEClipEditSessionPolicy.stageDelete(
                selectedClipID: selectedClipID,
                expectedRevision: packaged.revision,
                in: packaged
            ) {
            case .failure:
                return nil
            case .success(let updated):
                var candidate = self
                candidate.packaged = updated
                guard let preview = candidate.previewPlan() else { return nil }
                packaged = updated
                return preview
            }
        }

        mutating func reset() -> PreviewPlan? {
            guard packaged.hasChanges else { return nil }
            packaged = NLEClipEditSessionPolicy.reset(packaged)
            return previewPlan()
        }

        func previewPlan() -> PreviewPlan? {
            guard case let .success(plan) = NLEClipEditSessionPolicy.confirm(packaged),
                  let clips = NLESingleVideoTrackEngineAdapter.rebuild(
                      plan.clips,
                      originals: sourceClips,
                      splitTemplateID: sourceClips.first?.id ?? "",
                      timelineFPS: timelineFPS
                  ) else {
                return nil
            }
            var relocated: [SubtitleSegment] = []
            relocated.reserveCapacity(plan.subtitles.count)
            var sourceSubtitleIDBySegmentID: [UUID: UUID] = [:]
            sourceSubtitleIDBySegmentID.reserveCapacity(plan.subtitles.count)
            var pieceIDsBySourceSubtitleID: [UUID: [UUID]] = [:]
            for slice in plan.subtitles {
                pieceIDsBySourceSubtitleID[slice.sourceSubtitleID, default: []].append(slice.id)
            }
            let trustedSourceSubtitleIDs = Set<UUID>(
                pieceIDsBySourceSubtitleID.compactMap { sourceID, pieceIDs in
                    guard preservedSplitSourceSubtitleIDs.contains(sourceID),
                          pieceIDs.allSatisfy({ preSplitTextBySegmentID[$0] != nil }) else {
                        return nil
                    }
                    return sourceID
                }
            )
            for (index, slice) in plan.subtitles.enumerated() {
                guard let source = sourceSubtitlesByID[slice.sourceSubtitleID] else {
                    return nil
                }
                let relocatedSubtitle = source.relocatingForClipReorder(
                    id: slice.id,
                    index: index,
                    start: FrameClockSync.time(for: slice.startFrame, fps: timelineFPS),
                    end: FrameClockSync.time(for: slice.endFrame, fps: timelineFPS)
                )
                if trustedSourceSubtitleIDs.contains(slice.sourceSubtitleID),
                   let text = preSplitTextBySegmentID[slice.id] {
                    relocated.append(relocatedSubtitle.updatingText(text))
                } else {
                    relocated.append(relocatedSubtitle)
                }
                sourceSubtitleIDBySegmentID[slice.id] = slice.sourceSubtitleID
            }
            let reconciliation = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
                subtitles: relocated,
                sourceSubtitleIDBySegmentID: sourceSubtitleIDBySegmentID,
                wordTimingsBySourceSubtitleID: [:],
                vadSpeechRanges: vadSpeechRanges,
                preservedSplitSourceSubtitleIDs: trustedSourceSubtitleIDs,
                fps: timelineFPS
            )
            guard reconciliation.isSafeToCommit else {
                return nil
            }
            let presentedIDs = Set(reconciliation.subtitles.map(\.id))
            return PreviewPlan(
                clips: clips,
                subtitles: reconciliation.subtitles,
                sourceSubtitleIDBySegmentID: sourceSubtitleIDBySegmentID.filter { presentedIDs.contains($0.key) },
                subtitleReconciliationMetrics: reconciliation.metrics,
                transitions: plan.transitions,
                transitionDetails: plan.transitionDetails,
                selectedClipID: plan.selectedClipID,
                focusFrame: plan.focusFrame,
                deletedClipIDs: plan.deletedClipIDs,
                removedTransitionCount: plan.removedTransitions.count,
                hasChanges: plan.hasChanges
            )
        }
    }

    static func begin(
        clips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        selectedClipID: String?,
        timelineFPS: Double,
        projectionCache: ProjectionCache? = nil,
        speechTimelineAnalysis: SpeechTimelineAnalysis? = nil,
        vadSpeechRanges: [WaveformSpeechRange] = []
    ) -> Snapshot? {
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        let realSubtitles = subtitles.filter { !$0.isGap }
        guard Set(realSubtitles.map(\.id)).count == realSubtitles.count else {
            return nil
        }
        let packagedSubtitles = realSubtitles.map { subtitle in
            let startFrame = max(0, FrameClockSync.frame(for: subtitle.start, fps: fps))
            return NLEClipEditSubtitleSlice(
                id: subtitle.id,
                startFrame: startFrame,
                endFrame: max(
                    startFrame + 1,
                    FrameClockSync.frame(for: subtitle.end, fps: fps)
                )
            )
        }
        let packagedClips = clips.map(packageClip)
        guard case let .success(packaged) = NLEClipEditSessionPolicy.begin(
            clips: packagedClips,
            subtitles: packagedSubtitles,
            transitions: transitions,
            transitionDetails: transitionDetails,
            selectedClipID: selectedClipID,
            timelineFPS: fps,
            projectionCache: projectionCache
        ) else {
            return nil
        }
        let sourceSubtitlesByID = Dictionary(
            uniqueKeysWithValues: realSubtitles.map { ($0.id, $0) }
        )
        let sourceVideoClipIDs = packagedClips
            .filter(\.isVideo)
            .sorted(by: packageTimelineOrder)
            .map(\.id)
        let preSplit = NLEClipEditSessionEngineAdapter.precomputedSubtitleFragments(
            packagedClips: packagedClips,
            packagedSubtitles: packagedSubtitles,
            transitions: transitions,
            transitionDetails: transitionDetails,
            projectionCache: projectionCache,
            sourceVideoClipIDs: sourceVideoClipIDs,
            sourceSubtitlesByID: sourceSubtitlesByID,
            speechTimelineAnalysis: speechTimelineAnalysis,
            vadSpeechRanges: vadSpeechRanges,
            fps: fps
        )
        return Snapshot(
            packaged: packaged,
            sourceClips: clips,
            sourceVideoClipIDs: sourceVideoClipIDs,
            sourceSubtitlesByID: sourceSubtitlesByID,
            timelineFPS: fps,
            vadSpeechRanges: vadSpeechRanges,
            preSplitTextBySegmentID: preSplit.textBySegmentID,
            preservedSplitSourceSubtitleIDs: preSplit.sourceSubtitleIDs
        )
    }

    static func makeProjectionCache(
        clips: [AISSProjectMappedClip],
        subtitles: [SubtitleSegment],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        timelineFPS: Double
    ) -> ProjectionCache? {
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        let realSubtitles = subtitles.filter { !$0.isGap }
        guard Set(realSubtitles.map(\.id)).count == realSubtitles.count else {
            return nil
        }
        let packagedSubtitles = realSubtitles.map { subtitle in
            let startFrame = max(0, FrameClockSync.frame(for: subtitle.start, fps: fps))
            return NLEClipEditSubtitleSlice(
                id: subtitle.id,
                startFrame: startFrame,
                endFrame: max(
                    startFrame + 1,
                    FrameClockSync.frame(for: subtitle.end, fps: fps)
                )
            )
        }
        return ProjectionCache(
            clips: clips.map(packageClip),
            subtitles: packagedSubtitles,
            transitions: transitions,
            transitionDetails: transitionDetails,
            timelineFPS: fps
        )
    }

    static func projectionCacheMetrics(
        _ projectionCache: ProjectionCache
    ) -> ProjectionCacheMetrics {
        ProjectionCacheMetrics(
            sourceTotalFrames: projectionCache.sourceTotalFrames,
            clipCount: projectionCache.clipCount,
            subtitleCount: projectionCache.subtitleCount,
            subtitlePieceCount: projectionCache.subtitlePieceCount,
            transitionCount: projectionCache.transitionCount,
            transitionDetailCount: projectionCache.transitionDetailCount
        )
    }

    private static func precomputedSubtitleFragments(
        packagedClips: [NLETimelineClip],
        packagedSubtitles: [NLEClipEditSubtitleSlice],
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails],
        projectionCache: ProjectionCache?,
        sourceVideoClipIDs: [String],
        sourceSubtitlesByID: [UUID: SubtitleSegment],
        speechTimelineAnalysis: SpeechTimelineAnalysis?,
        vadSpeechRanges: [WaveformSpeechRange],
        fps: Double
    ) -> PrecomputedSubtitleFragments {
        let cache = projectionCache?.matches(
            clips: packagedClips,
            subtitles: packagedSubtitles,
            transitions: transitions,
            transitionDetails: transitionDetails,
            timelineFPS: fps
        ) == true
            ? projectionCache
            : ProjectionCache(
                clips: packagedClips,
                subtitles: packagedSubtitles,
                transitions: transitions,
                transitionDetails: transitionDetails,
                timelineFPS: fps
            )
        guard let cache,
              case let .success(materialized) = cache.materialize(
                  orderedClipIDs: sourceVideoClipIDs
              ) else {
            return .empty
        }
        var evidenceSubtitles: [SubtitleSegment] = []
        evidenceSubtitles.reserveCapacity(materialized.subtitles.count)
        var sourceSubtitleIDBySegmentID: [UUID: UUID] = [:]
        sourceSubtitleIDBySegmentID.reserveCapacity(materialized.subtitles.count)
        for (index, slice) in materialized.subtitles.enumerated() {
            guard let source = sourceSubtitlesByID[slice.sourceSubtitleID] else {
                return .empty
            }
            let subtitle = source.relocatingForClipReorder(
                id: slice.id,
                index: index + 1,
                start: FrameClockSync.time(for: slice.startFrame, fps: fps),
                end: FrameClockSync.time(for: slice.endFrame, fps: fps)
            )
            evidenceSubtitles.append(subtitle)
            sourceSubtitleIDBySegmentID[slice.id] = slice.sourceSubtitleID
        }
        let wordTimings = speechTimelineAnalysis.map {
            NLESubtitleTrimSync.wordTimingsBySubtitleID(from: $0)
        } ?? [:]
        let evidence = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
            subtitles: evidenceSubtitles,
            sourceSubtitleIDBySegmentID: sourceSubtitleIDBySegmentID,
            wordTimingsBySourceSubtitleID: wordTimings,
            vadSpeechRanges: vadSpeechRanges,
            fps: fps
        )
        guard evidence.isSafeToCommit else { return .empty }
        var inputCountsBySourceID: [UUID: Int] = [:]
        for sourceID in sourceSubtitleIDBySegmentID.values {
            inputCountsBySourceID[sourceID, default: 0] += 1
        }
        var outputCountsBySourceID: [UUID: Int] = [:]
        for subtitle in evidence.subtitles {
            if let sourceID = sourceSubtitleIDBySegmentID[subtitle.id] {
                outputCountsBySourceID[sourceID, default: 0] += 1
            }
        }
        let trustedSourceIDs = Set<UUID>(
            inputCountsBySourceID.compactMap { sourceID, inputCount -> UUID? in
                guard inputCount > 1,
                      outputCountsBySourceID[sourceID] == inputCount else {
                    return nil
                }
                return sourceID
            }
        )
        let textBySegmentID = evidence.subtitles.reduce(into: [UUID: String]()) {
            guard let sourceID = sourceSubtitleIDBySegmentID[$1.id],
                  trustedSourceIDs.contains(sourceID) else { return }
            $0[$1.id] = $1.text
        }
        let trustedPieceCount = materialized.subtitles.reduce(into: 0) { count, slice in
            if trustedSourceIDs.contains(slice.sourceSubtitleID) { count += 1 }
        }
        guard textBySegmentID.count == trustedPieceCount else {
            return .empty
        }
        return PrecomputedSubtitleFragments(
            textBySegmentID: textBySegmentID,
            sourceSubtitleIDs: trustedSourceIDs
        )
    }

    private static func packageTimelineOrder(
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
}
