import CoreGraphics
import Foundation

/// Bounded emission rule for the `subtitle_editor_scroll_offset_changed`
/// automation event.
///
/// Owner (build 38, device): "dragging the video player still scrolls the
/// subtitle editor". Half of that sentence was already measurable — the window
/// stage pan records every claim, begin and end — and the build-38 device
/// session shows that half working: both real on-video drags
/// (`09:50:05.505` and `09:50:06.432`, translation_y `228` and `166`) were
/// claimed at begin time and owned end to end, with zero `should_begin_pan`
/// refusals in the whole session.
///
/// The OTHER half — "and the subtitle editor did not move" — had no measurement
/// at all. The editor's only scroll rows are
/// `subtitle_editor_scroll_state_write_after_handoff`, which exist solely inside
/// a 0.5 s scrub-handoff attribution window, so a silent log means "nothing
/// scrolled" and "no window was armed" identically. Ownership was proven; the
/// leak was not disproven.
///
/// This is the bound that makes the editor's own motion loggable without turning
/// a 120 Hz scroll into 120 rows per second: both edges of a movement session
/// are always recorded, and the movement between them is sampled at most once
/// per `movementRowInterval`.
nonisolated enum SubtitleEditorScrollLeakProbePolicy {
    /// Smallest gap between two `move` rows inside one movement session.
    static let movementRowInterval: TimeInterval = 0.25

    /// Hard per-session ceiling, so a stuck scroll view cannot fill the log.
    static let sessionRowCap = 400

    enum Phase: String, Equatable, Sendable {
        case begin
        case move
        case end
    }

    /// Whether the movement is being driven by a physical input on the editor's
    /// own scroll view rather than by a programmatic follow, seed or centering
    /// command.
    ///
    /// Deceleration counts as user driven on purpose: it is the tail of a real
    /// finger drag, and "the editor was still coasting from an earlier editor
    /// drag" is one of the competing explanations this event has to be able to
    /// separate from "a video-owned pan moved it".
    static func isUserDriven(
        isTracking: Bool,
        isDragging: Bool,
        isDecelerating: Bool,
        isScrollbarDragging: Bool
    ) -> Bool {
        isTracking || isDragging || isDecelerating || isScrollbarDragging
    }

    /// The row this delivery carries, or `nil` when nothing changed and the
    /// throttle window is still open.
    static func phase(
        isMoving: Bool,
        wasMoving: Bool,
        now: TimeInterval,
        lastMovementRowAt: TimeInterval?
    ) -> Phase? {
        guard isMoving else {
            return wasMoving ? .end : nil
        }
        guard wasMoving else { return .begin }
        guard let lastMovementRowAt else { return .move }
        return now - lastMovementRowAt >= movementRowInterval ? .move : nil
    }

    static func emits(recordedRowCount: Int) -> Bool {
        recordedRowCount < sessionRowCap
    }

    /// The surface that moved the editor, recorded on every probe row.
    ///
    /// Owner (build 39, device): the whole V3 fix shipped — published pan owner,
    /// `isScrollEnabled = false` on every sibling scroll view, two-finger
    /// ownership, pinned deceleration — and a vertical drag on the video STILL
    /// scrolled the subtitle editor. `is_user_driven` alone could not say why,
    /// because it is `true` for three different surfaces at once.
    ///
    /// The simulator evidence that closed it
    /// (`ios/Reports/Automation/UITests/.../VideoDragSubtitleEditorScrollLeak`,
    /// centre-stage drag at window `(1015, 247.5)`) reads
    /// `is_scrollbar_dragging: 1, is_tracking: 0, is_dragging: 0`: the editor's
    /// own custom scrollbar took the video's touch and drove the list with
    /// `setContentOffset`. That path is not a `UIScrollView` pan and not a
    /// gesture recognizer, so neither the failure requirement nor the
    /// suspension could see it. A row must therefore name its writer.
    enum MovementSource: String, Equatable, Sendable {
        /// The editor list's own `UIScrollView` pan (or its coast).
        case userPan = "user_pan"
        /// The editor's raw-touch scrollbar, which writes `setContentOffset`
        /// directly and is blocked by nothing the recognizer graph owns.
        case scrollbarDrag = "scrollbar_drag"
        /// A center/keep-visible follow command from the panel.
        case programmaticFollow = "programmatic_follow"
        /// A follow issued inside the scrub center-handoff window.
        case scrubTranscript = "scrub_transcript"
        /// A seed or restatement that carries no new position.
        case other
    }

    /// Ordered so the surface that can hide inside another one is named first:
    /// a scrollbar drag also reports `is_user_driven`, so asking about the pan
    /// first would file the leak under `user_pan` forever.
    static func source(
        isTracking: Bool,
        isDragging: Bool,
        isDecelerating: Bool,
        isScrollbarDragging: Bool,
        isScrubHandoffWindowOpen: Bool,
        isSeedDelivery: Bool
    ) -> MovementSource {
        if isScrollbarDragging { return .scrollbarDrag }
        if isTracking || isDragging || isDecelerating { return .userPan }
        if isSeedDelivery { return .other }
        return isScrubHandoffWindowOpen ? .scrubTranscript : .programmaticFollow
    }
}

