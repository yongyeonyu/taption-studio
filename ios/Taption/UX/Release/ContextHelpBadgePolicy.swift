import CoreGraphics
import Foundation

/// Owner 2026-07-29, final `?` design — the screen is read as THREE horizontal
/// bands and each band gets one `?` that explains everything in it:
///
///   "비디오 플레이어 오른쪽 상단에 \"?\"추가. 이건 비디오, 자막에디터에 대한
///    설명이야. 즉, 화면을 가로로 3개 나눠서 설명하는거지
///      비디오플레이어 \"?\" - 자막에디터, 상단메뉴, 비디오 플레이어 설명
///      룰러 위젯 \"?\" - 플레이해드, 룰러, 클립세그먼트, 자막세그먼트,
///                       글러벌 캔버스, 마커, 다이아몬드 핸들, 빨콩 동작 등
///      터치위젯 \"?\" - 터치위젯 동작, 메인플레이백 메뉴, 스페셜 버튼, 줌버튼 설명
///    그리고 이건 일반 모드만 나오게 하고 편집모드와 아이폰 모드에서는 나오지 않게."
///
/// So a user wondering "what is this bit?" presses the `?` nearest to it.
///
/// Two placement rules, both derived here and nowhere else:
///
///   * The TRACKPAD badge's side is the complement of the special-button
///     column's side. That is not a new setting — it is the existing
///     `EditorInterfaceSettings.trackpadToolColumnSide` flip that the column
///     already reads through `TimelineTrackpadControlColumnPolicy
///     .showsControlColumnOnLeft(toolColumnSide:)`. Deriving both from one input
///     is what makes "the `?` is never on the same side as the special buttons"
///     an invariant rather than two constants that can drift, the same reasoning
///     `EditModeSubtitleOverlayPlacementPolicy` applies to the edit-mode overlay.
///   * Every badge is anchored to ITS OWN WIDGET, never to a screen corner. In
///     portrait with `portraitKeyboardPosition == .aboveTrackpad` the touch
///     widget moves to the TOP of the timeline stack; a screen-anchored badge
///     would then point at the wrong thing, a widget-anchored one rides along.
nonisolated enum ContextHelpBadgePolicy {

    /// Which band of the screen a `?` badge explains.
    nonisolated enum Surface: String, CaseIterable, Equatable, Sendable, Identifiable {
        var id: String { rawValue }

        /// Top band — the video player, the top menu and the subtitle editor.
        case videoPlayer
        /// Middle band — the ruler widget and everything stacked with it.
        case timelineSegments
        /// Bottom band — the touch widget (trackpad) and its control rail.
        case trackpad

        /// Help topic opened by the badge. These are ordinary `HelpTopic`s in
        /// `Language/screens/help.json`, so the owner edits their text there and
        /// drops screenshots into the asset catalog — no Swift edit needed.
        var topicID: String {
            switch self {
            case .videoPlayer: return "help-video-and-editor"
            case .timelineSegments: return "help-timeline-segments"
            case .trackpad: return "help-touch-widget"
            }
        }

        /// Asset-catalog prefix for this topic's screenshots. Combined with a
        /// covered-item slug it yields the exact PNG name the owner drops in.
        var assetPrefix: String {
            switch self {
            case .videoPlayer: return "help_video_editor"
            case .timelineSegments: return "help_timeline_segments"
            case .trackpad: return "help_touch_widget"
            }
        }

        /// The owner's confirmed coverage list for this badge, in order. Each
        /// entry is ONE slide slot in the popup — a screenshot placeholder plus a
        /// description — so the owner can see exactly which item goes where.
        ///
        /// `everySurfaceHasOneSlideSlotPerCoveredItem` fails if the authored
        /// topic and this list disagree, which is what stops a newly covered item
        /// from ending up with nowhere to live.
        var coveredItemSlugs: [String] {
            switch self {
            case .videoPlayer:
                return [
                    "video_player",
                    "top_menu",
                    "subtitle_editor"
                ]
            case .timelineSegments:
                return [
                    "playhead",
                    // "빨콩" — the playhead's red knob. Owner's own word; see
                    // `TimelinePlayheadOverlayComponents`
                    // ("클립 경계에서 플레이헤드의 빨콩이 올라가지 않음").
                    "playhead_red_knob",
                    "ruler",
                    "markers",
                    "clip_segments",
                    "subtitle_segments",
                    "diamond_handles",
                    "global_canvas"
                ]
            case .trackpad:
                // Owner (build 34) — "도움말 항목과 터치패드 위젯의 도움말 보고
                // 수정, 개선": the three original control items keep their slots
                // and their existing screenshot names, and the widget's own
                // gestures are broken out so each one is a readable step with a
                // place for its own picture. The gesture slots are the shipped
                // contracts, not a wish list: `precise_scrub` is
                // `TrackpadFrameDetentPolicy`, `shuttle` is
                // `TrackpadShuttleGesturePolicy`, `two_finger` and `taps` are
                // `TimelineTrackpadGesturePolicy` plus
                // `EditorMultiFingerUndoRedoGestureLayer`, `subtitle_split` is
                // `SubtitleSplitTrackpadHandleRoutingPolicy`, and `keyboard` is
                // the touch surface's `preservesKeyboardOnTouch` path.
                return [
                    "touch_widget",
                    "precise_scrub",
                    "shuttle",
                    "two_finger",
                    "taps",
                    "subtitle_split",
                    "keyboard",
                    "playback_menu",
                    "special_buttons",
                    "zoom_buttons",
                    "subtitle_slice_down",
                    "clip_slice_up",
                    "undo_gesture",
                    "redo_gesture",
                    "split_confirm",
                    "split_cancel",
                    "playback_search_mode",
                    "playback_target_mode",
                    "playback_menu_move",
                    "special_step_frames",
                    "special_play_pause",
                    "special_loop_playback",
                    "special_align_timing",
                    "special_cut_subtitle",
                    "special_cut_clip",
                    "special_erase_selection",
                    "special_lasso_selection",
                    "special_spell_correction",
                    "special_translate_english",
                    "special_edit_mode",
                    "special_save_project",
                    "special_microphone",
                    "special_undo",
                    "special_redo"
                ]
            }
        }

        /// PNG name for one covered item. Drop
        /// `ios/Taption/Assets.xcassets/<name>.imageset` and the slide renders.
        func imageName(forCoveredItem slug: String) -> String {
            "\(assetPrefix)_\(slug)"
        }

        var expectedSlideImageNames: [String] {
            coveredItemSlugs.map { imageName(forCoveredItem: $0) }
        }

        var accessibilityIdentifier: String {
            "button.context_help.\(rawValue)"
        }

        var popupAccessibilityIdentifier: String {
            "popup.context_help.\(rawValue)"
        }

        var accessibilityLabelKey: String {
            "contextHelp.\(rawValue).label"
        }

        var accessibilityLabelFallback: String {
            switch self {
            case .videoPlayer: return "Video and subtitle editor help"
            case .timelineSegments: return "Timeline segments help"
            case .trackpad: return "Touch widget help"
            }
        }
    }

    nonisolated enum Side: String, Equatable, Sendable {
        case leading
        case trailing
    }

    // MARK: - Visibility — ONE decision point for all three badges

    /// Owner 2026-07-29 (confirmed, including the orientation correction):
    ///
    ///   * normal mode ONLY — the badges disappear in edit mode;
    ///   * iPad ONLY — never on iPhone;
    ///   * BOTH orientations — orientation is deliberately NOT a gate.
    ///
    /// All three call sites route through this one function. Each badge deciding
    /// for itself is exactly how three copies drift apart, so
    /// `visibilityIsDecidedInOnePlace` source-scans the call sites for a
    /// hand-rolled mode / idiom check.
    ///
    /// Fail-closed on `nil`: a caller that cannot state its mode (the
    /// landscape-editing frame builder passes nothing) gets NO badge rather than
    /// a badge in a mode the owner excluded.
    nonisolated static func showsBadges(
        editorUIMode: EditorUIMode?,
        isPhoneIdiom: Bool
    ) -> Bool {
        guard !isPhoneIdiom else { return false }
        guard let editorUIMode else { return false }
        return editorUIMode.isNormal
    }

    // MARK: - Geometry

    /// Visible glyph box. Small enough to read as chrome, not as a control the
    /// drag/scrub surfaces underneath have to dodge.
    nonisolated static let badgeSize: CGFloat = 20

    /// Touch target. Bigger than the glyph so the tap is comfortable, still well
    /// under the 44pt HIG square because two of the three hosts are drag/scrub
    /// surfaces and every point spent here is a point the finger cannot scrub.
    nonisolated static let touchTargetSize: CGFloat = 30

    /// Margin from the two edges a badge hugs. Shares the trackpad control rail's
    /// single spacing token so the badge lines up with the zoom/special column
    /// instead of inventing its own inset.
    nonisolated static let edgeInset: CGFloat = TimelineTrackpadSurfaceLayout.controlMargin

    /// Extra top inset for the VIDEO badge only.
    ///
    /// The video panel's very top-right corner is already occupied by the source
    /// status row and the close ✕ (`VideoPlayerPanelView`'s own `.topTrailing`
    /// overlay). The badge drops below that row so it covers neither, while still
    /// reading as "top right of the video player".
    nonisolated static let videoBadgeTopInset: CGFloat = 44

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
    /// `ContextHelpBadgePolicyTests` fails if these two ever agree.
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
    /// and did not tie it to the tool-column flip, so this is a fixed constant
    /// rather than a second derivation. Open question in the handoff: mirror too?
    nonisolated static let timelineSegmentsBadgeSide: Side = .trailing

    // MARK: - Ruler badge rect (viewport space)

    /// Badge touch rect in the timeline canvas's VIEWPORT coordinate space —
    /// bottom-right of the ruler band.
    ///
    /// Returns `nil` when the ruler band is too short or the viewport too narrow
    /// to host the badge without covering ruler ticks; the caller then renders
    /// nothing and registers no exclusion, so a collapsed timeline (or a very
    /// narrow portrait layout) never grows a floating `?` over its own content.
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

    /// Touch-exclusion rects (viewport coordinates) that carve the ruler badge
    /// out of the waveform scrub overlay.
    ///
    /// ⚠️ REQUIRED, not optional. The timeline canvas installs a `.highPriority`
    /// UIKit scrub recognizer across the WHOLE lane, ruler included, so a SwiftUI
    /// button drawn on top still never sees the touch unless its real geometry is
    /// registered here — the same trap as
    /// `nleClipTrimHandleScrubExclusionRects`. Move the badge and this rect must
    /// move in lockstep, which is why both come from `timelineSegmentsBadgeRect`.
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
/// The three context topics are ordinary `HelpTopic`s (same JSON catalog, same
/// slide renderer, same screenshot pipeline) so the owner authors them exactly
/// like every other topic. They are filtered out of the main Help screen's topic
/// list because they would otherwise land after "Open Source Licenses" —
/// renumbering `topicOrder` for the six existing topics would collide with other
/// tracks editing `help.json`.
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
