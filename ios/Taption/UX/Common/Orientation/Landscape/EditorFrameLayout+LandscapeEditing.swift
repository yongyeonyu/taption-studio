import CoreGraphics

extension EditorFrameLayout {
    nonisolated static let landscapeEditingKeyboardAccessoryHeight: CGFloat = 80
    nonisolated static let landscapeEditingControlRailWidth: CGFloat = 10
    nonisolated static let landscapeEditingDefaultVideoStartX: CGFloat = 22
    nonisolated static let landscapeEditingMinimumVideoStartX: CGFloat = 10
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
    // Mirrors the waveform fraction inside `landscapeEditingWaveformHeight`
    // (height ≈ stackHeight * 0.38) so the derived line below lands on the
    // waveform's bottom edge for the common (unclamped) case.
    nonisolated static let landscapeEditingWaveformHeightFraction: CGFloat = 0.38
    // Height (percent) of the zoom toolbar row that caps the control column.
    nonisolated static let landscapeEditingZoomWidgetHeight: CGFloat = 10

    /// The waveform-bottom / global-segment-strip-top line, measured up from the
    /// keyboard top. ui356-C1 anchors the video widget's bottom here and
    /// ui356-C2 raises the control column's top to the same line.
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
        return make(
            containerSize: containerSize,
            frameTopY: topReservedHeight,
            keyboardTopY: keyboardTopY,
            percentRects: landscapeEditingPercentRects(forVideoStartX: resolvedVideoStartX),
            orderedKinds: landscapeEditingOrder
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
            .timelineStack: EditorFramePercentRect(minX: -50, maxX: controlMinX, minY: 30, maxY: 80),
            .subtitleEditor: EditorFramePercentRect(minX: -50, maxX: controlMinX, minY: 80, maxY: 100),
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