/// Which touches the subtitle editor's always-visible scrollbar may take, and
/// when it may move the list at all.
///
/// Owner (build 39, device): "비디오플레이어 위에서 세로로 드래그 하면 자막에디터가
/// 스크롤되는 문제 여전히 있음". Every earlier fix answered the recognizer
/// contest between the video-stage pan and the editor's `UIScrollView`. The
/// surviving path never entered that contest: `ScrollbarTouchView` is a plain
/// `UIView` that answers raw `touchesBegan/Moved` and writes the list's offset
/// through the scroll driver, so `require(toFail:)`, `isScrollEnabled = false`
/// and the published pan owner all pass straight over it.
///
/// Its hit test was written as "the trailing `captureWidth` points of my own
/// bounds" but expressed as `point.x >= bounds.width - captureWidth` with NO
/// upper bound — an unbounded half-plane. `hitTest` checks a subview's
/// `point(inside:)`, not its frame, so the whole video stage (which sits to the
/// right of the editor panel at the same vertical band) resolved to the
/// scrollbar. Measured on the simulator: touch-down in the middle of the video
/// jumped the list to offset `3309` and then tracked the finger to `3560`
/// before the stage pan had even begun.
nonisolated enum SubtitleEditorScrollbarTouchCapturePolicy {
    /// Grab band, measured inward from the scrollbar's trailing edge.
    static let captureWidth: CGFloat = 16

    /// Whether a local point is on the scrollbar's grab band.
    ///
    /// `trailingOverhang` keeps the established reach at the panel's outer
    /// edge — the view is laid out one point inside it — while the band stays
    /// bounded on both sides, which is the whole fix.
    static func capturesTouch(
        atLocalPoint point: CGPoint,
        bounds: CGRect,
        captureWidth: CGFloat = captureWidth,
        trailingOverhang: CGFloat
    ) -> Bool {
        guard bounds.width > 0, bounds.height > 0 else { return false }
        let minimumX = bounds.maxX - max(0, captureWidth)
        let maximumX = bounds.maxX + max(0, trailingOverhang)
        return point.x >= minimumX
            && point.x <= maximumX
            && point.y >= bounds.minY
            && point.y <= bounds.maxY
    }

    /// Whether the scrollbar may move the list right now.
    ///
    /// Second line of defence, and the one that makes the owner's rule absolute
    /// for a surface the suspension cannot reach: while a video-stage pan owns
    /// the live touch the editor does not scroll AT ALL, including from a
    /// second finger that lands on the scrollbar mid-pan.
    static func allowsDrive(hasLiveStagePanOwner: Bool) -> Bool {
        VideoStagePanScrollSuspensionPolicy.allowsSiblingScroll(
            hasLiveStagePanOwner: hasLiveStagePanOwner
        )
    }
}

/// Whether a sibling scroll view may move while a video-stage pan owns the live
/// touch.
///
/// The failure requirement between the stage pan and every list scroll view is
/// the first line of defence, but it only decides which recognizer WINS the
/// contest. It says nothing once the stage pan has already won: a scroll view
/// that is decelerating from an earlier drag keeps moving, a second finger can
/// still drive it, and a scroll view whose pan never entered the contest (one
/// created mid-gesture, or driven by an indirect scroll event) is not bound by
/// it at all.
///
/// The owner's rule is absolute — while a video-stage pan owns the touch the
/// subtitle editor must not scroll AT ALL — so the enforcement has to live at
/// the scroll view itself, not only in the recognizer graph.
nonisolated enum VideoStagePanScrollSuspensionPolicy {
    /// Fingers the stage pan owns before it fails.
    ///
    /// It was `1`, and that is a leak the ownership rules cannot see: a
    /// two-finger swipe on the video puts a second touch on a recognizer whose
    /// maximum is one, so the stage pan FAILS from `.possible` — before
    /// `shouldBegin` is ever asked, with no claim row and no ownership row —
    /// and the subtitle editor's scroll view, which accepts one *or two*
    /// fingers and was only waiting for exactly that failure, resolves the
    /// swipe. A two-finger scroll on the video is the owner's "스크롤 동작" as
    /// much as a one-finger drag is, so the stage takes both counts. Three or
    /// more stays out: those belong to the system.
    static let maximumOwnedTouchCount = 2

    /// A sibling scroll view scrolls only while no video-stage pan owns a live
    /// touch.
    static func allowsSiblingScroll(hasLiveStagePanOwner: Bool) -> Bool {
        !hasLiveStagePanOwner
    }

    /// Whether suspending a scroll view must also halt an in-flight coast.
    ///
    /// `isScrollEnabled = false` stops the scroll view from accepting new
    /// touches, but a deceleration already in flight is an animation the flag
    /// does not necessarily cancel. The editor coasting from an earlier flick
    /// while the finger drives the video reads to the owner exactly like the
    /// leak, so the coast is pinned to its current offset instead.
    static func haltsDeceleration(isDecelerating: Bool) -> Bool {
        isDecelerating
    }

    /// The value a suspended scroll view is restored to when the owned pan ends.
    ///
    /// The recorded pre-suspension value wins, never a hard-coded `true`: a
    /// scroll view that was already disabled by its own owner (`scrollDisabled`,
    /// a modal surface, an empty list) must not be silently re-enabled by the
    /// video stage releasing a drag.
    static func restoredScrollEnabled(recorded: Bool?) -> Bool {
        recorded ?? true
    }

    /// Whether a scroll view that registers while a pan is already owned must be
    /// suspended immediately.
    ///
    /// SwiftUI recreates the subtitle editor's backing scroll view on list, mode
    /// and layout changes, and the ownership manager re-walks the window on
    /// every stage layout pass — including passes that happen mid-drag. A scroll
    /// view that appears inside an owned pan and is left enabled is exactly the
    /// hole the failure requirement cannot close either.
    static func suspendsOnRegistration(hasLiveStagePanOwner: Bool) -> Bool {
        hasLiveStagePanOwner
    }
}
