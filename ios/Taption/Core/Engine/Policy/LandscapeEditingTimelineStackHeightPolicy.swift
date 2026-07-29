import CoreGraphics

/// Owner 2026-07-29 edit-mode redesign, spec 7:
///
/// > "편집모드의 글로벌 캔버스 높이가 너무 높음. 일반모드와 동일하게 해줘.
/// >  룰러, 클립세그먼트, 자막세그먼트, 글로벌캔버스 모두 일반 모드의 높이를 맞추고
/// >  그 높이에 맞춰서 비디오 플레이어 위젯을 기본값(16:9에서)으로 맞춰"
///
/// ## Why edit mode was different
///
/// Both modes render the same `SubtitleSegmentsPanelView`, but they resolve its
/// internal metrics through **different** entry points:
///
/// - Normal mode (`showsEmbeddedTouchControls == true`) calls
///   `SubtitleSegmentsPanelLayoutMetrics.resolve(...)`, which caps the global
///   canvas at `min(44, max(30, panelHeight * 0.10)) - spacing` and hands the
///   whole remainder to the touch widget.
/// - Edit mode (`showsEmbeddedTouchControls == false`, the touch widget is its
///   own absolute frame slot) calls `.timelineStackOnly(...)`, whose global
///   canvas is `panelHeight - trackHeight - spacing` — i.e. **all** the leftover.
///
/// So the edit-mode global canvas silently absorbed everything the absolute
/// frame layout gave the timeline stack (58% of the keyboard-safe frame height).
/// That is the "너무 높음", and it is also why the touch widget was small.
///
/// This policy resolves the four surfaces from the *normal-mode* numbers, so the
/// edit-mode stack is provably the same height rather than merely similar, and
/// returns the leftover to the touch widget (spec 5).
nonisolated enum LandscapeEditingTimelineStackHeightPolicy {
    /// The touch widget never collapses, no matter how tall the normal-mode
    /// stack is on a short landscape canvas with the keyboard raised.
    static let minimumTouchWidgetHeight: CGFloat = 120

    /// Floors used when the keyboard-safe frame cannot fit the normal-mode
    /// stack. Give order is waveform -> subtitle track -> global canvas, so the
    /// two surfaces the owner called out (자막세그먼트 / 글로벌캔버스) are the
    /// last to lose height.
    static let minimumWaveformHeight: CGFloat = 54
    static let minimumSubtitleTrackHeight: CGFloat = 44
    static let minimumGlobalCanvasHeight: CGFloat = 24

    struct Heights: Equatable, Sendable {
        /// Ruler + waveform + NLE clip strip. One lane, exactly as normal mode
        /// sizes it (`EditorPadLandscapeLayout.waveformHeight`).
        let waveformHeight: CGFloat
        /// The subtitle-segment track.
        let subtitleTrackHeight: CGFloat
        let trackToGlobalCanvasSpacing: CGFloat
        let globalCanvasHeight: CGFloat

        /// Height of the `SubtitleSegmentsPanelView` sub-frame in edit mode.
        var subtitleSegmentsHeight: CGFloat {
            subtitleTrackHeight + trackToGlobalCanvasSpacing + globalCanvasHeight
        }

        /// Height of the whole `timelineStack` frame slot.
        var totalHeight: CGFloat {
            waveformHeight + subtitleSegmentsHeight
        }

        /// Fraction of the stack the waveform lane occupies. Replaces the old
        /// flat `landscapeEditingWaveformHeightFraction` (0.38) so the rendered
        /// split and the frame math cannot drift.
        var waveformFraction: CGFloat {
            waveformHeight / max(1, totalHeight)
        }
    }

    /// Resolves the four surface heights.
    ///
    /// - Parameters:
    ///   - normalModeWaveformHeight: `EditorPadLandscapeLayout.waveformHeight`
    ///     for the same canvas.
    ///   - normalModeSegmentsPanelHeight: `EditorPadLandscapeLayout.segmentsHeight`
    ///     for the same canvas — the panel height normal mode feeds to
    ///     `SubtitleSegmentsPanelLayoutMetrics.resolve`.
    ///   - segmentBlockHeight: `EditorTextScaleMetrics.timelineSegmentBlockHeight`
    ///     for the live interface settings, so a text-size change moves both
    ///     modes together.
    ///   - availableFrameHeight: keyboard-safe edit-mode frame height
    ///     (`keyboardTopY - frameTopY`).
    static func heights(
        normalModeWaveformHeight: CGFloat,
        normalModeSegmentsPanelHeight: CGFloat,
        segmentBlockHeight: CGFloat,
        availableFrameHeight: CGFloat
    ) -> Heights {
        // Same call, same arguments normal mode makes. The trackpad share it
        // returns is discarded: edit mode owns the touch widget as a sibling
        // frame slot, so that height goes back to the frame layout instead.
        let normalMetrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: max(1, normalModeSegmentsPanelHeight),
            trackHeightOverride: segmentBlockHeight + 6
        )

        var waveform = max(1, normalModeWaveformHeight)
        var track = normalMetrics.trackHeight
        let spacing = normalMetrics.trackToGlobalCanvasSpacing
        var global = normalMetrics.globalCanvasHeight

        let budget = max(1, availableFrameHeight - minimumTouchWidgetHeight)
        var deficit = (waveform + track + spacing + global) - budget
        if deficit > 0 {
            let waveformGive = min(deficit, max(0, waveform - minimumWaveformHeight))
            waveform -= waveformGive
            deficit -= waveformGive
        }
        if deficit > 0 {
            let trackGive = min(deficit, max(0, track - minimumSubtitleTrackHeight))
            track -= trackGive
            deficit -= trackGive
        }
        if deficit > 0 {
            let globalGive = min(deficit, max(0, global - minimumGlobalCanvasHeight))
            global -= globalGive
            deficit -= globalGive
        }
        if deficit > 0 {
            // Nothing left to give: shrink the waveform below its floor rather
            // than overflow the frame.
            waveform = max(1, waveform - deficit)
        }

        return Heights(
            waveformHeight: waveform,
            subtitleTrackHeight: track,
            trackToGlobalCanvasSpacing: spacing,
            globalCanvasHeight: global
        )
    }

    /// Spec 6 vertical: the "ㄴ" handle drags the whole cluster (ruler, clip
    /// segments, subtitle segments, global canvas AND the video player, whose
    /// bottom is anchored to the stack bottom) so minimising it grows the touch
    /// widget. This clamps that drag.
    static func clampedTimelineStackBottomY(
        _ value: CGFloat,
        frameTopY: CGFloat,
        keyboardTopY: CGFloat
    ) -> CGFloat {
        let minimumStackHeight = minimumWaveformHeight
            + minimumSubtitleTrackHeight
            + minimumGlobalCanvasHeight
        let maximumBottomY = max(
            frameTopY + 1,
            keyboardTopY - minimumTouchWidgetHeight
        )
        let minimumBottomY = min(maximumBottomY, frameTopY + minimumStackHeight)
        return min(max(value, minimumBottomY), maximumBottomY)
    }

    /// Spec 7 / spec 6 horizontal: the video is left-anchored and spans the
    /// stack height, so a letterbox-free width is fully determined by that
    /// height and the source aspect (16:9 while unloaded). This is also the
    /// **upper bound** on the "ㄴ" handle's horizontal drag — "비디오의 가로폭
    /// 이상 늘릴 수 없음" — because any wider stage would letterbox.
    ///
    /// Returned in the centred percent space the edit-mode frames use
    /// (-50 = container leading edge, +50 = trailing edge).
    static func aspectMatchedVideoTrailingEdgePercent(
        timelineStackHeight: CGFloat,
        containerWidth: CGFloat,
        aspectRatio: CGFloat
    ) -> CGFloat {
        guard containerWidth > 1,
              aspectRatio.isFinite,
              aspectRatio > 0,
              timelineStackHeight > 0 else {
            return -50
        }
        let width = timelineStackHeight * aspectRatio
        return -50 + (width / containerWidth) * 100
    }
}
