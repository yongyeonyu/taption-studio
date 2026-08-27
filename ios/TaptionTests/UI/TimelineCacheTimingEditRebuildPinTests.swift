import Foundation
import Testing
@testable import Taption

/// C-4 residual pin: the *timing* edit entry points a user actually reaches.
///
/// `TimelineCacheIncrementalRebuildTests` proves the splice routing and the
/// text-commit path. The open question it does not answer is whether the
/// production timing paths — boundary drag/arrow commit, split, merge — reach
/// that routing at all, or whether they still pay an O(document) rebuild of
/// both `FrameClockSegmentIndex` instances per edit.
///
/// Every test asserts two facts together, because either alone can be faked:
/// 1. the full-rebuild counter did not advance (the cache stayed warm), and
/// 2. the resulting cache is `==` to the fresh `buildTimelineCache` for the
///    committed document (the warm cache is not stale).
@MainActor
struct TimelineCacheTimingEditRebuildPinTests {
    private final class CommittedPresentationProbe:
        SubtitleTimelineCommittedPresentationConsumer {
        private(set) var packets: [SubtitleTimelineCommittedPresentationPacket] = []

        func applyCommittedSubtitlePresentation(
            _ packet: SubtitleTimelineCommittedPresentationPacket
        ) -> SubtitleTimelineCommittedPresentationReceipt {
            packets.append(packet)
            return SubtitleTimelineCommittedPresentationReceipt(
                applied: true,
                revision: packet.revision,
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.snapshot.segments.count
            )
        }

        func applyLiveSubtitlePresentation(
            _ packet: SubtitleTimelineLivePresentationPacket
        ) -> SubtitleTimelineLivePresentationReceipt {
            SubtitleTimelineLivePresentationReceipt(
                applied: true,
                generation: packet.generation,
                elapsedMilliseconds: 0,
                visibleNodeCount: packet.effectiveFrameRangeCount
            )
        }
    }

    private let fps = 30.0
    private let totalFrames = 18_000 // 10 minutes @ 30 fps

