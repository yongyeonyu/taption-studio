import Foundation

/// Which presentation-scoped trackpad gate currently owns the pad's inputs.
///
/// The gates themselves (`SubtitleSplitTrackpadHandleRoutingPolicy`,
/// `VideoFrameJumpTrackpadRoutingPolicy`,
/// `HomeRecentProjectTrackpadRoutingPolicy`) each answer a single
/// `(isPresented, input) -> route` question. This enum is the one place that
/// says which of them may ask at all, so two gates can never claim the same
/// input.
nonisolated enum TouchWidgetTrackpadPresentation: Equatable, Sendable, CaseIterable {
    /// No presentation-scoped gate: every shipped pad contract is in force.
    case none
    /// 자막 분할 (슬라이스 모드) dialog.
    case subtitleSplit
    /// 프레임 이동 popup.
    case videoFrameJump
    /// Home 최근 프로젝트 card.
    case homeRecentList
}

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
nonisolated enum TouchWidgetTrackpadPresentationPolicy {
    static func presentation(
        isSubtitleSplitPresented: Bool,
        isVideoFrameJumpPresented: Bool,
        isHomeRecentListVisible: Bool
    ) -> TouchWidgetTrackpadPresentation {
        if isSubtitleSplitPresented {
            return .subtitleSplit
        }
        if isVideoFrameJumpPresented {
            return .videoFrameJump
        }
        if isHomeRecentListVisible {
            return .homeRecentList
        }
        return .none
    }

    /// True when at most one presentation-scoped gate claims the pad. The
    /// editor's request paths keep this true; the resolver stays total anyway so
    /// a violation degrades to a documented priority instead of two live gates.
    static func isMutuallyExclusive(
        isSubtitleSplitPresented: Bool,
        isVideoFrameJumpPresented: Bool,
        isHomeRecentListVisible: Bool
    ) -> Bool {
        [
            isSubtitleSplitPresented,
            isVideoFrameJumpPresented,
            isHomeRecentListVisible
        ].filter { $0 }.count <= 1
    }
}
