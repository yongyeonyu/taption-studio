import CoreGraphics
import Foundation

/// In-place clip reorder on the main timeline (`LAYDRG1205`).
///
/// A clip body held for the subtitle-segment long-press duration lifts and
/// reorders where it stands, the same contract subtitle segments follow
/// (`SUBTITLE_SEGMENT_UX_SCENARIO.md`). This policy owns only the UI-free
/// decisions: which slot a dragged clip lands in and how fast the viewport
/// scrolls near an edge. The document session stays with the existing clip
/// reorder owner.
enum NLEClipInPlaceReorderPolicy {
    /// One drawn clip as it stood when the drag lifted.
    struct Slot: Equatable, Sendable {
        let clipID: String
        let startFrame: Int
        let endFrame: Int

        var centerFrame: Double { Double(startFrame + endFrame) / 2 }
    }

    /// Same hold contract as subtitle segments.
    static var activationDuration: TimeInterval {
        SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
    }

    static var maximumTouchTravel: CGFloat {
        SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
    }

    /// Viewport fraction on each side that scrolls while a lifted clip is
    /// inside it, and the fixed speed it scrolls at: the subtitle Reorder
    /// values (`0...20%`, `80...100%`, `360 pt/s`).
    static let edgeBandFraction: CGFloat = 0.2
    static let edgeScrollPointsPerSecond: CGFloat = 360

    /// Index the dragged clip lands on among the drawn clips.
    ///
    /// The decision reads only the entry layout, never the live preview, so a
    /// slot cannot oscillate while its neighbours shift. Moving later, the
    /// dragged clip passes a neighbour once its trailing edge crosses that
    /// neighbour's entry centre; moving earlier, once its leading edge does.
    /// A zero or non-finite delta is the entry slot: returning the clip to
    /// where it started is a complete no-op.
    static func destinationIndex(
        entrySlots: [Slot],
        draggedClipID: String,
        frameDelta: Double
    ) -> Int? {
        guard let entryIndex = entrySlots.firstIndex(where: { $0.clipID == draggedClipID }) else {
            return nil
        }
        guard frameDelta.isFinite, frameDelta != 0 else { return entryIndex }
        let dragged = entrySlots[entryIndex]
        var index = entryIndex
        if frameDelta > 0 {
            let trailingFrame = Double(dragged.endFrame) + frameDelta
            for slot in entrySlots[(entryIndex + 1)...] {
                guard trailingFrame > slot.centerFrame else { break }
                index += 1
            }
        } else {
            let leadingFrame = Double(dragged.startFrame) + frameDelta
            for slot in entrySlots[..<entryIndex].reversed() {
                guard leadingFrame < slot.centerFrame else { break }
                index -= 1
            }
        }
        return index
    }

    /// Timeline frames the finger has travelled, counting what the viewport
    /// scrolled under it.
    static func frameDelta(
        translationX: CGFloat,
        consumedContentOffsetDelta: CGFloat,
        contentWidth: CGFloat,
        totalFrames: Int
    ) -> Double {
        guard contentWidth.isFinite, contentWidth > 0, totalFrames > 0,
              translationX.isFinite, consumedContentOffsetDelta.isFinite else {
            return 0
        }
        let effective = TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
            rawTranslationX: translationX,
            consumedContentOffsetDelta: consumedContentOffsetDelta
        )
        return Double(effective) * Double(totalFrames) / Double(contentWidth)
    }

    /// Content-offset velocity for a lifted clip at `dragScreenX`. Positive
    /// reveals earlier content. Zero until the finger has really moved, so a
    /// hold that happens to start inside a band never starts the clock.
    static func edgeScrollVelocity(
        dragScreenX: CGFloat,
        viewportWidth: CGFloat,
        hasHorizontalMovement: Bool
    ) -> CGFloat {
        guard hasHorizontalMovement, viewportWidth.isFinite, viewportWidth > 0 else {
            return 0
        }
        return TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: dragScreenX,
            viewportWidth: viewportWidth,
            edgeThreshold: viewportWidth * edgeBandFraction,
            maximumVelocity: edgeScrollPointsPerSecond,
            speedMode: .constantMaximum
        )
    }
}
