import SwiftUI
import Combine
import UIKit

nonisolated enum SegmentTimelineDenseHitTestOverlayPolicy {
    static func isActive(
        isReducerActive: Bool,
        hitTestOnlyTargetCount: Int
    ) -> Bool {
        isReducerActive && hitTestOnlyTargetCount > 0
    }

    static func targetIndex(
        atContentX contentX: CGFloat,
        targetCount: Int,
        isGapAt: (Int) -> Bool,
        startXAt: (Int) -> CGFloat,
        widthAt: (Int) -> CGFloat,
        visualXAt: (Int) -> CGFloat,
        visualWidthAt: (Int) -> CGFloat
    ) -> Int? {
        guard targetCount > 0 else { return nil }
        for index in 0..<targetCount {
            let targetX = isGapAt(index) ? startXAt(index) : visualXAt(index)
            let targetWidth = max(1, isGapAt(index) ? widthAt(index) : visualWidthAt(index))
            if contentX >= targetX && contentX <= targetX + targetWidth {
                return index
            }
        }
        return nil
    }

    static func localX(
        forContentX contentX: CGFloat,
        isGap: Bool,
        startX: CGFloat,
        width: CGFloat,
        visualX: CGFloat,
        visualWidth: CGFloat
    ) -> CGFloat {
        let targetX = isGap ? startX : visualX
        let targetWidth = max(1, isGap ? width : visualWidth)
        return min(max(contentX - targetX, 0), targetWidth)
    }

    static func tapFrame(
        localX: CGFloat,
        width: CGFloat,
        startFrame: Int,
        endFrame: Int
    ) -> Int {
        let boundedX = min(max(localX, 0), max(width, 1))
        let frameSpan = max(1, endFrame - startFrame)
        let offsetFrame = Int((boundedX / max(width, 1) * CGFloat(frameSpan)).rounded())
        let frame = startFrame + offsetFrame
        let upperPlayableFrame = max(startFrame, endFrame - 1)
        return min(max(frame, startFrame), upperPlayableFrame)
    }
}

nonisolated enum SegmentTimelineDensePrimitiveReducerPolicy {
    static let denseVisibleBlockThreshold = 32

    /// Idle activation additionally requires blocks too narrow for
    /// per-block gestures (long-press merge, boundary arrows) to be
    /// meaningful; above this average width the per-view path keeps
    /// full interaction fidelity.
    static let idleDenseMaxAveragePointsPerBlock: CGFloat = 12

    static func isActive(
        isPlaying: Bool,
        usesLocalizedPlaybackVisualTransaction: Bool,
        visibleBlockCount: Int,
        staticTextBlockCount: Int,
        editingTextBlockCount: Int
    ) -> Bool {
        isPlaying &&
            usesLocalizedPlaybackVisualTransaction &&
            visibleBlockCount >= denseVisibleBlockThreshold &&
            staticTextBlockCount == 0 &&
            editingTextBlockCount == 0
    }

    /// c114 idle extension: the reducer originally engaged only during
    /// playback, so an idle fit-zoom timeline still materialized every
    /// visible block as an interactive SwiftUI subtree (gestures + UIKit
    /// tap recognizer + chrome overlay each), which is the dominant jank
    /// source with hundreds of segments. Interaction-critical segments
    /// (selection, editing, drags) stay per-view via the same critical-ID
    /// partition as the playback path.
    static func isActiveAtIdle(
        isPlaying: Bool,
        isSubtitleEditModeActive: Bool,
        hasActiveTrackGesture: Bool,
        showsBoundaryArrowHandles: Bool,
        visibleBlockCount: Int,
        staticTextBlockCount: Int,
        editingTextBlockCount: Int,
        viewportWidth: CGFloat
    ) -> Bool {
        // Edit mode no longer disables the idle dense reducer (owner directive
        // 20260708: fit-zoom edit-mode entry lagged and delayed the keyboard
        // because every sub-pixel segment still mounted a full interactive
        // view). Interaction-critical segments (selected/editing/handles/
        // merge) keep full per-block views via the same critical partition,
        // and the C137 hit-test overlay already routes edit-mode taps to
        // editing-focus transfer. The editing text block only exempts the
        // gate in edit mode because that block is interaction-critical and
        // keeps its text field; outside edit mode editing text still
        // disables the reducer.
        guard !isPlaying,
              !hasActiveTrackGesture,
              !showsBoundaryArrowHandles,
              staticTextBlockCount == 0,
              isSubtitleEditModeActive || editingTextBlockCount == 0,
              visibleBlockCount >= denseVisibleBlockThreshold,
              viewportWidth > 0
        else { return false }
        return viewportWidth / CGFloat(visibleBlockCount) <= idleDenseMaxAveragePointsPerBlock
    }

    static func keepsPerBlockPrimitive(
        isReducerActive: Bool,
        segmentID: UUID,
        criticalSegmentIDs: Set<UUID>
    ) -> Bool {
        !isReducerActive || criticalSegmentIDs.contains(segmentID)
    }

    static func needsHitTestOnlyPrimitive(
        isReducerActive: Bool,
        segmentID: UUID,
        criticalSegmentIDs: Set<UUID>
    ) -> Bool {
        isReducerActive && !criticalSegmentIDs.contains(segmentID)
    }
}

