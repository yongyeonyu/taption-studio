import CoreGraphics
import Foundation

/// Cheap superset-identity tokens for SubtitleFrameTrackView cache gates.
///
/// These tokens sit in front of the heavier signature builders. If a token is
/// unchanged, the corresponding signature inputs are guaranteed unchanged and
/// the cache can return its last payload without rebuilding the signature.
///
/// Completeness map:
/// - Block collection: `displaySubtitles` is guarded by
///   `ContentViewModel.subtitleSourceRevision`, plus total frames, normalized
///   FPS, boundary preview ranges, split preview, forced move preview ranges,
///   and magnet strength step.
/// - Visible layout: `blocks` are guarded by the upstream block-collection
///   payload revision, plus retained frame range, total frames, content width,
///   block/handle geometry, pinned IDs, and attached diamond handles.
/// - Text layout pass: visible block layouts are guarded by the upstream
///   visible-layout payload revision, plus source window, critical segment IDs,
///   editing ID, font size, max line count, and phone simplification states.
nonisolated enum SubtitleFrameTrackCacheGeneration {
    nonisolated struct BoundaryFrameRange: Equatable, Sendable {
        let segmentID: UUID
        let startFrame: Int
        let endFrame: Int
    }

    nonisolated struct BlockCollection: Equatable, Sendable {
        let subtitlesRevision: UInt64
        let totalFrames: Int
        let fpsMilliframe: Int64
        let displayFrameRanges: [BoundaryFrameRange]?
        let splitPreview: SubtitleSegmentSplitPreview?
        let forcedSelectionMovePreviewFrameRanges: [BoundaryFrameRange]?
        let magnetSnappingStrengthStep: Int
    }

    nonisolated struct VisibleLayout: Equatable, Sendable {
        let blockCollectionRevision: UInt64
        let renderFrameRange: ClosedRange<Int>
        let totalFrames: Int
        let contentWidth: CGFloat
        let segmentBlockHeight: CGFloat
        let arrowWidth: CGFloat
        let diamondSize: CGFloat
        let pinnedIDs: Set<UUID>
        let attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>
    }

    nonisolated struct TextLayoutPass: Equatable, Sendable {
        let visibleLayoutRevision: UInt64
        let sourceWindow: SegmentTimelineViewportStaticTextSourceWindow
        let criticalSegmentIDs: [UUID]
        let editingSubtitleID: UUID?
        let timelineFontSize: CGFloat
        let maxDisplayLineCount: Int
        let aggressiveSimplificationStates: [Bool]
        /// Sorted focus-LOD text rendering IDs; nil when focus-LOD is
        /// dark/inactive. Quantized upstream so playback ticks do not
        /// churn this token every frame.
        let textFocusRenderingIDs: [UUID]?
    }

    static func blockCollection(
        subtitlesRevision: Int,
        totalFrames: Int,
        fps: Double,
        displayFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        splitPreview: SubtitleSegmentSplitPreview?,
        forcedSelectionMovePreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
        magnetSnappingStrengthStep: Int
    ) -> BlockCollection {
        BlockCollection(
            subtitlesRevision: unsignedRevision(subtitlesRevision),
            totalFrames: totalFrames,
            fpsMilliframe: fpsMilliframe(fps),
            displayFrameRanges: boundaryFrameRanges(displayFrameRanges),
            splitPreview: splitPreview,
            forcedSelectionMovePreviewFrameRanges: boundaryFrameRanges(forcedSelectionMovePreviewFrameRanges),
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    static func visibleLayout(
        blockCollectionRevision: UInt64,
        renderFrameRange: ClosedRange<Int>,
        totalFrames: Int,
        frameGeometry: TimelineViewportFrameGeometry,
        segmentBlockHeight: CGFloat,
        arrowSize: CGSize,
        diamondSize: CGFloat,
        pinnedIDs: Set<UUID>,
        attachedDiamondHandleKeys: Set<SubtitleBoundaryHandleKey>
    ) -> VisibleLayout {
        VisibleLayout(
            blockCollectionRevision: blockCollectionRevision,
            renderFrameRange: renderFrameRange,
            totalFrames: totalFrames,
            contentWidth: frameGeometry.contentWidth,
            segmentBlockHeight: segmentBlockHeight,
            arrowWidth: arrowSize.width,
            diamondSize: diamondSize,
            pinnedIDs: pinnedIDs,
            attachedDiamondHandleKeys: attachedDiamondHandleKeys
        )
    }

    static func textLayoutPass(
        visibleLayoutRevision: UInt64,
        sourceWindow: SegmentTimelineViewportStaticTextSourceWindow,
        criticalSegmentIDs: Set<UUID>,
        editingSubtitleID: UUID?,
        timelineFontSize: CGFloat,
        maxDisplayLineCount: Int,
        aggressiveSimplificationStates: [Bool],
        textFocusRenderingIDs: Set<UUID>? = nil
    ) -> TextLayoutPass {
        TextLayoutPass(
            visibleLayoutRevision: visibleLayoutRevision,
            sourceWindow: sourceWindow,
            criticalSegmentIDs: criticalSegmentIDs.sorted { $0.uuidString < $1.uuidString },
            editingSubtitleID: editingSubtitleID,
            timelineFontSize: timelineFontSize,
            maxDisplayLineCount: maxDisplayLineCount,
            aggressiveSimplificationStates: aggressiveSimplificationStates,
            textFocusRenderingIDs: textFocusRenderingIDs?.sorted { $0.uuidString < $1.uuidString }
        )
    }

    static func nextRevision(after revision: UInt64) -> UInt64 {
        revision == UInt64.max ? 1 : revision + 1
    }

    static func boundaryFrameRanges(
        _ ranges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> [BoundaryFrameRange]? {
        ranges?.map { segmentID, range in
            BoundaryFrameRange(
                segmentID: segmentID,
                startFrame: range.startFrame,
                endFrame: range.endFrame
            )
        }
        .sorted { lhs, rhs in
            lhs.segmentID.uuidString < rhs.segmentID.uuidString
        }
    }

    static func fpsMilliframe(_ fps: Double) -> Int64 {
        Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
    }

    static func unsignedRevision(_ revision: Int) -> UInt64 {
        UInt64(max(0, revision))
    }
}
