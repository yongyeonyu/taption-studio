import CoreGraphics

extension EditorFrameLayout {
    nonisolated static let landscapeEditingKeyboardAccessoryHeight: CGFloat = 80
    // The UIKit keyboard notification edge and XCUI's visible keyboard edge
    // differ by the rounded 5pt landscape safe strip on current iPadOS. Keep
    // every edit-mode frame six points above the visible keyboard so controls
    // never render underneath it on either coordinate surface.
    nonisolated static let landscapeEditingKeyboardSafetyInset: CGFloat = 6
    nonisolated static let landscapeEditingControlRailWidth: CGFloat = 10
    // Owner 2026-07-18: in software-keyboard edit mode the video/subtitle
    // editor rail is left-anchored. This historical `videoStartX` value now
    // denotes that rail's TRAILING edge in centered percentage coordinates.
    nonisolated static let landscapeEditingDefaultVideoStartX: CGFloat = -26
    nonisolated static let landscapeEditingMinimumVideoStartX: CGFloat = -45
    // The mirrored bottom-right handle may widen the left rail only until it
    // reaches the centered playback widget's reserved leading boundary.
    nonisolated static let landscapeEditingMaximumVideoStartX: CGFloat = -20
    // ui356-C3: widened from 18 so the reserved eight-button transport
    // (`transportReservedWidth` = 574 * 0.7 ≈ 402pt) always fits without the
    // `min(reserved, proxy.width)` truncation on smaller landscape widths. The
    // slot stays centered on the touchpad midline and its right edge stays left
    // of `controlMinX`, so widening it never moves the transport nor overlaps
    // the control rail — it only guarantees enough room for the full width.
    nonisolated static let landscapeEditingMainPlaybackHalfWidth: CGFloat = 20
    nonisolated static let landscapeEditingMainPlaybackMaxY: CGFloat = 18
    nonisolated static let landscapeEditingVideoCompactWidthThreshold: CGFloat = 520
    nonisolated static let landscapeEditingMinimumVideoHeight: CGFloat = 44
    nonisolated static let landscapeEditingMinimumSubtitleEditorHeight: CGFloat = 96

