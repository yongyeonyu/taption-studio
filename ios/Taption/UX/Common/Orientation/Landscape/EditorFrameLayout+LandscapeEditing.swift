import CoreGraphics

extension EditorFrameLayout {
    nonisolated static let landscapeEditingKeyboardAccessoryHeight: CGFloat = 80
    nonisolated static let landscapeEditingControlRailWidth: CGFloat = 10
    nonisolated static let landscapeEditingDefaultVideoStartX: CGFloat = 22
    nonisolated static let landscapeEditingMinimumVideoStartX: CGFloat = 10
    nonisolated static let landscapeEditingMaximumVideoStartX: CGFloat = 44
    nonisolated static let landscapeEditingMainPlaybackHalfWidth: CGFloat = 18
    nonisolated static let landscapeEditingMainPlaybackMaxY: CGFloat = 18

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
            .videoPlayer: EditorFramePercentRect(
                minX: videoStartX,
                maxX: 50,
                minY: 0,
                maxY: 100
            ),
            .specialButtons: EditorFramePercentRect(
                minX: controlMinX,
                maxX: videoStartX,
                minY: 0,
                maxY: 70
            ),
            .zoomWidget: EditorFramePercentRect(
                minX: controlMinX,
                maxX: videoStartX,
                minY: 70,
                maxY: 80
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
