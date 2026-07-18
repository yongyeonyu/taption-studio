import CoreGraphics

extension EditorFrameLayout {
    nonisolated static let landscapeEditingKeyboardAccessoryHeight: CGFloat = 80
    nonisolated static let landscapeEditingControlRailWidth: CGFloat = 10
    nonisolated static let landscapeEditingDefaultVideoStartX: CGFloat = 22
    // Owner ui360: the edit-mode player starts at its maximum supported width.
    // The bottom-left handle may move this boundary only to the right (shrink)
    // and may restore it only as far left as the default. Allowing values below
    // the default made the player expand into the timeline instead of behaving
    // as a right-anchored resizable widget.
    nonisolated static let landscapeEditingMinimumVideoStartX: CGFloat =
        landscapeEditingDefaultVideoStartX
    nonisolated static let landscapeEditingMaximumVideoStartX: CGFloat = 44
    // ui356-C3: widened from 18 so the reserved eight-button transport
    // (`transportReservedWidth` = 574 * 0.7 ≈ 402pt) always fits without the
    // `min(reserved, proxy.width)` truncation on smaller landscape widths. The
    // slot stays centered on the touchpad midline and its right edge stays left
    // of `controlMinX`, so widening it never moves the transport nor overlaps
    // the control rail — it only guarantees enough room for the full width.
    nonisolated static let landscapeEditingMainPlaybackHalfWidth: CGFloat = 24
    nonisolated static let landscapeEditingMainPlaybackMaxY: CGFloat = 18

    // The timeline band (waveform + global segment strip) occupies 30…80 in the
    // percent-up space; the subtitle-editor list sits above it (80…100).
    nonisolated static let landscapeEditingTimelineTopY: CGFloat = 80
    nonisolated static let landscapeEditingTimelineBottomY: CGFloat = 30
    // Fraction of the timeline-stack height the waveform sub-panel takes before
    // the point-based clamps below. This is the SINGLE source of truth shared by
    // the rendered timeline stack (`landscapeEditingWaveformHeight`) and the
    // ui357-C re-anchoring pass, so the derived video-widget bottom can never
    // drift from the child waveform's real rendered bottom.
    nonisolated static let landscapeEditingWaveformHeightFraction: CGFloat = 0.38
    // Point clamps that the flat percentage cannot express: the waveform never
    // renders shorter than 54pt and the global-segment strip below it never
    // renders shorter than 72pt. These are why ui357-C derives the anchor from
    // the real timeline-stack pixel frame instead of a copied 0.38 fraction.
    nonisolated static let landscapeEditingWaveformMinimumHeight: CGFloat = 54
    nonisolated static let landscapeEditingGlobalSegmentMinimumHeight: CGFloat = 72
    // Height (percent) of the zoom toolbar row that caps the control column.
    nonisolated static let landscapeEditingZoomWidgetHeight: CGFloat = 10

    /// Canonical rendered waveform sub-panel height for a given timeline-stack
    /// pixel height. Owns the 54pt floor / 72pt global-segment ceiling clamps.
    /// The landscape-editing timeline stack view and the frame re-anchoring pass
    /// both call this, so `timelineFrame.minY + landscapeEditingWaveformHeight(...)`
    /// is the one true waveform-bottom / global-segment-strip-top line.
    nonisolated static func landscapeEditingWaveformHeight(
        forTimelineStackHeight timelineStackHeight: CGFloat
    ) -> CGFloat {
        min(
            max(landscapeEditingWaveformMinimumHeight,
                timelineStackHeight * landscapeEditingWaveformHeightFraction),
            max(1, timelineStackHeight - landscapeEditingGlobalSegmentMinimumHeight)
        )
    }

    /// The upper ruler/waveform reaches the video-player edge, while the lower
    /// subtitle-segment/global-canvas surface stops at the leading edge of the
    /// trailing zoom/special-control rail.
    nonisolated static func landscapeEditingLowerSurfaceWidth(
        timelineWidth: CGFloat,
        trailingControlWidth: CGFloat
    ) -> CGFloat {
        max(1, timelineWidth - max(0, trailingControlWidth))
    }

    /// The percent-space approximation of the waveform-bottom line, retained only
    /// to seed the initial `videoPlayer`/`specialButtons`/`zoomWidget` percent
    /// rects. The final frames are re-anchored in `landscapeEditing(...)` to the
    /// exact pixel line above, so this approximation never reaches the rendered
    /// video-widget bottom.
    nonisolated static var landscapeEditingSegmentStripTopY: CGFloat {
        landscapeEditingTimelineTopY
            - landscapeEditingWaveformHeightFraction
                * (landscapeEditingTimelineTopY - landscapeEditingTimelineBottomY)
    }

