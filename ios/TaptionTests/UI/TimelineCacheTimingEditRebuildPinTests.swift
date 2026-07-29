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
        let model = ContentViewModel(previewMode: false)
        let subtitles = document(rowCount: rowCount)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: Double(totalFrames) / fps,
            currentFrame: 0,
            totalFrames: totalFrames,
            fps: fps,
            resolution: .zero,
            sourceName: "c4-timing-edit.mp4"
        )
        model.silentVideoState = model.videoState
        model.subtitles = subtitles
        _ = model.timelineDerivedState()
        return (model, subtitles)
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
        #expect(
            warm == freshCache(for: model),
            "\(label): warm cache diverged from the cold rebuild",
            sourceLocation: sourceLocation
        )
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
