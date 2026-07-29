import CoreGraphics
import Foundation

/// Owner 2026-07-29:
///
///   "트랙패드 왼쪽 하단에 \"?\" 아이콘을 추가하자. 이건 스페셜 버튼 설정이
///    오른쪽이면 왼쪽하단, 왼쪽이면 오른쪽 하단으로 이동. 이건 트랙패드 도움말
///    팝업 창으로 열어줘."
///   "마찬가지로 룰러 오른쪽 하단에도 \"?\" 아이콘 추가해줘. 여기도 이 전체
///    세그먼트 뭉치에 대한 설명을 추가 할 예정."
///
/// The trackpad badge's side is NOT a new setting. It is the complement of the
/// existing `EditorInterfaceSettings.trackpadToolColumnSide` flip that the
/// special-button column already reads through
/// `TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(toolColumnSide:)`.
/// Deriving both from that single input is what makes "the `?` is never on the
/// same side as the special buttons" an invariant instead of two constants that
/// can drift apart — the same reasoning `EditModeSubtitleOverlayPlacementPolicy`
/// already applies to the edit-mode overlay.
nonisolated enum ContextHelpBadgePolicy {

    /// Which chunk of UI a `?` badge explains.
    nonisolated enum Surface: String, CaseIterable, Equatable, Sendable, Identifiable {
        var id: String { rawValue }

        /// The touch widget (trackpad) surface.
        case trackpad
        /// The ruler + clip segments + subtitle segments + global canvas stack.
        case timelineSegments

        /// Help topic opened by the badge. These topics live in
        /// `Language/screens/help.json` like every other help topic, so the
        /// owner edits their text there and drops screenshots into the asset
        /// catalog — no Swift edit needed. See `ContextHelpTopicPolicy`.
        var topicID: String {
            switch self {
            case .trackpad: return "help-touch-widget"
            case .timelineSegments: return "help-timeline-segments"
            }
        }

        var accessibilityIdentifier: String {
            "button.context_help.\(rawValue)"
        }

        var popupAccessibilityIdentifier: String {
            "popup.context_help.\(rawValue)"
        }

        var accessibilityLabelKey: String {
            switch self {
            case .trackpad: return "contextHelp.trackpad.label"
            case .timelineSegments: return "contextHelp.timelineSegments.label"
            }
        }

        var accessibilityLabelFallback: String {
            switch self {
            case .trackpad: return "Touch widget help"
            case .timelineSegments: return "Timeline segments help"
            }
        }
    }

    nonisolated enum Side: String, Equatable, Sendable {
        case leading
        case trailing
    }

    // MARK: - Geometry

    /// Visible glyph box. Small enough to read as chrome, not as a control the
    /// trackpad drag has to dodge.
    nonisolated static let badgeSize: CGFloat = 20

    /// Touch target. Bigger than the glyph so the tap is comfortable, still well
    /// under the 44pt HIG square because both hosts are drag/scrub surfaces and
    /// every point spent here is a point the finger cannot scrub.
    nonisolated static let touchTargetSize: CGFloat = 30

    /// Margin from the two edges the badge hugs. Shares the trackpad control
    /// rail's single spacing token so the badge lines up with the zoom/special
    /// column instead of inventing its own inset.
    nonisolated static let edgeInset: CGFloat = TimelineTrackpadSurfaceLayout.controlMargin

    // MARK: - Trackpad badge side

    /// Where the special-button / zoom column lives for a given setting.
    nonisolated static func specialColumnSide(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide,
        forceRightForLandscapeTextEditing: Bool = false
    ) -> Side {
        TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: toolColumnSide,
            forceRightForLandscapeTextEditing: forceRightForLandscapeTextEditing
        ) ? .leading : .trailing
    }

    /// The trackpad `?` badge side: ALWAYS the complement of the special column.
    /// `ContextHelpBadgePlacementPolicyTests` fails if these two ever agree.
    nonisolated static func trackpadBadgeSide(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide,
        forceRightForLandscapeTextEditing: Bool = false
    ) -> Side {
        specialColumnSide(
            toolColumnSide: toolColumnSide,
            forceRightForLandscapeTextEditing: forceRightForLandscapeTextEditing
        ) == .leading ? .trailing : .leading
    }

    /// Ruler badge side. The owner asked for the ruler badge at the bottom-RIGHT
    /// and did not mention the flip, so this is a fixed constant rather than a
    /// second derivation of `trackpadToolColumnSide`. Open question raised in the
    /// handoff: should this mirror too?
    nonisolated static let timelineSegmentsBadgeSide: Side = .trailing

    // MARK: - Ruler badge rect (viewport space)

    /// Badge touch rect in the timeline canvas's VIEWPORT coordinate space —
    /// bottom-right of the ruler band.
    ///
    /// Returns `nil` when the ruler band is too short or the viewport too narrow
    /// to host the badge without covering ruler ticks; the caller then renders
    /// nothing and registers no exclusion, so an empty/collapsed timeline never
    /// grows a floating `?`.
    nonisolated static func timelineSegmentsBadgeRect(
        viewportWidth: CGFloat,
        rulerHeight: CGFloat
    ) -> CGRect? {
        guard viewportWidth.isFinite,
              rulerHeight.isFinite,
              rulerHeight >= touchTargetSize,
              viewportWidth >= touchTargetSize * 2 else {
            return nil
        }
        return CGRect(
            x: viewportWidth - edgeInset - touchTargetSize,
            y: rulerHeight - edgeInset - touchTargetSize,
            width: touchTargetSize,
            height: touchTargetSize
        )
    }

    /// Touch-exclusion rects (viewport coordinates) that carve the badge out of
    /// the waveform scrub overlay.
    ///
    /// ⚠️ REQUIRED, not optional. The timeline canvas installs a `.highPriority`
    /// UIKit scrub recognizer across the WHOLE lane (ruler included), so a
    /// SwiftUI button drawn on top still never sees the touch unless its real
    /// geometry is registered here — the same trap
    /// `nleClipTrimHandleScrubExclusionRects` and
    /// `PlayheadCutBoundaryArrowsView.scrubExclusionRects` already document. Move
    /// the badge and this rect has to move in lockstep, which is why both come
    /// from `timelineSegmentsBadgeRect`.
    nonisolated static func timelineSegmentsBadgeScrubExclusionRects(
        viewportWidth: CGFloat,
        rulerHeight: CGFloat,
        canvasSize: CGSize
    ) -> [CGRect] {
        guard let rect = timelineSegmentsBadgeRect(
            viewportWidth: viewportWidth,
            rulerHeight: rulerHeight
        ) else {
            return []
        }
        guard rect.maxX >= 0,
              rect.minX <= canvasSize.width,
              rect.maxY >= 0,
              rect.minY <= canvasSize.height else {
            return []
        }
        return [rect]
    }
}