    nonisolated static let landscapeEditingOrder: [EditorFrameKind] = [
        .touchpad,
        .timelineStack,
        .subtitleEditor,
        .mainPlayback,
        .videoPlayer,
        .specialButtons,
        .zoomWidget
    ]

    nonisolated static let landscapeEditingPercentRects: [EditorFrameKind: EditorFramePercentRect] =
        landscapeEditingPercentRects(forVideoStartX: landscapeEditingDefaultVideoStartX)

    nonisolated static func landscapeEditing(
        containerSize: CGSize,
        topReservedHeight: CGFloat,
        keyboardHeight: CGFloat,
        videoStartX: CGFloat? = nil
    ) -> EditorFrameLayout? {
        guard keyboardHeight > 80,
              containerSize.width > 1,
              containerSize.height > topReservedHeight else {
            return nil
        }

        let keyboardTopY = max(topReservedHeight + 1, containerSize.height - keyboardHeight)
        let resolvedVideoStartX = clampedLandscapeEditingVideoStartX(
            videoStartX ?? landscapeEditingDefaultVideoStartX
        )
        let base = make(
            containerSize: containerSize,
            frameTopY: topReservedHeight,
            keyboardTopY: keyboardTopY,
            percentRects: landscapeEditingPercentRects(forVideoStartX: resolvedVideoStartX),
            orderedKinds: landscapeEditingOrder
        )
        return anchoringVideoAndControlColumnToRenderedWaveformBottom(base)
    }

    /// ui357-C: re-anchor the video widget bottom and the control-column top to
    /// the timeline stack's REAL rendered waveform bottom
    /// (`timelineStack.top + landscapeEditingWaveformHeight(stackHeight)`) instead
    /// of the flat 0.38 percent line, which ignored the 54/72pt clamps and left
    /// the video widget ending well above the child waveform. The video top and
    /// all X extents are untouched, so overlap invariants and the centered
    /// eight-button transport are preserved; the zoom row stays the column cap.
    nonisolated static func anchoringVideoAndControlColumnToRenderedWaveformBottom(
        _ layout: EditorFrameLayout
    ) -> EditorFrameLayout {
        guard let timeline = layout.slot(for: .timelineStack) else { return layout }
        let waveformBottomY = timeline.frame.minY
            + landscapeEditingWaveformHeight(forTimelineStackHeight: timeline.frame.height)
        let zoomHeight = max(1, (landscapeEditingZoomWidgetHeight / 100) * layout.frameHeight)
        let keyboardTopY = layout.keyboardTopY
        let adjustedSlots = layout.slots.map { slot -> EditorFrameSlot in
            switch slot.kind {
            case .videoPlayer:
                let top = slot.frame.minY
                return EditorFrameSlot(
                    kind: slot.kind,
                    percentRect: slot.percentRect,
                    frame: CGRect(
                        x: slot.frame.minX,
                        y: top,
                        width: slot.frame.width,
                        height: max(1, waveformBottomY - top)
                    )
                )
            case .zoomWidget:
                return EditorFrameSlot(
                    kind: slot.kind,
                    percentRect: slot.percentRect,
                    frame: CGRect(
                        x: slot.frame.minX,
                        y: waveformBottomY,
                        width: slot.frame.width,
                        height: zoomHeight
                    )
                )
            case .specialButtons:
                let top = waveformBottomY + zoomHeight
                return EditorFrameSlot(
                    kind: slot.kind,
                    percentRect: slot.percentRect,
                    frame: CGRect(
                        x: slot.frame.minX,
                        y: top,
                        width: slot.frame.width,
                        height: max(1, keyboardTopY - top)
                    )
                )
            default:
                return slot
            }
        }
        return EditorFrameLayout(
            containerSize: layout.containerSize,
            frameTopY: layout.frameTopY,
            keyboardTopY: layout.keyboardTopY,
            slots: adjustedSlots
        )
    }

