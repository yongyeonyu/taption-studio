import Foundation
import CoreGraphics

/// Owner (07-29): "자막에디터 드래그 할 때 보이는 ui화면으로 전체 화면 위치 고정해줘.
/// 나는 이게 마음에 든다" + "자막에디터는 스크롤 될 때랑 멈췄을 때 ui가 바뀌면 안된다".
///
/// The retained scrub transcript (`SubtitleEditorScrubTranscriptSurface`) is
/// promoted from a drag-time overlay to the subtitle editor's ALWAYS-ON
/// presentation surface. One policy owns every mode split so the promotion is
/// a single decision, not scattered flags:
///
/// * Promoted (default): the transcript is mounted in both normal and edit
///   mode, rests visible (no show-on-scrub / hide-after-release transition),
///   and mirrors the shipping list's scroll view at rest so the two surfaces
///   can never present different scroll positions.
/// * Normal mode keeps today's scrub flow: bus transactions translate the
///   retained transcript while the shipping list stays frozen (leaf-only).
///   Playback uses the same retained path at subtitle boundaries; the shipping
///   list receives one final centered handoff when playback stops instead of a
///   virtualized-list scroll at every boundary.
/// * Edit mode is mirror-driven end to end: the shipping list already
///   center-follows every boundary (contract 16) and owns the live caret /
///   1-B in-place overlay / keyboard editing row, so the transcript follows
///   the list's UIScrollView and masks a transparent window over the live
///   focus row instead of consuming the bus a second time.
///
/// Kill switch: `AISS_EDITOR_SCRUB_SURFACE_ALWAYS=0` restores the pre-660
/// transient surface (normal-mode-only, alpha show/hide on scrub). Default —
/// variable absent or any other value — is promoted.
nonisolated enum SubtitleEditorScrubSurfacePromotionPolicy {
    static let killSwitchKey = "AISS_EDITOR_SCRUB_SURFACE_ALWAYS"

    static func isPromoted(environment: [String: String]) -> Bool {
        environment[killSwitchKey] != "0"
    }

    /// Process-wide resolution, read once. The surface topology must not flip
    /// mid-session, so views consult this cached value.
    static let isPromotedInProcess: Bool =
        isPromoted(environment: ProcessInfo.processInfo.environment)

    /// Legacy mounts the transcript only where it existed before promotion:
    /// the normal-mode subtitle editor.
    static func mountsRetainedTranscript(
        isPromoted: Bool,
        usesEditModeRowPresentation: Bool
    ) -> Bool {
        isPromoted || !usesEditModeRowPresentation
    }

    /// Promoted surfaces are visible at rest; legacy surfaces rest at alpha 0
    /// and appear only while a timeline scrub is live.
    static func surfaceRestsVisible(isPromoted: Bool) -> Bool {
        isPromoted
    }

    /// Legacy hides the transcript `finalHandoffDelay` after the release
    /// frame. Promoted keeps it up — the owner contract forbids any
    /// stopped ↔ scrubbing UI change.
    static func hidesAfterFinalScrubHandoff(isPromoted: Bool) -> Bool {
        !isPromoted
    }

    /// Scrub-transaction ownership. Normal mode: the transcript consumes the
    /// visual bus directly (shipping list frozen during the gesture). Edit
    /// mode: the shipping list is the follow authority and the transcript
    /// mirrors its scroll view, so consuming the bus here too would race the
    /// list by one main-loop turn and tear at the exposed live-row window.
    static func consumesScrubTransactions(
        usesEditModeRowPresentation: Bool
    ) -> Bool {
        !usesEditModeRowPresentation
    }

    /// Playback-boundary ownership follows the same split as timeline scrub,
    /// but requires the promoted surface because the legacy surface is hidden
    /// at rest. Edit mode remains shipping-list driven so its exposed live row
    /// (caret / text input / full-text overlay) cannot tear away from the mask.
    static func consumesPlaybackTransactions(
        isPromoted: Bool,
        usesEditModeRowPresentation: Bool
    ) -> Bool {
        isPromoted && !usesEditModeRowPresentation
    }

    /// At-rest offset mirroring (manual scroll, selection follow, playback
    /// follow all reach the transcript through the shipping scroll view's
    /// KVO, synchronously with the pixels the user sees).
    static func mirrorsShippingScroll(isPromoted: Bool) -> Bool {
        isPromoted
    }

    /// Edit mode must keep the live shipping row visible through the promoted
    /// surface: the caret (`PlayheadHighlightCaretRequestPolicy` path), the
    /// 1-B in-place full-text overlay and the keyboard text-editing flow all
    /// render in the live SwiftUI row. The transcript masks a transparent
    /// window over that row band; every other row is retained-drawn.
    static func exposesLiveFocusRow(
        isPromoted: Bool,
        usesEditModeRowPresentation: Bool
    ) -> Bool {
        isPromoted && usesEditModeRowPresentation
    }

    /// The 1-B overlay drops the per-line truncation, so its height can exceed
    /// the windowed row band and grow downward over the next rows. The exposed
    /// window must include that extension or the surface would clip the
    /// overlay's tail.
    static func exposedRowExtensionHeight(
        fullTextLineCount: Int,
        windowedRowHeight: CGFloat,
        lineHeight: CGFloat,
        lineSpacing: CGFloat,
        overlayVerticalPadding: CGFloat
    ) -> CGFloat {
        let lineCount = CGFloat(max(1, fullTextLineCount))
        let fullHeight = lineCount * max(0, lineHeight)
            + max(0, lineCount - 1) * max(0, lineSpacing)
            + max(0, overlayVerticalPadding) * 2
        return max(0, fullHeight - max(0, windowedRowHeight))
    }
}