    // With the redundant edit-mode top band removed, the timeline starts at
    // the safe-area content top. Its global-canvas bottom leaves the remaining
    // keyboard-safe area for transport/touch controls.
    nonisolated static let landscapeEditingTimelineTopY: CGFloat = 100
    nonisolated static let landscapeEditingTimelineBottomY: CGFloat = 42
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
        videoStartX: CGFloat? = nil,
        videoBottomY: CGFloat? = nil,
        sourceAspectRatio: CGFloat? = nil
    ) -> EditorFrameLayout? {
        guard keyboardHeight > 80,
              containerSize.width > 1,
              containerSize.height > topReservedHeight else {
            return nil
        }

        let keyboardTopY = max(
            topReservedHeight + 1,
            containerSize.height - keyboardHeight - landscapeEditingKeyboardSafetyInset
        )
        let resolvedVideoStartX: CGFloat
        if let videoStartX {
            resolvedVideoStartX = clampedLandscapeEditingVideoStartX(videoStartX)
        } else if let sourceAspectRatio {
            resolvedVideoStartX = landscapeEditingAspectMatchedVideoStartX(
                containerSize: containerSize,
                frameTopY: topReservedHeight,
                keyboardTopY: keyboardTopY,
                sourceAspectRatio: sourceAspectRatio
            )
        } else {
            resolvedVideoStartX = landscapeEditingDefaultVideoStartX
        }
        let base = make(
            containerSize: containerSize,
            frameTopY: topReservedHeight,
            keyboardTopY: keyboardTopY,
            percentRects: landscapeEditingPercentRects(forVideoStartX: resolvedVideoStartX),
            orderedKinds: landscapeEditingOrder
        )
        return anchoringVideoAndControlColumnToRenderedWaveformBottom(
            base,
            videoBottomY: videoBottomY
        )
    }

    /// Re-anchor the left video widget bottom to the rendered waveform bottom,
    /// begin the left subtitle editor directly below it, then place the right
    /// zoom/special column below the complete global-segment strip.
    nonisolated static func anchoringVideoAndControlColumnToRenderedWaveformBottom(
        _ layout: EditorFrameLayout,
        videoBottomY: CGFloat? = nil
    ) -> EditorFrameLayout {
        guard let timeline = layout.slot(for: .timelineStack) else { return layout }
        let waveformBottomY = timeline.frame.minY
            + landscapeEditingWaveformHeight(forTimelineStackHeight: timeline.frame.height)
        let resolvedVideoBottomY = clampedLandscapeEditingVideoBottomY(
            videoBottomY ?? waveformBottomY,
            frameTopY: layout.frameTopY,
            keyboardTopY: layout.keyboardTopY
        )
        let globalSegmentBottomY = timeline.frame.maxY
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
                        height: max(1, resolvedVideoBottomY - top)
                    )
                )
            case .subtitleEditor:
                return EditorFrameSlot(
                    kind: slot.kind,
                    percentRect: slot.percentRect,
                    frame: CGRect(
                        x: slot.frame.minX,
                        y: resolvedVideoBottomY,
                        width: slot.frame.width,
                        height: max(1, keyboardTopY - resolvedVideoBottomY)
                    )
                )
            case .zoomWidget:
                return EditorFrameSlot(
                    kind: slot.kind,
                    percentRect: slot.percentRect,
                    frame: CGRect(
                        x: slot.frame.minX,
                        y: globalSegmentBottomY,
                        width: slot.frame.width,
                        height: zoomHeight
                    )
                )
            case .specialButtons:
                let top = globalSegmentBottomY + zoomHeight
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
        let controlMinX: CGFloat = 50 - landscapeEditingControlRailWidth
        let touchpadMinX = videoStartX
        let touchpadMaxX = controlMinX
        return [
            // The touchpad reaches the global-segment bottom. This removes the
            // dead strip above it while the centered transport remains an
            // independent overlay in its reserved slot.
            .touchpad: EditorFramePercentRect(
                minX: touchpadMinX,
                maxX: touchpadMaxX,
                minY: 0,
                maxY: landscapeEditingTimelineBottomY
            ),
            .timelineStack: EditorFramePercentRect(
                minX: videoStartX,
                maxX: 50,
                minY: landscapeEditingTimelineBottomY,
                maxY: landscapeEditingTimelineTopY
            ),
            .subtitleEditor: EditorFramePercentRect(
                minX: -50,
                maxX: videoStartX,
                minY: 0,
                maxY: landscapeEditingSegmentStripTopY
            ),
            .mainPlayback: EditorFramePercentRect(
                minX: -landscapeEditingMainPlaybackHalfWidth,
                maxX: landscapeEditingMainPlaybackHalfWidth,
                minY: 0,
                maxY: landscapeEditingMainPlaybackMaxY
            ),
            // Left-anchored 16:9 player. The mirrored bottom-right ㄴ handle
            // changes this trailing edge and the subtitle editor width together.
            .videoPlayer: EditorFramePercentRect(
                minX: -50,
                maxX: videoStartX,
                minY: landscapeEditingSegmentStripTopY,
                maxY: 100
            ),
            // The complete zoom/special column begins below the global segment
            // strip. It no longer overlays either the waveform or segment rail.
            .specialButtons: EditorFramePercentRect(
                minX: controlMinX,
                maxX: 50,
                minY: 0,
                maxY: landscapeEditingTimelineBottomY - landscapeEditingZoomWidgetHeight
            ),
            .zoomWidget: EditorFramePercentRect(
                minX: controlMinX,
                maxX: 50,
                minY: landscapeEditingTimelineBottomY - landscapeEditingZoomWidgetHeight,
                maxY: landscapeEditingTimelineBottomY
            )
        ]
    }

    /// Sizes the left-anchored edit-mode video panel so the loaded source fills
    /// the stage without a black letterbox or crop. The panel includes its menu
    /// rail, so only the display height below that rail participates in the
    /// source-aspect width.
    nonisolated static func landscapeEditingAspectMatchedVideoStartX(
        containerSize: CGSize,
        frameTopY: CGFloat,
        keyboardTopY: CGFloat,
        sourceAspectRatio: CGFloat
    ) -> CGFloat {
        guard containerSize.width.isFinite,
              containerSize.width > 1,
              sourceAspectRatio.isFinite,
              sourceAspectRatio > 0 else {
            return landscapeEditingDefaultVideoStartX
        }
        let frameHeight = max(1, keyboardTopY - frameTopY)
        let timelineTopY = keyboardTopY
            - (landscapeEditingTimelineTopY / 100) * frameHeight
        let timelineHeight = (
            (landscapeEditingTimelineTopY - landscapeEditingTimelineBottomY) / 100
        ) * frameHeight
        let waveformBottomY = timelineTopY
            + landscapeEditingWaveformHeight(forTimelineStackHeight: timelineHeight)
        let panelHeight = max(1, waveformBottomY - frameTopY)
        let compactDisplayHeight = max(
            1,
            panelHeight - EditorTopChromePresentation.compactTopMenuBarHeight
        )
        let compactWidth = compactDisplayHeight * sourceAspectRatio
        let menuRailHeight = compactWidth < landscapeEditingVideoCompactWidthThreshold
            ? EditorTopChromePresentation.compactTopMenuBarHeight
            : EditorTopChromePresentation.topMenuBarHeight
        let displayHeight = max(1, panelHeight - menuRailHeight)
        let panelWidth = displayHeight * sourceAspectRatio
        let trailingEdgeX = -50 + (panelWidth / containerSize.width) * 100
        return clampedLandscapeEditingVideoStartX(trailingEdgeX)
    }

    nonisolated static func clampedLandscapeEditingVideoStartX(_ value: CGFloat) -> CGFloat {
        min(
            max(value, landscapeEditingMinimumVideoStartX),
            landscapeEditingMaximumVideoStartX
        )
    }

    nonisolated static func clampedLandscapeEditingVideoBottomY(
        _ value: CGFloat,
        frameTopY: CGFloat,
        keyboardTopY: CGFloat
    ) -> CGFloat {
        let maximumBottomY = max(
            frameTopY + 1,
            keyboardTopY - landscapeEditingMinimumSubtitleEditorHeight
        )
        let minimumBottomY = min(
            maximumBottomY,
            frameTopY + landscapeEditingMinimumVideoHeight
        )
        return min(max(value, minimumBottomY), maximumBottomY)
    }

    nonisolated static func landscapeEditingVideoStartX(
        from layout: EditorPadLandscapeLayout
    ) -> CGFloat {
        landscapeEditingDefaultVideoStartX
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