/// Which help topics are reachable ONLY from a `?` badge.
///
/// The two context topics are ordinary `HelpTopic`s (same JSON catalog, same
/// slide renderer, same screenshot pipeline) so the owner can author them
/// exactly like every other topic. They are filtered out of the main Help
/// screen's topic list because they would otherwise land after "Open Source
/// Licenses" — renumbering `topicOrder` for the six existing topics would
/// collide with other tracks editing `help.json`.
///
/// To surface them in the main Help list later, delete the id from this set.
nonisolated enum ContextHelpTopicPolicy {
    nonisolated static let contextOnlyTopicIDs: Set<String> = Set(
        ContextHelpBadgePolicy.Surface.allCases.map(\.topicID)
    )

    nonisolated static func isContextOnly(topicID: String) -> Bool {
        contextOnlyTopicIDs.contains(topicID)
    }

    /// The main Help screen's topic list: everything except the badge-only topics.
    nonisolated static func mainScreenTopics(_ topics: [HelpTopic]) -> [HelpTopic] {
        topics.filter { !isContextOnly(topicID: $0.id) }
    }

    nonisolated static func topic(
        for surface: ContextHelpBadgePolicy.Surface,
        in topics: [HelpTopic]
    ) -> HelpTopic? {
        topics.first { $0.id == surface.topicID }
    }
}
