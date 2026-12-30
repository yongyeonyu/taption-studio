import AVFoundation
import Foundation
import TaptionCoreEngine

/// Immutable slot layout built once when clip-reorder mode begins. The regular
/// package edit path validates and converts the full document twice, which is
/// appropriate for a durable command but too expensive for a live preview.
/// This plan reuses the already validated source clips and changes only order
/// plus timeline slot bounds; confirm still registers the ordinary document
/// transaction and Undo snapshot.
nonisolated struct NLEClipReorderPreviewLayoutPlan: Sendable {
    private let sourceClips: [AISSProjectMappedClip]
    private let sourceVideoClips: [AISSProjectMappedClip]
    private let sourceVideoIndexByID: [String: Int]
    private let slotOrders: [Int]
    private let slotGaps: [Int]
    private let firstTimelineStartFrame: Int
    private let timelineFPS: Double
    private let containsOnlyVideo: Bool
    let linkLayout: NLEClipLinkLayout?

    init?(clips: [AISSProjectMappedClip], timelineFPS: Double, owners: [String: String] = [:]) {
        linkLayout = clips.contains { $0.isDeleted && NLETrimClock.isTrimID($0.id) }
            ? NLEClipLinkLayout(clips, fps: timelineFPS, owners: owners) : nil
        let orderedVideo = clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard orderedVideo.count > 1,
              Set(clips.map(\.id)).count == clips.count,
              let first = orderedVideo.first,
              orderedVideo.allSatisfy({ clip in
                  clip.timelineTrackID == first.timelineTrackID
                      && clip.timelineTrackType == first.timelineTrackType
                      && clip.timelineTrackOrder == first.timelineTrackOrder
                      && clip.timelineStartFrame >= 0
                      && clip.timelineEndFrame > clip.timelineStartFrame
              }),
              zip(orderedVideo, orderedVideo.dropFirst()).allSatisfy({ pair in
                  pair.0.timelineEndFrame <= pair.1.timelineStartFrame
              }) else {
            return nil
        }
        let ids = orderedVideo.map(\.id)
        sourceClips = clips
        sourceVideoClips = orderedVideo
        sourceVideoIndexByID = Dictionary(
            uniqueKeysWithValues: ids.enumerated().map { ($0.element, $0.offset) }
        )
        slotOrders = orderedVideo.map(\.order)
        slotGaps = zip(orderedVideo, orderedVideo.dropFirst()).map { previous, next in
            max(0, next.timelineStartFrame - previous.timelineEndFrame)
        }
        firstTimelineStartFrame = first.timelineStartFrame
        self.timelineFPS = FrameClockSync.normalizeFPS(timelineFPS)
        containsOnlyVideo = clips.allSatisfy(\.isVideoTimelineClip)
    }

    func reorderedClips(orderedClipIDs requested: [String]) -> [AISSProjectMappedClip]? {
        let orderedClipIDs = linkLayout?.grouped(requested) ?? requested
        guard orderedClipIDs.count == sourceVideoClips.count else {
            return nil
        }
        var reordered: [AISSProjectMappedClip] = []
        reordered.reserveCapacity(orderedClipIDs.count)
        var usedSourceOffsets = Array(
            repeating: false,
            count: sourceVideoClips.count
        )
        var cursor = firstTimelineStartFrame
        for (index, clipID) in orderedClipIDs.enumerated() {
            guard let sourceOffset = sourceVideoIndexByID[clipID],
                  !usedSourceOffsets[sourceOffset] else { return nil }
            usedSourceOffsets[sourceOffset] = true
            let clip = sourceVideoClips[sourceOffset]
            let frameCount = max(1, clip.timelineEndFrame - clip.timelineStartFrame)
            let (endFrame, endOverflow) = cursor.addingReportingOverflow(frameCount)
            guard !endOverflow else { return nil }
            let order = slotOrders[index]
            if clip.order == order,
               clip.timelineStartFrame == cursor,
               clip.timelineEndFrame == endFrame {
                reordered.append(clip)
            } else {
                reordered.append(Self.remapping(
                    clip,
                    order: order,
                    timelineStartFrame: cursor,
                    timelineEndFrame: endFrame,
                    timelineFPS: timelineFPS
                ))
            }
            cursor = endFrame
            if slotGaps.indices.contains(index) {
                let (nextCursor, gapOverflow) = cursor.addingReportingOverflow(slotGaps[index])
                guard !gapOverflow else { return nil }
                cursor = nextCursor
            }
        }
        guard !containsOnlyVideo else { return reordered }

        let replacements = Dictionary(uniqueKeysWithValues: reordered.map { ($0.id, $0) })
        return sourceClips.map { clip in
            clip.isVideoTimelineClip ? (replacements[clip.id] ?? clip) : clip
        }.sorted(by: Self.canonicalTimelineOrder)
    }

    private static func remapping(
        _ clip: AISSProjectMappedClip,
        order: Int,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        timelineFPS: Double
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: clip.id,
            timelineTrackID: clip.timelineTrackID,
            timelineTrackType: clip.timelineTrackType,
            timelineTrackOrder: clip.timelineTrackOrder,
            order: order,
            kind: clip.kind,
            sourceURL: clip.sourceURL,
            displayName: clip.displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: timelineFPS),
            timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: timelineFPS),
            sourceFrameCount: clip.sourceFrameCount,
            sourceDuration: clip.sourceDuration,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceStart: clip.sourceStart,
            sourceEnd: clip.sourceEnd,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceMediaDuration: clip.sourceMediaDuration,
            fps: clip.fps,
            sourceSize: clip.sourceSize,
            sourceInstanceID: clip.sourceInstanceID,
            isDeleted: clip.isDeleted
        )
    }

    private static func canonicalTimelineOrder(
        _ lhs: AISSProjectMappedClip,
        _ rhs: AISSProjectMappedClip
    ) -> Bool {
        if lhs.timelineTrackOrder != rhs.timelineTrackOrder {
            return lhs.timelineTrackOrder < rhs.timelineTrackOrder
        }
        if lhs.timelineTrackType != rhs.timelineTrackType {
            return lhs.timelineTrackType < rhs.timelineTrackType
        }
        if lhs.timelineStartFrame != rhs.timelineStartFrame {
            return lhs.timelineStartFrame < rhs.timelineStartFrame
        }
        if lhs.timelineEndFrame != rhs.timelineEndFrame {
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.id < rhs.id
    }
}