    nonisolated static func landscapeEditingPercentRects(
        forVideoStartX videoStartX: CGFloat
    ) -> [EditorFrameKind: EditorFramePercentRect] {
        let videoStartX = clampedLandscapeEditingVideoStartX(videoStartX)
        let controlMinX = videoStartX - landscapeEditingControlRailWidth
        let playbackWidth = landscapeEditingMainPlaybackHalfWidth * 2
        let touchpadMinX: CGFloat = -50
        let touchpadMaxX = controlMinX
        let touchpadMidX = (touchpadMinX + touchpadMaxX) / 2
        let playbackMinX = max(touchpadMinX, touchpadMidX - landscapeEditingMainPlaybackHalfWidth)
        let playbackMaxX = min(touchpadMaxX, playbackMinX + playbackWidth)
        return [
            .touchpad: EditorFramePercentRect(minX: touchpadMinX, maxX: touchpadMaxX, minY: 0, maxY: 30),
            // Owner ui360: the subtitle editor plus the ruler/waveform band
            // reaches the player's left edge. The trailing control rail only
            // reserves the lower subtitle-segment/global-canvas surface; it
            // must not leave a blank strip beside these upper surfaces.
            .timelineStack: EditorFramePercentRect(minX: -50, maxX: videoStartX, minY: 30, maxY: 80),
            .subtitleEditor: EditorFramePercentRect(minX: -50, maxX: videoStartX, minY: 80, maxY: 100),
            .mainPlayback: EditorFramePercentRect(
                minX: playbackMinX,
                maxX: playbackMaxX,
                minY: 0,
                maxY: landscapeEditingMainPlaybackMaxY
            ),
            // ui356-C1: anchor the video widget's bottom to the waveform-bottom
            // line (default = maximum height above it) instead of stretching
            // down to the keyboard top. The bottom-left `ㄴ` resize handle reads
            // this slot's bottom-left corner, so it re-anchors here automatically
            // and still reduces the widget (width → aspect-fit height) on drag.
            .videoPlayer: EditorFramePercentRect(
                minX: videoStartX,
                maxX: 50,
                minY: landscapeEditingSegmentStripTopY,
                maxY: 100
            ),
            // ui356-C2: raise the control column's top to the global-segment-
            // strip-top line (== waveform bottom), keeping the zoom toolbar row
            // as the cap and the special buttons filling beneath it.
            .specialButtons: EditorFramePercentRect(
                minX: controlMinX,
                maxX: videoStartX,
                minY: 0,
                maxY: landscapeEditingSegmentStripTopY - landscapeEditingZoomWidgetHeight
            ),
            .zoomWidget: EditorFramePercentRect(
                minX: controlMinX,
                maxX: videoStartX,
                minY: landscapeEditingSegmentStripTopY - landscapeEditingZoomWidgetHeight,
                maxY: landscapeEditingSegmentStripTopY
            )
        ]
    }

    nonisolated static func clampedLandscapeEditingVideoStartX(_ value: CGFloat) -> CGFloat {
        min(
            max(value, landscapeEditingMinimumVideoStartX),
            landscapeEditingMaximumVideoStartX
        )
    }

    nonisolated static func landscapeEditingVideoStartX(
        from layout: EditorPadLandscapeLayout
    ) -> CGFloat {
        let currentVideoPlayerMinX = layout.topHorizontalInset + layout.subtitleWidth + layout.splitHandleReservedWidth
        let defaultVideoPlayerMinX = defaultPadLandscapeVideoPlayerMinX(for: layout)
        let deltaPercent = ((currentVideoPlayerMinX - defaultVideoPlayerMinX) / max(1, layout.canvasSize.width)) * 100
        return clampedLandscapeEditingVideoStartX(landscapeEditingDefaultVideoStartX + deltaPercent)
    }

    nonisolated static func padLandscapePreference(
        forLandscapeEditingVideoStartX videoStartX: CGFloat,
        layout: EditorPadLandscapeLayout
    ) -> EditorWidgetLayoutPreference {
        let clampedVideoStartX = clampedLandscapeEditingVideoStartX(videoStartX)
        let deltaPercent = clampedVideoStartX - landscapeEditingDefaultVideoStartX
        let targetVideoPlayerMinX = defaultPadLandscapeVideoPlayerMinX(for: layout)
            + (deltaPercent / 100) * layout.canvasSize.width
        let targetSubtitleWidth = targetVideoPlayerMinX - layout.topHorizontalInset - layout.splitHandleReservedWidth
        let clampedSubtitleWidth = min(
            max(targetSubtitleWidth, layout.minSubtitleWidth),
            layout.maxSubtitleWidth
        )
        return EditorWidgetLayoutPreference(
            subtitleWidthFraction: Double(clampedSubtitleWidth / max(1, layout.topContentWidth)),
            topHeightFraction: layout.preference.topHeightFraction
        )
    }

    nonisolated static func landscapeEditingVisibleKeyboardHeight(
        from keyboardHeight: CGFloat
    ) -> CGFloat {
        #if targetEnvironment(simulator)
        guard keyboardHeight > 400 else {
            return keyboardHeight
        }
        return max(81, keyboardHeight - landscapeEditingKeyboardAccessoryHeight)
        #else
        return keyboardHeight
        #endif
    }

    private nonisolated static func defaultPadLandscapeVideoPlayerMinX(
        for layout: EditorPadLandscapeLayout
    ) -> CGFloat {
        let defaultSubtitleWidth = min(
            max(layout.topContentWidth * 0.60, layout.minSubtitleWidth),
            layout.maxSubtitleWidth
        )
        return layout.topHorizontalInset + defaultSubtitleWidth + layout.splitHandleReservedWidth
    }
}
