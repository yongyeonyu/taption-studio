import Foundation
import TaptionCoreEngine

/// Which presentation-scoped trackpad gate currently owns the pad's inputs.
///
/// The gates themselves (`SubtitleSplitTrackpadHandleRoutingPolicy`,
/// `VideoFrameJumpTrackpadRoutingPolicy`,
/// `HomeRecentProjectTrackpadRoutingPolicy`) each answer a single
/// `(isPresented, input) -> route` question. This enum is the one place that
/// says which of them may ask at all, so two gates can never claim the same
/// input.
///
/// - `none`: no presentation-scoped gate; every shipped pad contract is in force
/// - `subtitleSplit`: 자막 분할 (슬라이스 모드) dialog
/// - `videoFrameJump`: 프레임 이동 popup
/// - `homeRecentList`: Home 최근 프로젝트 card
typealias TouchWidgetTrackpadPresentation = TaptionCoreEngine.TouchWidgetTrackpadPresentation

/// Priority resolver shared by every presentation-scoped trackpad gate.
///
/// Priority order, highest first: `subtitleSplit` > `videoFrameJump` >
/// `homeRecentList`. The order is a tie-break of last resort, not a real
/// schedule — the editor already guarantees these are mutually exclusive:
///
/// - `requestVideoFrameJump` clears `pendingSubtitleSplitDraft` before it seeds
///   `pendingVideoFrameJumpDraft`, and `requestSubtitleSplit` clears
///   `pendingVideoFrameJumpDraft` before it seeds the split draft;
/// - the Home card exists only with no media loaded, which is exactly when
///   neither editor popup can be requested.
///
/// `isMutuallyExclusive` exposes that invariant so a test can assert it instead
/// of trusting the ordering to paper over a future overlap.
typealias TouchWidgetTrackpadPresentationPolicy =
    TaptionCoreEngine.TouchWidgetTrackpadPresentationPolicy

/// App compatibility names for the package-owned completed-double-tap route.
/// UIKit recognizes the gesture and app closures execute the action; the Core
/// Engine library owns which action wins.
typealias TouchWidgetTrackpadCompletedDoubleTapRoute =
    TaptionCoreEngine.TouchWidgetTrackpadCompletedDoubleTapRoute
typealias TouchWidgetTrackpadCompletedDoubleTapRouting =
    TaptionCoreEngine.TouchWidgetTrackpadCompletedDoubleTapRouting
