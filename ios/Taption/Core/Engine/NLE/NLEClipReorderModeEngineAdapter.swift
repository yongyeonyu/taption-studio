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

    nonisolated struct PreviewPlan: Equatable, Sendable {
        let clips: [AISSProjectMappedClip]
        let subtitles: [SubtitleSegment]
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
                packaged = updated
                return previewPlan()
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
            for (index, slice) in plan.subtitles.enumerated() {
                guard let source = sourceSubtitlesByID[slice.sourceSubtitleID] else {
                    return nil
                }
                relocated.append(source.relocatingForClipReorder(
                    id: slice.id,
                    index: index,
                    start: FrameClockSync.time(for: slice.startFrame, fps: timelineFPS),
                    end: FrameClockSync.time(for: slice.endFrame, fps: timelineFPS)
                ))
            }
            return PreviewPlan(
                clips: clips,
                subtitles: relocated,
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
        projectionCache: ProjectionCache? = nil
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
        return Snapshot(
            packaged: packaged,
            sourceClips: clips,
            sourceVideoClipIDs: packagedClips
                .filter(\.isVideo)
                .sorted(by: packageTimelineOrder)
                .map(\.id),
            sourceSubtitlesByID: Dictionary(
                uniqueKeysWithValues: realSubtitles.map { ($0.id, $0) }
            ),
            timelineFPS: fps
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