/// Frame-native VAD ownership prepared once for a pure clip reorder. The
/// general speech-range remapper supports trim, delete and topology changes,
/// but its range-by-clip scan is unnecessary while IDs and source bounds stay
/// fixed. This plan reduces every display preview to two ordered linear passes:
/// clip-owned range placement and preservation of still-uncovered gap ranges.
nonisolated struct NLEClipReorderSpeechPreviewPlan: Sendable {
    private struct FrameRange: Sendable {
        var start: Int
        var end: Int
    }

    private struct OwnedPiece: Sendable {
        let localStartFrame: Int
        let localEndFrame: Int
    }

    private let previousClipsByID: [String: AISSProjectMappedClip]
    private let previousClipCount: Int
    private let ownedPiecesByClipID: [String: [OwnedPiece]]
    private let ownedPieceCount: Int
    private let gapRanges: [FrameRange]
    private let frameRateNumerator: Double
    private let frameRateDenominator: Double

    init?(
        previousClips: [AISSProjectMappedClip],
        ranges: [WaveformSpeechRange],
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

        let orderedClips = previousClips.sorted { lhs, rhs in
            if lhs.timelineStartFrame != rhs.timelineStartFrame {
                return lhs.timelineStartFrame < rhs.timelineStartFrame
            }
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        guard let first = orderedClips.first,
              orderedClips.allSatisfy({ clip in
                  clip.timelineTrackID == first.timelineTrackID
                      && clip.timelineTrackType == first.timelineTrackType
                      && clip.timelineTrackOrder == first.timelineTrackOrder
                      && clip.timelineEndFrame > clip.timelineStartFrame
              }),
              zip(orderedClips, orderedClips.dropFirst()).allSatisfy({ pair in
                  pair.0.timelineEndFrame <= pair.1.timelineStartFrame
              }) else {
            return nil
        }

        @inline(__always)
        func frame(for time: TimeInterval) -> Int {
            guard time.isFinite, time > 0 else { return 0 }
            return Int(
                (time * numerator / denominator)
                    .rounded(.toNearestOrAwayFromZero)
            )
        }

        var normalizedRanges = ranges.map { range in
            let start = frame(for: range.start)
            return FrameRange(
                start: start,
                end: max(start + 1, frame(for: range.end))
            )
        }.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }
        if normalizedRanges.count > 1 {
            var merged: [FrameRange] = []
            merged.reserveCapacity(normalizedRanges.count)
            for range in normalizedRanges {
                if let lastIndex = merged.indices.last,
                   range.start <= merged[lastIndex].end {
                    merged[lastIndex].end = max(merged[lastIndex].end, range.end)
                } else {
                    merged.append(range)
                }
            }
            normalizedRanges = merged
        }

        var owned: [String: [OwnedPiece]] = [:]
        var gaps: [FrameRange] = []
        var clipCursor = 0
        for range in normalizedRanges {
            while clipCursor < orderedClips.count,
                  orderedClips[clipCursor].timelineEndFrame <= range.start {
                clipCursor += 1
            }
            var cursor = range.start
            var clipIndex = clipCursor
            while clipIndex < orderedClips.count {
                let clip = orderedClips[clipIndex]
                guard clip.timelineStartFrame < range.end else { break }
                let overlapStart = max(cursor, clip.timelineStartFrame)
                let overlapEnd = min(range.end, clip.timelineEndFrame)
                if clip.timelineStartFrame > cursor {
                    gaps.append(FrameRange(
                        start: cursor,
                        end: min(range.end, clip.timelineStartFrame)
                    ))
                }
                if overlapEnd > overlapStart {
                    owned[clip.id, default: []].append(OwnedPiece(
                        localStartFrame: overlapStart - clip.timelineStartFrame,
                        localEndFrame: overlapEnd - clip.timelineStartFrame
                    ))
                    cursor = max(cursor, overlapEnd)
                }
                guard cursor < range.end else { break }
                clipIndex += 1
            }
            if cursor < range.end {
                gaps.append(FrameRange(start: cursor, end: range.end))
            }
        }
        ownedPiecesByClipID = owned
        ownedPieceCount = owned.values.reduce(into: 0) { count, pieces in
            count += pieces.count
        }
        gapRanges = gaps
    }

    func recomputedRanges(
        updatedClips: [AISSProjectMappedClip]
    ) -> [WaveformSpeechRange]? {
        recomputedRanges(
            updatedClips: updatedClips,
            validatesSourceIdentity: true
        )
    }

    /// Paired with `NLEClipReorderPreviewLayoutPlan`, which has already
    /// validated stable IDs and source bounds for this transient permutation.
    func recomputedRangesForValidatedClipReorder(
        updatedClips: [AISSProjectMappedClip]
    ) -> [WaveformSpeechRange]? {
        recomputedRanges(
            updatedClips: updatedClips,
            validatesSourceIdentity: false
        )
    }

    private func recomputedRanges(
        updatedClips: [AISSProjectMappedClip],
        validatesSourceIdentity: Bool
    ) -> [WaveformSpeechRange]? {
        guard updatedClips.count == previousClipCount else { return nil }
        if validatesSourceIdentity {
            let updatedByID = Dictionary(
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
        }
        let orderedClips: [AISSProjectMappedClip]
        if validatesSourceIdentity {
            let isTimelineOrdered = updatedClips.indices.dropFirst().allSatisfy { index in
                updatedClips[index - 1].timelineStartFrame
                    <= updatedClips[index].timelineStartFrame
            }
            orderedClips = isTimelineOrdered
                ? updatedClips
                : updatedClips.sorted { lhs, rhs in
                    if lhs.timelineStartFrame != rhs.timelineStartFrame {
                        return lhs.timelineStartFrame < rhs.timelineStartFrame
                    }
                    return lhs.timelineEndFrame < rhs.timelineEndFrame
                }
            guard let first = orderedClips.first,
                  orderedClips.allSatisfy({ clip in
                      clip.timelineTrackID == first.timelineTrackID
                          && clip.timelineTrackType == first.timelineTrackType
                          && clip.timelineTrackOrder == first.timelineTrackOrder
                  }),
                  zip(orderedClips, orderedClips.dropFirst()).allSatisfy({ pair in
                      pair.0.timelineEndFrame <= pair.1.timelineStartFrame
                  }) else {
                return nil
            }
        } else {
            // The paired layout plan already emitted canonical, non-overlapping
            // single-track clips for this transient permutation.
            orderedClips = updatedClips
        }

        var ownedRanges: [FrameRange] = []
        ownedRanges.reserveCapacity(ownedPieceCount)
        for clip in orderedClips {
            guard let pieces = ownedPiecesByClipID[clip.id] else { continue }
            for piece in pieces {
                ownedRanges.append(FrameRange(
                    start: clip.timelineStartFrame + piece.localStartFrame,
                    end: clip.timelineStartFrame + piece.localEndFrame
                ))
            }
        }

        var retainedGaps: [FrameRange] = []
        retainedGaps.reserveCapacity(gapRanges.count)
        var coverageCursor = 0
        for gap in gapRanges {
            while coverageCursor < orderedClips.count,
                  orderedClips[coverageCursor].timelineEndFrame <= gap.start {
                coverageCursor += 1
            }
            var cursor = gap.start
            var clipIndex = coverageCursor
            while clipIndex < orderedClips.count {
                let clip = orderedClips[clipIndex]
                guard clip.timelineStartFrame < gap.end else { break }
                if clip.timelineStartFrame > cursor {
                    retainedGaps.append(FrameRange(
                        start: cursor,
                        end: min(gap.end, clip.timelineStartFrame)
                    ))
                }
                cursor = max(cursor, clip.timelineEndFrame)
                guard cursor < gap.end else { break }
                clipIndex += 1
            }
            if cursor < gap.end {
                retainedGaps.append(FrameRange(start: cursor, end: gap.end))
            }
        }

        var orderedRanges: [FrameRange] = []
        orderedRanges.reserveCapacity(ownedRanges.count + retainedGaps.count)
        var ownedIndex = 0
        var gapIndex = 0
        while ownedIndex < ownedRanges.count, gapIndex < retainedGaps.count {
            if ownedRanges[ownedIndex].start <= retainedGaps[gapIndex].start {
                orderedRanges.append(ownedRanges[ownedIndex])
                ownedIndex += 1
            } else {
                orderedRanges.append(retainedGaps[gapIndex])
                gapIndex += 1
            }
        }
        orderedRanges.append(contentsOf: ownedRanges[ownedIndex...])
        orderedRanges.append(contentsOf: retainedGaps[gapIndex...])

        var merged: [FrameRange] = []
        merged.reserveCapacity(orderedRanges.count)
        for range in orderedRanges where range.end > range.start {
            if let lastIndex = merged.indices.last,
               range.start <= merged[lastIndex].end {
                merged[lastIndex].end = max(merged[lastIndex].end, range.end)
            } else {
                merged.append(range)
            }
        }
        return merged.map { range in
            WaveformSpeechRange(
                start: Double(range.start) * frameRateDenominator / frameRateNumerator,
                end: Double(range.end) * frameRateDenominator / frameRateNumerator
            )
        }
    }
}

extension ContentViewModel {
    private func nleClipReorderTimelineSnapshotClips(
        _ clips: [AISSProjectMappedClip]
    ) -> [TimelineSnapshot.Clip] {
        // The waveform and clip strip both index playable frames. A retained
        // handle travels in storage, but is not a separate playable span.
        let visible = clips.contains(where: \.isDeleted)
            ? NLETimelineDisplay(clips: clips, fps: nleTimelinePrimaryFPS).projectedClips(clips)
            : clips
        return visible
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map { clip in
                TimelineSnapshot.Clip(
                    id: clip.id,
                    startFrame: clip.timelineStartFrame,
                    endFrame: clip.timelineEndFrame,
                    title: clip.displayName
                )
            }
    }

    private func nleClipReorderSourceTotalFrames(
        from snapshot: ClipReorderDocumentSnapshot
    ) -> Int {
        if let waveformSourceTotalFrames = snapshot.waveformSourceTotalFrames {
            return max(1, waveformSourceTotalFrames)
        }
        let fps = FrameClockSync.normalizeFPS(
            snapshot.timeline.nleTimelinePrimaryFPS
        )
        return max(
            1,
            snapshot.timeline.nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            snapshot.timeline.timelineFillerState.totalFrames,
            FrameClockSync.maxUpperFrame(
                for: snapshot.subtitles,
                fps: fps
            )
        )
    }

    private func nleClipReorderFrameMap(
        from snapshot: ClipReorderDocumentSnapshot,
        to clips: [AISSProjectMappedClip]
    ) -> TimelineClipEditFrameMap? {
        let sourceClips = nleClipReorderTimelineSnapshotClips(
            snapshot.timeline.nleTimelineClips
        )
        let destinationClips = nleClipReorderTimelineSnapshotClips(clips)
        let sourceTotalFrames = nleClipReorderSourceTotalFrames(from: snapshot)
        let destinationMediaTotalFrames =
            destinationClips.map(\.endFrame).max() ?? 0
        let sourceIDs = Set(sourceClips.map(\.id))
        let destinationIDs = Set(destinationClips.map(\.id))
        let destinationTotalFrames = sourceIDs == destinationIDs
            ? max(
                sourceTotalFrames,
                destinationMediaTotalFrames,
                snapshot.timeline.timelineFillerState.totalFrames
            )
            : max(
                1,
                destinationMediaTotalFrames,
                snapshot.timeline.timelineFillerState.totalFrames
            )
        return TimelineClipEditFrameMap(
            sourceClips: sourceClips,
            clips: destinationClips,
            sourceTotalFrames: sourceTotalFrames,
            totalFrames: destinationTotalFrames,
            sourceWaveformID: snapshot.waveformSourceID,
            sourceWaveformRevision: snapshot.waveformRevision,
            retainedWaveformCache: snapshot.waveformCache,
            retainedWaveformSpeechRanges: snapshot.timeline.waveformSpeechRanges,
            retainedTimelineFPS: snapshot.timeline.nleTimelinePrimaryFPS
        )
    }

    private func publishNLEClipReorderLiveFrameMap(
        phase: SubtitleTimelineLivePresentationPacket.Phase,
        from snapshot: ClipReorderDocumentSnapshot,
        to clips: [AISSProjectMappedClip]
    ) {
        guard phase != .cancelled else {
            _ = committedSubtitlePresentationCoordinator.publishLive(
                phase: .cancelled,
                frameRanges: [:]
            )
            nleClipReorderLiveFrameMapIsActive = false
            return
        }
        guard let frameMap = nleClipReorderFrameMap(
            from: snapshot,
            to: clips
        ) else {
            return
        }
        _ = committedSubtitlePresentationCoordinator.publishLive(
            phase: phase,
            frameRanges: phase == .changed ? clipLinkGuides.previewRanges(self) : [:],
            clipEditFrameMap: frameMap
        )
        nleClipReorderLiveFrameMapIsActive = true
    }

    func makeNLEClipReorderDocumentSnapshot() -> ClipReorderDocumentSnapshot {
        let entrySourceTotalFrames = nleClipReorderEntrySourceTotalFrames()
        let entryWaveformCache = nleClipReorderEntryWaveformCache(
            sourceTotalFrames: entrySourceTotalFrames
        )
        let sourceTotalFrames = entryWaveformCache.map {
            FrameClockSync.frame(
                for: $0.descriptor.duration,
                fps: $0.descriptor.fps
            )
        } ?? entrySourceTotalFrames
        return ClipReorderDocumentSnapshot(
            documentIdentity: nleClipReorderDocumentIdentity(),
            timeline: currentNLETimelineEditSnapshot(),
            subtitles: subtitles,
            subtitleSourceRevision: subtitleSourceRevision,
            subtitleAuthority: nleClipReorderSubtitleAuthority(
                for: nleTimelineClips
            ),
            selectedSubtitleID: selectedSubtitleID,
            playheadFrame: videoState.currentFrame,
            waveformSourceID: entryWaveformCache?.isEmpty == false
                ? entryWaveformCache?.descriptor.sourceID
                : nil,
            waveformRevision: entryWaveformCache?.isEmpty == false
                ? entryWaveformCache.map {
                    WaveformPanelRenderIdentity.contentFingerprint(for: $0)
                }
                : nil,
            waveformCache: entryWaveformCache?.isEmpty == false
                ? entryWaveformCache
                : nil,
            waveformSourceTotalFrames: sourceTotalFrames
        )
    }

    private func nleClipReorderEntrySourceTotalFrames() -> Int {
        if nleTimelineDisplay.isCompressed { return max(1, timelineTotalFrames) }
        let fps = FrameClockSync.normalizeFPS(nleTimelinePrimaryFPS)
        return max(
            1,
            nleTimelineClips.map(\.timelineEndFrame).max() ?? 0,
            timelineFillerState.totalFrames,
            FrameClockSync.maxUpperFrame(for: subtitles, fps: fps),
            videoState.totalFrames
        )
    }

    /// Matches WaveformPanelView's existing duration normalization. It only
    /// adds explicit silence or updates the descriptor; decoded peaks are not
    /// resampled for a clip-reorder session.
    private func nleClipReorderEntryWaveformCache(
        sourceTotalFrames: Int
    ) -> WaveformLowResolutionCache? {
        guard !waveformCache.isEmpty else { return nil }
        let timelineDuration = WaveformVideoDurationContract.authoritativeDuration(
            totalFrames: timelineTotalFrames,
            fps: videoState.fps,
            fallback: waveformCache.descriptor.duration
        )
        let leadingFrames = timelineFillerState.leading?.frameCount ?? 0
        let normalizedCache: WaveformLowResolutionCache
        if leadingFrames > 0 {
            normalizedCache = waveformCache.paddingWithSilence(
                leadingDuration: FrameClockSync.time(
                    for: leadingFrames,
                    fps: videoState.normalizedFPS
                ),
                toDuration: timelineDuration
            )
        } else {
            normalizedCache = timelineDuration > waveformCache.descriptor.duration
                ? waveformCache.extendingWithSilence(toDuration: timelineDuration)
                : waveformCache.updatingDescriptor(duration: timelineDuration)
        }
        let sourceFPS = normalizedCache.descriptor.fps
        let normalizedSourceFrames = FrameClockSync.frame(
            for: normalizedCache.descriptor.duration,
            fps: sourceFPS
        )
        guard sourceTotalFrames > normalizedSourceFrames else {
            return normalizedCache
        }
        return normalizedCache.extendingWithSilence(
            toDuration: WaveformVideoDurationContract.authoritativeDuration(
                totalFrames: sourceTotalFrames,
                fps: sourceFPS,
                fallback: normalizedCache.descriptor.duration
            )
        )
    }

    @discardableResult
    func focusNLEClipReorderClip(_ clipID: String) -> Bool {
        guard let plan = ClipReorderClipFocusPlan.resolve(
            clipID: clipID,
            clips: nleTimelineClips,
            subtitles: subtitles,
            fps: videoState.normalizedFPS
        ) else {
            return false
        }

        pausePlaybackForTimelineInteraction()
        selectedNLEClipID = plan.clipID
        // The plan resolves a stored frame; the playhead is drawn (FEAT-027).
        seek(
            toFrame: nleTimelineDisplay.displayFrame(forTimelineFrame: plan.targetFrame),
            exact: true,
            clearsSelection: false,
            seekSettleReason: "clip_reorder_clip_focus"
        )
        selectedSubtitleID = plan.subtitleID
        if voiceScriptState.isActive {
            voiceScriptState.selectedSegmentID = plan.subtitleID
        }
        logAutomation(
            "nle_clip_reorder_clip_focused",
            fields: [
                "clip_id": .string(plan.clipID),
                "target_frame": .int(plan.targetFrame),
                "subtitle_id": .string(plan.subtitleID?.uuidString ?? ""),
                "subtitle_resolved": .bool(plan.subtitleID != nil),
                "status": .string("published_synchronously")
            ]
        )
        return true
    }

    func nleClipReorderResolvedSourceURLByClipID() -> [String: URL] {
        var result: [String: URL] = [:]
        // Resolution depends only on the source URL; clips cut from one file
        // share it, so check each file once per call.
        var fileBackedURLBySourceURL: [URL: URL?] = [:]
        for clip in nleTimelineClips where clip.isVideoTimelineClip {
            let fileURL: URL?
            if let sourceURL = clip.sourceURL,
               let cached = fileBackedURLBySourceURL[sourceURL] {
                fileURL = cached
            } else {
                fileURL = resolvedFileBackedRuntimeURL(for: clip)
                if let sourceURL = clip.sourceURL {
                    fileBackedURLBySourceURL[sourceURL] = fileURL
                }
            }
            if let fileURL {
                result[clip.id] = fileURL
            } else if let runtimeURL = (nleRuntimeAssetByClipID[clip.id] as? AVURLAsset)?.url {
                result[clip.id] = runtimeURL
            } else if let sourceURL = clip.sourceURL {
                result[clip.id] = sourceURL
            }
        }
        return result
    }

    func nleClipReorderDocumentIdentity() -> ClipReorderDocumentIdentity {
        ClipReorderDocumentIdentity(
            loadedProjectURL: loadedAISSProjectURL?.standardizedFileURL,
            editableFinalTrackURL: projectEditableFinalTrackURL?.standardizedFileURL,
            selectedVideoURL: selectedVideoURL?.standardizedFileURL,
            photoLibraryIdentifier: selectedPhotoLibraryVideoIdentifier
        )
    }

    func beginNLEClipReorderPreviewSession(
        from snapshot: ClipReorderDocumentSnapshot? = nil
    ) {
        let sessionSnapshot = snapshot ?? makeNLEClipReorderDocumentSnapshot()
        isNLEClipReorderPreviewSessionActive = true
        nleClipReorderPreviewDocumentSnapshot = sessionSnapshot
        nleClipReorderDependentsAreSettled = true
        nleClipReorderLiveFrameMapIsActive = false
        nleClipReorderPendingSubtitles = nil
        nleClipReorderPendingSubtitlesArePreparedInTimelineOrder = false
        nleClipReorderPendingSubtitleSourceRevision = nil
        nleClipReorderSpeechRegionRequestID = UUID()
        nleClipReorderPreviewLayoutPlan = NLEClipReorderPreviewLayoutPlan(
            clips: sessionSnapshot.timeline.nleTimelineClips,
            timelineFPS: sessionSnapshot.timeline.nleTimelinePrimaryFPS,
            owners: sessionSnapshot.timeline.clipLinks.trims
        )
        nleClipReorderSubtitlePreviewPlan = {
            let snapshot = sessionSnapshot
            let sourceSubtitles: [SubtitleSegment]
            switch snapshot.subtitleAuthority {
            case .visibleTimeline:
                sourceSubtitles = snapshot.subtitles
            case .sourceStructure:
                guard let projected = sourceStructuredSubtitlesForNLEClipReorder(
                    clips: snapshot.timeline.nleTimelineClips,
                    timelineFPS: snapshot.timeline.nleTimelinePrimaryFPS,
                    fallbackSubtitles: snapshot.subtitles
                ) else {
                    return nil
                }
                sourceSubtitles = projected
            }
            return NLESubtitleTrimSync.ClipReorderPlan(
                previousClips: snapshot.timeline.nleTimelineClips,
                subtitles: sourceSubtitles,
                fps: snapshot.timeline.nleTimelinePrimaryFPS,
                speechTimelineAnalysis: transcriptStore.snapshot.analysis,
                vadSpeechRanges: snapshot.timeline.waveformSpeechRanges
            )
        }()
        nleClipReorderSpeechPreviewPlan = NLEClipReorderSpeechPreviewPlan(
            previousClips: sessionSnapshot.timeline.nleTimelineClips,
            ranges: sessionSnapshot.timeline.waveformSpeechRanges,
            fps: sessionSnapshot.timeline.nleTimelinePrimaryFPS
        )
        publishNLEClipReorderLiveFrameMap(
            phase: .changed,
            from: sessionSnapshot,
            to: sessionSnapshot.timeline.nleTimelineClips
        )
        subtitleAutosaveTask?.cancel()
        subtitleAutosaveTask = nil
    }

    func endNLEClipReorderPreviewSession() {
        decor.previewReorder(nil)
        guard isNLEClipReorderPreviewSessionActive else { return }
        let sessionSnapshot = nleClipReorderPreviewDocumentSnapshot
        if !nleClipReorderDependentsAreSettled,
           let snapshot = nleClipReorderPreviewDocumentSnapshot,
           !materializeNLEClipReorderDependents(from: snapshot) {
            cancelNLEClipReorder(from: snapshot)
        }
        if nleClipReorderLiveFrameMapIsActive, let sessionSnapshot {
            publishNLEClipReorderLiveFrameMap(
                phase: .cancelled,
                from: sessionSnapshot,
                to: nleTimelineClips
            )
        }
        isNLEClipReorderPreviewSessionActive = false
        nleClipReorderPreviewDocumentSnapshot = nil
        nleClipReorderDependentsAreSettled = true
        nleClipReorderPreviewLayoutPlan = nil
        nleClipReorderSubtitlePreviewPlan = nil
        nleClipReorderSpeechPreviewPlan = nil
        nleClipReorderSpeechRegionRequestID = nil
        scheduleAutosaveBackupIfNeeded()
    }

    /// Returns `true` when a durable write must be rejected because the visible
    /// clip/subtitle order is still a cancelable preview.
    func blocksPersistenceForNLEClipReorder(silent: Bool) -> Bool {
        guard isNLEClipReorderPreviewSessionActive else { return false }
        if !silent {
            statusMessage = AppUIStrings.clipReorderModeFinishBeforeSaveMessage
        }
        return true
    }

    @discardableResult
    func previewNLEClipEdit(
        _ plan: NLEClipEditSessionEngineAdapter.PreviewPlan,
        from snapshot: ClipReorderDocumentSnapshot
    ) -> Bool {
        guard isNLEClipReorderPreviewSessionActive,
              !plan.clips.filter(\.isVideoTimelineClip).isEmpty,
              let previewDetailsByPair = NLEClipTransitionDetailsResolver
                  .validatedIndex(
                      plan.transitionDetails,
                      matching: plan.transitions
                  ) else {
            return false
        }
        let previousClips = nleTimelineClips
        let remappedSpeech = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: previousClips,
            updatedClips: plan.clips,
            from: waveformSpeechRanges
        )
        if nleTimelineClips != plan.clips {
            previewLinkedDecor(from: snapshot.timeline, rows: snapshot.subtitles, to: plan.clips)
            isApplyingNLEClipReorderTransientPreview = true
            nleTimelineClips = plan.clips
            isApplyingNLEClipReorderTransientPreview = false
        }
        if nleClipTransitions != plan.transitions {
            nleClipTransitions = plan.transitions
        }
        if nleClipTransitionDetailsByPair != previewDetailsByPair {
            nleClipTransitionDetailsByPair = previewDetailsByPair
        }
        if waveformSpeechRanges != remappedSpeech.ranges {
            waveformSpeechRanges = remappedSpeech.ranges
        }
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: nleClipReorderSpeechRegionRequestID ?? UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        nleClipReorderPendingSubtitles = plan.subtitles
        nleClipReorderPendingSubtitlesArePreparedInTimelineOrder = true
        nleClipReorderPendingSubtitleSourceRevision = subtitleSourceRevision
        materializeNLEClipReorderSubtitlePreview()
        nleClipReorderDependentsAreSettled = true
        selectedNLEClipID = plan.selectedClipID
        if let selectedSubtitleID,
           !plan.subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        publishNLEClipReorderLiveFrameMap(
            phase: .changed,
            from: snapshot,
            to: plan.clips
        )
        logAutomation(
            "nle_clip_edit_preview_updated",
            fields: [
                "clip_count": .int(plan.clips.filter(\.isVideoTimelineClip).count),
                "deleted_clip_count": .int(plan.deletedClipIDs.count),
                "subtitle_count": .int(plan.subtitles.count),
                "focus_frame": .int(plan.focusFrame),
                "source_clip_count": .int(
                    snapshot.timeline.nleTimelineClips.filter(\.isVideoTimelineClip).count
                ),
                "status": .string("presented_synchronously")
            ]
        )
        return true
    }

    @discardableResult
    func previewNLEClipReorder(
        from snapshot: ClipReorderDocumentSnapshot,
        orderedClipIDs: [String],
        activeClipID: String?
    ) -> Bool {
        let reordered: [AISSProjectMappedClip]
        if let previewLayoutPlan = nleClipReorderPreviewLayoutPlan {
            guard let planned = previewLayoutPlan.reorderedClips(
                orderedClipIDs: orderedClipIDs
            ) else {
                return false
            }
            reordered = planned
        } else {
            guard let fallback = nleClipsMovedForPreview(
                nleTimelineClips,
                orderedClipIDs: orderedClipIDs,
                activeClipID: activeClipID,
                timelineFPS: snapshot.timeline.nleTimelinePrimaryFPS
            ) else {
                return false
            }
            reordered = fallback
        }
        if nleTimelineClips != reordered {
            isApplyingNLEClipReorderTransientPreview =
                isNLEClipReorderPreviewSessionActive
            nleTimelineClips = reordered
            isApplyingNLEClipReorderTransientPreview = false
            previewLinkedDecor(from: snapshot.timeline, rows: snapshot.subtitles, to: reordered)
            nleClipReorderDependentsAreSettled = false
        }
        if let activeClipID,
           selectedNLEClipID != activeClipID,
           reordered.contains(where: { $0.id == activeClipID }) {
            selectedNLEClipID = activeClipID
        }
        publishNLEClipReorderLiveFrameMap(
            phase: .changed,
            from: snapshot,
            to: reordered
        )
        return true
    }

    /// Materializes clip-dependent subtitle and VAD state once after the lift.
    /// During a drag only display geometry changes, without rewriting rows.
    private func materializeNLEClipReorderDependents(
        from snapshot: ClipReorderDocumentSnapshot
    ) -> Bool {
        let reordered = nleTimelineClips
        let reorderedSubtitles: [SubtitleSegment]
        let reorderedSubtitlesArePreparedInTimelineOrder: Bool
        switch snapshot.subtitleAuthority {
        case .sourceStructure:
            if let previewPlan = nleClipReorderSubtitlePreviewPlan {
                guard let planned = previewPlan.recomputedPreviewForValidatedClipReorder(
                    updatedClips: reordered
                ) else { return false }
                reorderedSubtitles = planned.subtitles
                reorderedSubtitlesArePreparedInTimelineOrder = true
            } else if let projected = sourceStructuredSubtitlesForNLEClipReorder(
                clips: reordered,
                timelineFPS: snapshot.timeline.nleTimelinePrimaryFPS,
                fallbackSubtitles: snapshot.subtitles
            ) {
                reorderedSubtitles = projected
                reorderedSubtitlesArePreparedInTimelineOrder = false
            } else {
                return false
            }
        case .visibleTimeline:
            guard nleClipReorderVisibleTimelineAuthorityIsStillValid(
                for: snapshot.timeline.nleTimelineClips
            ) else {
                return false
            }
            if !snapshot.timeline.clipLinks.isEmpty || !nleTrimClock.isIdentity {
                reorderedSubtitles = linkedCaptionsAfterMove(from: snapshot.timeline, rows: snapshot.subtitles)
                reorderedSubtitlesArePreparedInTimelineOrder = false
            } else if let previewPlan = nleClipReorderSubtitlePreviewPlan {
                guard let planned = previewPlan.recomputedPreviewForValidatedClipReorder(
                    updatedClips: reordered
                ) else { return false }
                reorderedSubtitles = planned.subtitles
                reorderedSubtitlesArePreparedInTimelineOrder = true
            } else {
                reorderedSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                    previousClips: snapshot.timeline.nleTimelineClips,
                    updatedClips: reordered,
                    subtitles: snapshot.subtitles,
                    fps: snapshot.timeline.nleTimelinePrimaryFPS
                )
                reorderedSubtitlesArePreparedInTimelineOrder = false
            }
        }

        let reorderedSpeechRanges: [WaveformSpeechRange]
        if let speechPreviewPlan = nleClipReorderSpeechPreviewPlan,
           let planned = speechPreviewPlan.recomputedRangesForValidatedClipReorder(
               updatedClips: reordered
           ) {
            reorderedSpeechRanges = planned
        } else {
            reorderedSpeechRanges = remappedSpeechRangesAfterNLETimelineClipMapping(
                previousClips: snapshot.timeline.nleTimelineClips,
                updatedClips: reordered,
                from: snapshot.timeline.waveformSpeechRanges
            ).ranges
        }
        if waveformSpeechRanges != reorderedSpeechRanges {
            waveformSpeechRanges = reorderedSpeechRanges
        }
        if waveformSpeechRegionDisplayProgressTask != nil
            || waveformSpeechRegionDisplayProgress != 0 {
            resetWaveformSpeechRegionDisplayProgress()
        }
        let nextSpeechLoadState: WaveformSpeechRegionLoadState =
            reorderedSpeechRanges.isEmpty
                ? .idle
                : .loaded(
                    requestID: nleClipReorderSpeechRegionRequestID ?? UUID(),
                    rangeCount: reorderedSpeechRanges.count,
                    detectorLabel: "Reused VAD"
                )
        if waveformSpeechRegionLoadState != nextSpeechLoadState {
            waveformSpeechRegionLoadState = nextSpeechLoadState
        }

        nleClipReorderPendingSubtitles = reorderedSubtitles
        nleClipReorderPendingSubtitlesArePreparedInTimelineOrder =
            reorderedSubtitlesArePreparedInTimelineOrder
        nleClipReorderPendingSubtitleSourceRevision = subtitleSourceRevision
        materializeNLEClipReorderSubtitlePreview()
        nleClipReorderDependentsAreSettled = true
        return true
    }

    /// Compatibility fallback for callers that did not begin a cached preview
    /// session. Shipping drag previews use `NLEClipReorderPreviewLayoutPlan`.
    private func nleClipsMovedForPreview(
        _ sourceClips: [AISSProjectMappedClip],
        orderedClipIDs: [String],
        activeClipID: String?,
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        let currentVideoIDs = sourceClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        guard currentVideoIDs.count == orderedClipIDs.count,
              Set(currentVideoIDs) == Set(orderedClipIDs),
              Set(orderedClipIDs).count == orderedClipIDs.count else {
            return nil
        }
        guard currentVideoIDs != orderedClipIDs else { return sourceClips }
        guard let activeClipID,
              let targetIndex = orderedClipIDs.firstIndex(of: activeClipID),
              currentVideoIDs.contains(activeClipID),
              case let .success(.moved(result)) = NLESingleVideoTrackEditor.apply(
                  .moveToIndex(clipID: activeClipID, sameTrackIndex: targetIndex),
                  to: sourceClips,
                  timelineFPS: timelineFPS
              ) else {
            return nil
        }
        let resultVideoIDs = result.clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        guard resultVideoIDs == orderedClipIDs else { return nil }
        return result.clips
    }

    /// Returns `false` when the captions could not be relocated and the
    /// document was restored to the entry snapshot; the caller must end the
    /// mode, because its thumbnail order no longer matches the document.
    @discardableResult
    func settleNLEClipReorderPreview(from snapshot: ClipReorderDocumentSnapshot) -> Bool {
        guard nleTimelineClips != snapshot.timeline.nleTimelineClips
                || subtitles != snapshot.subtitles
                || waveformSpeechRanges != snapshot.timeline.waveformSpeechRanges else {
            return true
        }
        let focusFrame = videoState.currentFrame
        guard materializeNLEClipReorderDependents(from: snapshot) else {
            cancelNLEClipReorder(from: snapshot)
            return false
        }
        logAutomation(
            "nle_clip_reorder_preview_settled",
            fields: [
                "clip_count": .int(nleTimelineClips.lazy.filter(\.isVideoTimelineClip).count),
                "subtitles_revision": .int(subtitleSourceRevision),
                "status": .string("presented_synchronously")
            ]
        )
        publishNLEClipReorderPresentation(
            focusFrame: focusFrame,
            reason: "clip_reorder_preview_settled"
        )
        return true
    }

    func cancelNLEClipReorder(from snapshot: ClipReorderDocumentSnapshot) {
        decor.previewReorder(nil)
        guard let transitionDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                snapshot.timeline.nleClipTransitionDetails,
                matching: snapshot.timeline.nleClipTransitions
            ) else {
            assertionFailure("Invalid clip-transition details in reorder snapshot")
            return
        }
        discardNLEClipReorderSubtitlePreview()
        nleClipReorderDependentsAreSettled = true
        let previousClips = nleTimelineClips
        nleTimelinePrimaryFPS = snapshot.timeline.nleTimelinePrimaryFPS
        reconcileNLERuntimeAssets(
            previousClips: previousClips,
            updatedClips: snapshot.timeline.nleTimelineClips
        )
        nleTimelineClips = snapshot.timeline.nleTimelineClips
        nleClipTransitions = snapshot.timeline.nleClipTransitions
        nleClipTransitionDetailsByPair = transitionDetailsByPair
        selectedNLEClipID = snapshot.timeline.selectedNLEClipID
        waveformSpeechRanges = snapshot.timeline.waveformSpeechRanges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        if subtitles != snapshot.subtitles {
            subtitles = snapshot.subtitles
        }
        selectedSubtitleID = snapshot.selectedSubtitleID
        reconcileNLEClipReorderSourceProjectionAfterCancel(
            fallbackSubtitles: snapshot.subtitles,
            reason: "clip_reorder_cancel"
        )
        publishNLEClipReorderPresentation(
            focusFrame: snapshot.playheadFrame,
            reason: "clip_reorder_cancel"
        )
        publishNLEClipReorderLiveFrameMap(
            phase: .cancelled,
            from: snapshot,
            to: snapshot.timeline.nleTimelineClips
        )
    }

    /// Removes only the reorder permutation after a newer clip/subtitle mutation
    /// arrives. The newer document is projected back through the original clip
    /// order instead of being overwritten by the stale entry snapshot.
    @discardableResult
    func cancelNLEClipReorderPreservingConcurrentChanges(
        from snapshot: ClipReorderDocumentSnapshot
    ) -> Bool {
        // Display-cadence previews keep captions in the pending buffer. In
        // that mode the canonical array is still expressed in the entry clip
        // order, so it must not be inverse-projected through the preview order
        // when a newer edit forces cancellation.
        let hadDeferredSubtitlePreview = nleClipReorderPendingSubtitles != nil
        discardNLEClipReorderSubtitlePreview()
        if snapshot.subtitleAuthority == .visibleTimeline,
           !nleClipReorderVisibleTimelineAuthorityIsStillValid(
               for: snapshot.timeline.nleTimelineClips
           ) {
            // Source truth appearing during a frame-sidecar session is an
            // infrastructure transition, not a concurrent user edit. Restore
            // the complete entry document, then reconcile projection against
            // that canonical clip order instead of inverse-mapping a partial
            // hydration result that may already have omitted visible rows.
            cancelNLEClipReorder(from: snapshot)
            return true
        }

        let currentClips = nleTimelineClips
        let currentSubtitles = subtitles
        let currentVideoClipCount = currentClips.lazy.filter(\.isVideoTimelineClip).count
        guard currentVideoClipCount > 1 else {
            // A concurrent delete/project mutation has removed any meaningful
            // permutation. Preserve that newer state and let the caller close
            // the preview gate instead of trapping the editor in reorder mode.
            return true
        }
        guard let restoredOrder = nleClipReorderCancellationOrder(
            currentClips: currentClips,
            originalClips: snapshot.timeline.nleTimelineClips
        ), let restoredClips = nleClipsReordered(
            currentClips,
            orderedClipIDs: restoredOrder,
            timelineFPS: nleTimelinePrimaryFPS
        ) else {
            // Invalid concurrent topology cannot be inverse-projected safely.
            // The entry snapshot is the last known-valid cancel target and,
            // unlike leaving the gate active, guarantees an immediate exit.
            cancelNLEClipReorder(from: snapshot)
            return true
        }
        guard restoredClips != currentClips else {
            // The document is already in the entry clip order (for example a
            // failed settle restored it). Re-deriving captions for an identity
            // order would slice every caption at every cut and bypass Undo.
            return true
        }

        let restoredSubtitles: [SubtitleSegment]
        if hadDeferredSubtitlePreview {
            restoredSubtitles = currentSubtitles
        } else if usesSourceSubtitleStructure {
            if let projectedSubtitles = sourceStructuredSubtitlesForNLEClipReorder(
                clips: restoredClips,
                timelineFPS: nleTimelinePrimaryFPS,
                fallbackSubtitles: currentSubtitles
            ) {
                restoredSubtitles = projectedSubtitles
            } else {
                // Source domains can be evicted or rehydrated asynchronously.
                // Frame-remap the newer visible captions so cancel still
                // removes the preview permutation without dropping edits.
                restoredSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                    previousClips: currentClips,
                    updatedClips: restoredClips,
                    subtitles: currentSubtitles,
                    fps: nleTimelinePrimaryFPS
                )
            }
        } else {
            restoredSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: currentClips,
                updatedClips: restoredClips,
                subtitles: currentSubtitles,
                fps: nleTimelinePrimaryFPS
            )
        }

        let speechRemap = remappedSpeechRangesAfterNLETimelineClipMapping(
            previousClips: currentClips,
            updatedClips: restoredClips,
            from: waveformSpeechRanges
        )
        reconcileNLERuntimeAssets(previousClips: currentClips, updatedClips: restoredClips)
        nleTimelineClips = restoredClips
        waveformSpeechRanges = speechRemap.ranges
        resetWaveformSpeechRegionDisplayProgress()
        waveformSpeechRegionLoadState = waveformSpeechRanges.isEmpty
            ? .idle
            : .loaded(
                requestID: UUID(),
                rangeCount: waveformSpeechRanges.count,
                detectorLabel: "Reused VAD"
            )
        subtitles = restoredSubtitles
        reconcileNLEClipReorderSourceProjectionAfterCancel(
            fallbackSubtitles: restoredSubtitles,
            reason: "clip_reorder_conflict_cancel"
        )
        if let selectedNLEClipID,
           !restoredClips.contains(where: { $0.id == selectedNLEClipID }) {
            self.selectedNLEClipID = restoredClips
                .filter(\.isVideoTimelineClip)
                .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
                .first?.id
        }
        if let selectedSubtitleID,
           !subtitles.contains(where: { $0.id == selectedSubtitleID }) {
            self.selectedSubtitleID = nil
        }
        publishNLEClipReorderPresentation(
            focusFrame: videoState.currentFrame,
            reason: "clip_reorder_conflict_cancel"
        )
        publishNLEClipReorderLiveFrameMap(
            phase: .cancelled,
            from: snapshot,
            to: restoredClips
        )
        return true
    }

    @discardableResult
    func confirmNLEClipReorder(from snapshot: ClipReorderDocumentSnapshot) -> Bool {
        guard nleTimelineClips != snapshot.timeline.nleTimelineClips else {
            if subtitles != snapshot.subtitles
                || waveformSpeechRanges != snapshot.timeline.waveformSpeechRanges {
                // Moves that return to the entry order are no edit. A settled
                // preview may still hold re-derived captions; restore the entry
                // document so nothing changes outside Undo.
                cancelNLEClipReorder(from: snapshot)
                return true
            }
            discardNLEClipReorderSubtitlePreview()
            publishNLEClipReorderLiveFrameMap(
                phase: .cancelled,
                from: snapshot,
                to: snapshot.timeline.nleTimelineClips
            )
            return true
        }
        if !nleClipReorderDependentsAreSettled,
           !materializeNLEClipReorderDependents(from: snapshot) {
            cancelNLEClipReorder(from: snapshot)
            return true
        }
        materializeNLEClipReorderSubtitlePreview()
        switch snapshot.subtitleAuthority {
        case .sourceStructure:
            guard sourceStructuredSubtitlesForNLEClipReorder(
                clips: nleTimelineClips,
                timelineFPS: nleTimelinePrimaryFPS,
                fallbackSubtitles: subtitles
            ) != nil else {
                cancelNLEClipReorder(from: snapshot)
                return true
            }
        case .visibleTimeline:
            guard nleClipReorderVisibleTimelineAuthorityIsStillValid(
                for: snapshot.timeline.nleTimelineClips
            ) else {
                cancelNLEClipReorder(from: snapshot)
                return true
            }
        }
        let orderedClipIDs = nleTimelineClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        nleClipTransitions = NLEClipTransitionPlanner.retainingValidTransitions(
            afterReorderingTo: orderedClipIDs,
            transitions: snapshot.timeline.nleClipTransitions
        )
        let retainedPairs = Set(nleClipTransitions.map(\.pair))
        let retainedDetails = snapshot.timeline.nleClipTransitionDetails
            .filter { retainedPairs.contains($0.pair) }
        guard let retainedDetailsByPair = NLEClipTransitionDetailsResolver
            .validatedIndex(
                retainedDetails,
                matching: nleClipTransitions
        ) else {
            cancelNLEClipReorder(from: snapshot)
            return true
        }
        nleClipTransitionDetailsByPair = retainedDetailsByPair
        reconcileNLERuntimeAssets(
            previousClips: snapshot.timeline.nleTimelineClips,
            updatedClips: nleTimelineClips
        )
        registerNLETimelineEdit(
            before: snapshot.timeline,
            beforeSubtitles: snapshot.subtitles,
            linkedEdit: .reorder
        )
        refreshNLETimelineUnsavedChanges()
        publishNLEClipReorderPresentation(
            focusFrame: snapshot.playheadFrame,
            reason: "clip_reorder_confirm"
        )
        publishNLEClipReorderLiveFrameMap(
            phase: .cancelled,
            from: snapshot,
            to: nleTimelineClips
        )
        logAutomation(
            "nle_clip_reorder_confirmed",
            fields: [
                "clip_count": .int(nleTimelineClips.filter(\.isVideoTimelineClip).count),
                "status": .string("ok")
            ]
        )
        return true
    }

    func invalidatedNLEClipTransitionCount(
        afterReorderFrom snapshot: ClipReorderDocumentSnapshot
    ) -> Int {
        let orderedClipIDs = nleTimelineClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        return NLEClipTransitionPlanner.transitionsInvalidated(
            by: orderedClipIDs,
            transitions: snapshot.timeline.nleClipTransitions
        ).count
    }

    private func nleClipsReordered(
        _ sourceClips: [AISSProjectMappedClip],
        orderedClipIDs: [String],
        timelineFPS: Double
    ) -> [AISSProjectMappedClip]? {
        let sourceVideoIDs = sourceClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
            .map(\.id)
        guard sourceVideoIDs.count == orderedClipIDs.count,
              Set(sourceVideoIDs) == Set(orderedClipIDs) else {
            return nil
        }

        var working = sourceClips
        for (targetIndex, clipID) in orderedClipIDs.enumerated() {
            let currentVideoIDs = working
                .filter(\.isVideoTimelineClip)
                .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
                .map(\.id)
            guard let currentIndex = currentVideoIDs.firstIndex(of: clipID) else { return nil }
            guard currentIndex != targetIndex else { continue }
            guard case let .success(.moved(result)) = NLESingleVideoTrackEditor.apply(
                .moveToIndex(clipID: clipID, sameTrackIndex: targetIndex),
                to: working,
                timelineFPS: timelineFPS
            ) else {
                return nil
            }
            working = result.clips
        }
        return working
    }

    private func nleClipReorderCancellationOrder(
        currentClips: [AISSProjectMappedClip],
        originalClips: [AISSProjectMappedClip]
    ) -> [String]? {
        let currentVideoClips = currentClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        let originalVideoClips = originalClips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        guard !currentVideoClips.isEmpty, !originalVideoClips.isEmpty else { return nil }

        let originalRankByID = Dictionary(
            uniqueKeysWithValues: originalVideoClips.enumerated().map { ($0.element.id, $0.offset) }
        )
        func inferredOriginalRank(for clip: AISSProjectMappedClip) -> Int? {
            if let exact = originalRankByID[clip.id] { return exact }
            let candidates = originalVideoClips.enumerated().filter { _, original in
                if !clip.sourceInstanceID.isEmpty,
                   clip.sourceInstanceID == original.sourceInstanceID {
                    return true
                }
                return clip.sourceURL != nil && clip.sourceURL == original.sourceURL
            }
            return candidates.max { lhs, rhs in
                let lhsOverlap = max(
                    0,
                    min(clip.sourceEndFrame, lhs.element.sourceEndFrame)
                        - max(clip.sourceStartFrame, lhs.element.sourceStartFrame)
                )
                let rhsOverlap = max(
                    0,
                    min(clip.sourceEndFrame, rhs.element.sourceEndFrame)
                        - max(clip.sourceStartFrame, rhs.element.sourceStartFrame)
                )
                if lhsOverlap != rhsOverlap { return lhsOverlap < rhsOverlap }
                let lhsDistance = abs(
                    Int64(clip.sourceStartFrame) - Int64(lhs.element.sourceStartFrame)
                )
                let rhsDistance = abs(
                    Int64(clip.sourceStartFrame) - Int64(rhs.element.sourceStartFrame)
                )
                if lhsDistance != rhsDistance { return lhsDistance > rhsDistance }
                return lhs.offset > rhs.offset
            }?.offset
        }

        return currentVideoClips.enumerated().map { currentIndex, clip in
            (
                clip: clip,
                rank: inferredOriginalRank(for: clip) ?? (originalVideoClips.count + currentIndex),
                currentIndex: currentIndex
            )
        }.sorted { lhs, rhs in
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            if lhs.clip.sourceStartFrame != rhs.clip.sourceStartFrame {
                return lhs.clip.sourceStartFrame < rhs.clip.sourceStartFrame
            }
            return lhs.currentIndex < rhs.currentIndex
        }.map(\.clip.id)
    }

    private func sourceStructuredSubtitlesForNLEClipReorder(
        clips: [AISSProjectMappedClip],
        timelineFPS: Double,
        fallbackSubtitles: [SubtitleSegment]
    ) -> [SubtitleSegment]? {
        guard usesSourceSubtitleStructure else { return nil }
        let keyByClipID = sourceSubtitleKeyByClipID(for: clips)
        let videoClips = clips.filter(\.isVideoTimelineClip)
        guard videoClips.allSatisfy({ clip in
            keyByClipID[clip.id]?.isEmpty == false
        }) else {
            return nil
        }
        guard case let .projected(projection) = NLESourceSubtitleProjection.project(
            clips: clips,
            timelineFPS: timelineFPS,
            sourceKeyByClipID: keyByClipID,
            domains: nleSourceSubtitleStore.domains,
            overlays: nleSourceSubtitleStore.overlays
        ) else {
            return nil
        }
        let expectedSourceKeys = Set(
            videoClips.compactMap { keyByClipID[$0.id] }
        )
        guard expectedSourceKeys == Set(projection.sourceKeys) else {
            return nil
        }
        let hasCompleteSourceContent = expectedSourceKeys.allSatisfy { key in
            nleSourceSubtitleStore.domains[key] != nil
                || !(nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
        }
        guard hasCompleteSourceContent || fallbackSubtitles.allSatisfy(\.isGap) else {
            return nil
        }
        return preservingSubtitlePersistentIndices(
            NLESourceSubtitleProjection.subtitleSegments(for: projection)
                + fallbackSubtitles.filter(\.isGap),
            basedOn: fallbackSubtitles
        )
    }

    private func nleClipReorderSubtitleAuthority(
        for clips: [AISSProjectMappedClip]
    ) -> ClipReorderSubtitleAuthority {
        guard usesSourceSubtitleStructure else { return .visibleTimeline }
        guard let sourceKeys = nleClipReorderSourceKeys(for: clips) else {
            // A marker project whose media identity has not resolved yet can
            // still hydrate source truth later. Keep it on the fail-closed
            // path instead of treating the missing key as missing content.
            return .sourceStructure
        }
        let hasResidentSourceTruth = latestSourceSubtitleProjection != nil
            || sourceKeys.contains { key in
                nleSourceSubtitleStore.domains[key] != nil
                    || !(nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
            }
        let hasPendingRecognition = sourceSubtitleRecognitionTask != nil
        let hasPersistedSourceTruth = nleClipReorderHasPersistedSourceTruth(
            for: sourceKeys
        )
        return hasResidentSourceTruth || hasPendingRecognition || hasPersistedSourceTruth
            ? .sourceStructure
            : .visibleTimeline
    }

    /// The visible-timeline fallback is valid only while no source truth has
    /// appeared since the entry snapshot. Source hydration and recognition
    /// install on the main actor, so this synchronous check prevents a partial
    /// source domain from being mixed with a frame-sidecar reorder.
    private func nleClipReorderVisibleTimelineAuthorityIsStillValid(
        for clips: [AISSProjectMappedClip]
    ) -> Bool {
        guard usesSourceSubtitleStructure else {
            // The runtime gate outranks a stale projection left by an earlier
            // source-backed session.
            return sourceSubtitleRecognitionTask == nil
        }
        guard let sourceKeys = nleClipReorderSourceKeys(for: clips) else {
            return false
        }
        return latestSourceSubtitleProjection == nil
            && sourceKeys.allSatisfy { key in
                nleSourceSubtitleStore.domains[key] == nil
                    && (nleSourceSubtitleStore.overlays[key]?.isEmpty ?? true)
            }
            && sourceSubtitleRecognitionTask == nil
            && !nleClipReorderHasPersistedSourceTruth(for: sourceKeys)
    }

    private func nleClipReorderSourceKeys(
        for clips: [AISSProjectMappedClip]
    ) -> Set<String>? {
        let keyByClipID = sourceSubtitleKeyByClipID(for: clips)
        var keys: Set<String> = []
        for clip in clips where clip.isVideoTimelineClip {
            guard let key = keyByClipID[clip.id], !key.isEmpty else {
                return nil
            }
            keys.insert(key)
        }
        return keys
    }

    private func nleClipReorderHasPersistedSourceTruth(
        for sourceKeys: Set<String>
    ) -> Bool {
        guard let projectURL = loadedAISSProjectURL else { return false }
        return sourceKeys.contains { key in
            let urls = [
                AISSProjectSourceSubtitleAssetStore.domainURL(
                    projectURL: projectURL,
                    sourceKey: key
                ),
                AISSProjectSourceSubtitleAssetStore.domainManifestURL(
                    projectURL: projectURL,
                    sourceKey: key
                ),
                AISSProjectSourceSubtitleAssetStore.overlayURL(
                    projectURL: projectURL,
                    sourceKey: key
                ),
                AISSProjectSourceSubtitleAssetStore.overlayManifestURL(
                    projectURL: projectURL,
                    sourceKey: key
                )
            ]
            return urls.contains { FileManager.default.fileExists(atPath: $0.path) }
        }
    }

    private func reconcileNLEClipReorderSourceProjectionAfterCancel(
        fallbackSubtitles: [SubtitleSegment],
        reason: String
    ) {
        guard usesSourceSubtitleStructure else {
            clearSourceSubtitleProjectionState()
            return
        }
        guard sourceStructuredSubtitlesForNLEClipReorder(
            clips: nleTimelineClips,
            timelineFPS: nleTimelinePrimaryFPS,
            fallbackSubtitles: fallbackSubtitles
        ) != nil else {
            // Never leave a projection describing the preview clip topology
            // attached to the restored document. The next complete hydration
            // pass will install fresh source truth on the canonical order.
            clearSourceSubtitleProjectionState()
            return
        }
        _ = reprojectSourceSubtitles(reason: reason)
    }

    /// Commits the newest display preview once. This is called at drag release
    /// and again defensively by Confirm, so button moves that are confirmed
    /// without a drag release still persist the exact visible order.
    private func materializeNLEClipReorderSubtitlePreview() {
        guard let pendingSubtitles = nleClipReorderPendingSubtitles else { return }
        guard nleClipReorderPendingSubtitleSourceRevision == subtitleSourceRevision else {
            discardNLEClipReorderSubtitlePreview()
            return
        }
        let preparedInTimelineOrder =
            nleClipReorderPendingSubtitlesArePreparedInTimelineOrder
        nleClipReorderPendingSubtitles = nil
        nleClipReorderPendingSubtitlesArePreparedInTimelineOrder = false
        nleClipReorderPendingSubtitleSourceRevision = nil
        pendingSubtitleTimelineEditScript = .unsupported
        pendingTimelineCacheSourceOrderHint =
            preparedInTimelineOrder ? true : nil
        // Assign even when no caption moved. Clip previews deliberately skip
        // the shared timeline-cache invalidation on every display sample; this
        // one canonical setter materializes the final clip topology as well as
        // the pending caption order.
        subtitles = pendingSubtitles
    }

    private func discardNLEClipReorderSubtitlePreview() {
        guard nleClipReorderPendingSubtitles != nil else { return }
        nleClipReorderPendingSubtitles = nil
        nleClipReorderPendingSubtitlesArePreparedInTimelineOrder = false
        nleClipReorderPendingSubtitleSourceRevision = nil
    }

    private func publishNLEClipReorderPresentation(
        focusFrame: Int,
        reason: String
    ) {
        let totalFrames = max(0, nleTimelineClips.map(\.timelineEndFrame).max() ?? 0)
        let clampedFocusFrame = min(max(0, focusFrame), totalFrames)
        refreshNLETimelinePresentation(
            focusFrame: clampedFocusFrame,
            sourceName: selectedNLEClipID.flatMap { selectedID in
                nleTimelineClips.first(where: { $0.id == selectedID })?.displayName
            } ?? videoState.sourceName,
            resolution: videoState.resolution,
            details: videoState.details,
            sourceTimecode: videoState.sourceTimecode
        )
        seek(toFrame: clampedFocusFrame, exact: true, clearsSelection: false)
        scheduleNLEMultisourcePlayerRebuild(
            reason: reason,
            focusFrame: clampedFocusFrame,
            preservesExistingSpeechRanges: true
        )
    }
}