    /// Rows at [1,3), [5,7), [9,11)… — two seconds of caption, two of gap, so a
    /// boundary can move by half a second without touching its neighbour.
    private func document(rowCount: Int) -> [SubtitleSegment] {
        (0..<rowCount).map { offset in
            let start = Double(offset) * 4.0 + 1.0
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 2.0,
                text: "Caption \(offset + 1)"
            )
        }
    }

    private func loadedModel(rowCount: Int) -> (ContentViewModel, [SubtitleSegment]) {
        let subtitles = document(rowCount: rowCount)
        return (
            loadedModel(subtitles: subtitles),
            subtitles
        )
    }

    /// The cache a cold rebuild would produce for the model's current document.
    private func freshCache(for model: ContentViewModel) -> ContentViewModel.TimelineCache {
        let normalizedFPS = model.canvasVideoState.normalizedFPS
        return ContentViewModel.buildTimelineCache(
            sourceSubtitles: model.subtitles,
            signature: ContentViewModel.TimelineCacheSignature(
                sourceFingerprint: model.subtitleSourceRevision,
                fpsMilliframe: Int((FrameClockSync.normalizeFPS(normalizedFPS) * 1_000).rounded()),
                totalFrames: max(1, model.canvasVideoState.totalFrames)
            ),
            normalizedFPS: normalizedFPS,
            rawCanvasTotalFrames: model.canvasVideoState.totalFrames,
            quantizationCorrectionFPS: model.quantizationCorrectionFPS
        )
    }

    private func expectWarmAndExact(
        _ model: ContentViewModel,
        rebuildsBefore: Int,
        label: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let warm = model.timelineDerivedState()
        let rebuildReport = "\(label): full rebuilds \(rebuildsBefore) -> "
            + "\(model.timelineCacheFullRebuildTotalCount), histogram "
            + model.timelineCacheFullRebuildReasonHistogram()
        #expect(
            model.timelineCacheFullRebuildTotalCount == rebuildsBefore,
            "\(rebuildReport)",
            sourceLocation: sourceLocation
        )
        let cold = freshCache(for: model)
        #expect(
            warm == cold,
            "\(label): warm cache diverged from the cold rebuild",
            sourceLocation: sourceLocation
        )
    }

    private func expectTimingCommitPacket(
        model: ContentViewModel,
        probe: CommittedPresentationProbe,
        beforeCache: ContentViewModel.TimelineCache,
        target: SubtitleSegment,
        rebuildsBefore: Int,
        maximumLocalRowCount: Int,
        label: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        expectWarmAndExact(
            model,
            rebuildsBefore: rebuildsBefore,
            label: label,
            sourceLocation: sourceLocation
        )
        #expect(probe.packets.count == 1, sourceLocation: sourceLocation)
        let packet = try #require(probe.packets.last)
        #expect(packet.mutationKind == "timing_only", sourceLocation: sourceLocation)
        let beforeSegment = try #require(
            beforeCache.timelinePresentationSegments.first {
                $0.id == target.id
            }
        )
        let afterSegment = try #require(
            packet.snapshot.segments.first { $0.id == target.id }
        )
        #expect(
            beforeSegment.startFrame != afterSegment.startFrame
                || beforeSegment.endFrame != afterSegment.endFrame,
            "\(label): packet geometry did not change at frame precision",
            sourceLocation: sourceLocation
        )
        let replacementRange = try #require(
            packet.presentationReplacementRange,
            sourceLocation: sourceLocation
        )
        let targetRowOffset = try #require(
            beforeCache.timelineSubtitleFrameIndex.sortedOffset(id: target.id),
            sourceLocation: sourceLocation
        )
        #expect(
            replacementRange.contains(targetRowOffset),
            "\(label): replacement range omitted the retimed row",
            sourceLocation: sourceLocation
        )
        #expect(
            replacementRange.count <= maximumLocalRowCount,
            "\(label): presentation replacement escaped its local neighborhood",
            sourceLocation: sourceLocation
        )
        #expect(
            replacementRange.count < beforeCache.timelinePresentationSegments.count,
            "\(label): presentation replacement became whole-document",
            sourceLocation: sourceLocation
        )
    }

    private func loadedModel(
        subtitles: [SubtitleSegment],
        sourceName: String = "c4-timing-edit.mp4"
    ) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: Double(totalFrames) / fps,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: sourceName
        )
        model.silentVideoState = model.videoState
        model.subtitles = subtitles
        _ = model.timelineDerivedState()
        return model
    }

    // MARK: - Boundary drag / arrow commit (the gesture path)

    @Test func boundaryEndDragCommitKeepsTheTimelineCacheWarm() {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let target = subtitles[97]
        let currentEndFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).upperBound

        model.adjustSubtitleBoundary(
            segmentID: target.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: currentEndFrame + 15
        )

        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "end drag")
        let committed = model.timelineDerivedState()
            .displayedSubtitleFrameIndex
            .segment(id: target.id)
        #expect(committed != nil)
        #expect((committed?.end ?? 0) > target.end)
    }

    @Test func boundaryReleasePublishesATimingOnlyLocalPacket() throws {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let beforeCache = model.timelineDerivedState()
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let probe = CommittedPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        let target = subtitles[97]
        let currentEndFrame = FrameClockSync.segmentFrameRange(
            for: target,
            fps: fps
        ).upperBound

        model.beginSubtitleBoundaryDrag(
            segmentID: target.id,
            edge: .end,
            behavior: .singleEdge
        )
        model.finishSubtitleBoundaryDrag(
            segmentID: target.id,
            edge: .end,
            behavior: .singleEdge,
            targetFrame: currentEndFrame + 15
        )

        try expectTimingCommitPacket(
            model: model,
            probe: probe,
            beforeCache: beforeCache,
            target: target,
            rebuildsBefore: rebuildsBefore,
            maximumLocalRowCount: 4,
            label: "boundary release"
        )
    }

    @Test func boundaryStartDragCommitKeepsTheTimelineCacheWarm() {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let target = subtitles[42]
        let currentStartFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).lowerBound

        model.adjustSubtitleBoundary(
            segmentID: target.id,
            edge: .start,
            behavior: .singleEdge,
            targetFrame: currentStartFrame - 12
        )

        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "start drag")
        let committed = model.timelineDerivedState()
            .displayedSubtitleFrameIndex
            .segment(id: target.id)
        #expect((committed?.start ?? .greatestFiniteMagnitude) < target.start)
    }

    @Test func firstTimingInstallerPublishesAFrameChangedLocalPacket() throws {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let beforeCache = model.timelineDerivedState()
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let probe = CommittedPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        let target = subtitles[0]
        let endFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).upperBound

        model.subtitles[0] = target.updatingTiming(
            startFrame: FrameClockSync.segmentFrameRange(for: target, fps: fps).lowerBound,
            endFrame: endFrame + 15,
            fps: fps
        )

        try expectTimingCommitPacket(
            model: model,
            probe: probe,
            beforeCache: beforeCache,
            target: target,
            rebuildsBefore: rebuildsBefore,
            maximumLocalRowCount: 4,
            label: "first timing installer"
        )
    }

    @Test func lastTimingInstallerPublishesATrailingGapLocalPacket() throws {
        let (model, subtitles) = loadedModel(rowCount: 100)
        let beforeCache = model.timelineDerivedState()
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let probe = CommittedPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        let lastIndex = subtitles.count - 1
        let target = subtitles[lastIndex]
        let endFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).upperBound

        model.subtitles[lastIndex] = target.updatingTiming(
            startFrame: FrameClockSync.segmentFrameRange(for: target, fps: fps).lowerBound,
            endFrame: endFrame + 15,
            fps: fps
        )

        try expectTimingCommitPacket(
            model: model,
            probe: probe,
            beforeCache: beforeCache,
            target: target,
            rebuildsBefore: rebuildsBefore,
            maximumLocalRowCount: 4,
            label: "last timing installer"
        )
    }

    @Test func longGapTimingInstallerPublishesOnlyItsLocalTopology() throws {
        let subtitles = (0..<80).map { offset in
            let start = Double(offset) * 6.0 + 1.0
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 2.0,
                text: "Long gap \(offset + 1)"
            )
        }
        let model = loadedModel(
            subtitles: subtitles,
            sourceName: "c4-long-gap-timing-edit.mp4"
        )
        let beforeCache = model.timelineDerivedState()
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let probe = CommittedPresentationProbe()
        model.committedSubtitlePresentationCoordinator.register(probe)
        let pivot = subtitles.count / 2
        let target = subtitles[pivot]
        let frameRange = FrameClockSync.segmentFrameRange(for: target, fps: fps)

        model.subtitles[pivot] = target.updatingTiming(
            startFrame: frameRange.lowerBound + 30,
            endFrame: frameRange.upperBound + 30,
            fps: fps
        )

        try expectTimingCommitPacket(
            model: model,
            probe: probe,
            beforeCache: beforeCache,
            target: target,
            rebuildsBefore: rebuildsBefore,
            maximumLocalRowCount: 4,
            label: "long-gap timing installer"
        )
    }

    @Test func negativeStartRetimeKeepsWarmOverlapIDsEqualToColdBuild() {
        let (model, subtitles) = loadedModel(rowCount: 100)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let target = subtitles[0]
        model.subtitles[0] = target.updatingSignedTiming(
            startFrame: -30,
            endFrame: 60,
            fps: fps
        )

        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "negative start")
        #expect(model.timelineDerivedState().overlappingSubtitleIDs == [target.id])
    }

    @Test func unchangedCommitReinstallsWarmCacheWithoutRebuild() {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        model.subtitles = subtitles

        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "unchanged commit")
    }

    @Test func subframeMicroCueRetimeKeepsTheTimelineCacheWarmAndExact() {
        let cueCount = 4_096
        let step = 0.000_003
        let duration = 0.000_001
        let subtitles = (0..<cueCount).map { offset in
            let start = Double(offset) * step
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + duration,
                text: "Micro \(offset + 1)"
            )
        }
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: Double(totalFrames) / fps,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "c4-micro-cue.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = subtitles
        _ = model.timelineDerivedState()
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let pivot = cueCount / 2
        let target = subtitles[pivot]
        model.subtitles[pivot] = SubtitleSegment(
            id: target.id,
            index: target.index,
            start: target.start,
            end: target.end + duration / 2,
            text: target.text
        )

        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "micro-cue retime")
        #expect(model.timelineDerivedState().overlappingSubtitleIDs.isEmpty)
    }

    /// A drag emits many commits before release. None of them may rebuild.
    @Test func repeatedBoundaryCommitsNeverRebuildTheCache() {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let target = subtitles[10]
        let currentEndFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).upperBound

        for step in 1...20 {
            model.adjustSubtitleBoundary(
                segmentID: target.id,
                edge: .end,
                behavior: .singleEdge,
                targetFrame: currentEndFrame + step
            )
            _ = model.timelineDerivedState()
        }

        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "20-step drag")
    }

    // MARK: - Split / merge (count-changing timing edits)

    @Test func splitCommitKeepsTheTimelineCacheWarm() {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount
        let target = subtitles[64]
        let range = FrameClockSync.segmentFrameRange(for: target, fps: fps)

        model.splitSubtitleSegment(
            segmentID: target.id,
            splitFrame: (range.lowerBound + range.upperBound) / 2,
            leftText: "Left half",
            rightText: "Right half"
        )

        #expect(model.subtitles.count == subtitles.count + 1)
        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "split")
    }

    @Test func mergeCommitKeepsTheTimelineCacheWarm() {
        let (model, subtitles) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount

        model.mergeSubtitleSegments(
            leftSegmentID: subtitles[30].id,
            rightSegmentID: subtitles[31].id
        )

        #expect(model.subtitles.count < subtitles.count + 1)
        expectWarmAndExact(model, rebuildsBefore: rebuildsBefore, label: "merge")
    }

    // MARK: - Mutation guard

    /// The counters above only mean something if a genuine invalidation still
    /// costs exactly one attributed rebuild on this fixture.
    @Test func genuineInvalidationStillCostsOneAttributedRebuild() {
        let (model, _) = loadedModel(rowCount: 200)
        let rebuildsBefore = model.timelineCacheFullRebuildTotalCount

        model.timelineCache = nil
        model.noteTimelineCacheRebuildReason(.videoEnvelopeChanged)
        _ = model.timelineDerivedState()

        #expect(model.timelineCacheFullRebuildTotalCount == rebuildsBefore + 1)
        #expect(model.timelineCacheFullRebuildReasonCounts[.videoEnvelopeChanged] == 1)
    }
}
