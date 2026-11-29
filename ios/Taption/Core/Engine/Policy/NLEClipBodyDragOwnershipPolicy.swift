import Foundation

/// WAVJMP1129: one owner per drag that starts on a clip body in the waveform
/// panel.
///
/// The waveform lane's canvas scrub (`TimelineViewportScrubTouchOverlay`,
/// `.waveformDrag`) and the clip body pan (`NLEClipStripView`) can both see
/// the same touch: the canvas through its UIKit touch view, the clip through
/// SwiftUI's gesture recognizers on the hosting view. Both used to publish
/// frames and send `finished`, and the last one won. The canvas receives
/// `touchesBegan` at touch-down, before the clip pan's 10 pt drag threshold,
/// so it claims the touch first; the clip pan then yields for that gesture.
/// A touch the canvas lets through (inside a clip exclusion rect) never
/// claims, and the clip pan stays the only owner.
nonisolated enum NLEClipBodyDragOwnershipPolicy {
    static func clipBodyPanPublishes(canvasScrubOwnsTouch: Bool) -> Bool {
        !canvasScrubOwnsTouch
    }

    /// Start frame of a waveform-drag scrub. The coordinator's layout is the
    /// one SwiftUI last handed it and can trail the model after a seek, so
    /// the live model frame wins when one is available.
    static func waveformScrubAnchorFrame(
        liveFrame: Int?,
        layoutFrame: Int,
        totalFrames: Int
    ) -> Int {
        FrameClockSync.clampedFrame(
            liveFrame ?? layoutFrame,
            totalFrames: max(1, totalFrames)
        )
    }
}

/// WAVJMP1129: which waveform canvas scrub, if any, currently owns a touch.
@MainActor
final class NLEClipBodyDragOwnership {
    static let shared = NLEClipBodyDragOwnership()

    private var canvasOwner: ObjectIdentifier?

    var canvasScrubOwnsTouch: Bool { canvasOwner != nil }

    func setCanvasTouchActive(_ isActive: Bool, owner: AnyObject) {
        let id = ObjectIdentifier(owner)
        if isActive {
            canvasOwner = id
        } else if canvasOwner == id {
            canvasOwner = nil
        }
    }
}
