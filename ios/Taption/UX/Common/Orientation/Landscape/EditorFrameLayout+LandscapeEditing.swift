import CoreGraphics

extension EditorFrameLayout {
    nonisolated static let landscapeEditingKeyboardAccessoryHeight: CGFloat = 80
    /// Gap between the bottom of the edit-mode frames (the touch widget) and the
    /// top of the software keyboard.
    ///
    /// Owner, asked twice (2026-07-29, again on 668): "편집모드에서 키보드 위
    /// 마진 없애라" — the touch widget extends all the way down to the keyboard,
    /// no empty band between them. So this is ZERO, and `touchpad.maxY` is
    /// exactly `containerSize.height - keyboardHeight`.
    ///
    /// It previously reserved six points because the UIKit keyboard-frame edge
    /// and XCUI's visible-keyboard edge differ by the rounded landscape safe
    /// strip, so a control could measure as overlapping on one surface. The
    /// touch widget is a plain surface with no controls on its bottom edge —
    /// the transport sits at `landscapeEditingMainPlaybackMaxY` (18%) — so the
    /// band bought nothing but the gap the owner is pointing at. Kept as a named
    /// constant rather than deleted so the frame maker and
    /// `EditorCanvasView.availableFrameHeight` still subtract the SAME value;
    /// two independent zeros are how a margin comes back.
    nonisolated static let landscapeEditingKeyboardSafetyInset: CGFloat = 0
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

    /// Spec 7 source of truth. When the normal-mode heights are known, the
    /// waveform lane takes exactly the normal-mode lane height (scaled only if
    /// the rendered stack ended up shorter than the resolved one, e.g. mid
    /// keyboard animation) instead of a flat 0.38 fraction.
    nonisolated static func landscapeEditingWaveformHeight(
        forTimelineStackHeight timelineStackHeight: CGFloat,
        heights: LandscapeEditingTimelineStackHeightPolicy.Heights?
    ) -> CGFloat {
        guard let heights else {
            return landscapeEditingWaveformHeight(forTimelineStackHeight: timelineStackHeight)
        }
        let scaled = timelineStackHeight * heights.waveformFraction
        return min(
            max(1, scaled),
            max(1, timelineStackHeight - LandscapeEditingTimelineStackHeightPolicy.minimumSubtitleTrackHeight)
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

    // Owner 2026-07-29 spec 1: the edit-mode subtitle editor panel is gone. A
    // view-only three-line overlay on the touch widget replaces it, so the frame
    // layout no longer reserves a `.subtitleEditor` slot at all.
    nonisolated static let landscapeEditingOrder: [EditorFrameKind] = [
        .touchpad,
        .timelineStack,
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
        timelineStackBottomY: CGFloat? = nil,
        sourceAspectRatio: CGFloat? = nil,
        timelineStackHeights: LandscapeEditingTimelineStackHeightPolicy.Heights? = nil,
        controlColumnOnLeading: Bool = false
    ) -> EditorFrameLayout? {
        // Owner 668: the same threshold `EditorUIMode.resolve` uses, so the
        // keyboard-editing MODE and the frames it renders can never disagree
        // about whether a keyboard is on screen. When it is not, this returns
        // nil, the normal layout takes over, and there is no edit-mode touch
        // widget left to leave a gap above anything.
        guard keyboardHeight > EditorKeyboardLayoutPolicy.presentedSoftwareKeyboardMinimumHeight,
              containerSize.width > 1,
              containerSize.height > topReservedHeight else {
            return nil
        }

        let keyboardTopY = max(
            topReservedHeight + 1,
            containerSize.height - keyboardHeight - landscapeEditingKeyboardSafetyInset
        )
        let frameHeight = max(1, keyboardTopY - topReservedHeight)

        // Spec 7: the stack is sized in POINTS from the normal-mode surfaces and
        // only then expressed as the percent the frame maker consumes. Spec 6
        // vertical: a "ㄴ" drag overrides that bottom, moving ruler / clip /
        // subtitle segments / global canvas / video together.
        let defaultStackHeight = timelineStackHeights.map { min($0.totalHeight, frameHeight) }
            ?? (landscapeEditingTimelineStackHeightPercent / 100) * frameHeight
        let resolvedStackBottomY = timelineStackBottomY.map {
            LandscapeEditingTimelineStackHeightPolicy.clampedTimelineStackBottomY(
                $0,
                frameTopY: topReservedHeight,
                keyboardTopY: keyboardTopY
            )
        } ?? (topReservedHeight + defaultStackHeight)
        let resolvedStackHeight = max(1, resolvedStackBottomY - topReservedHeight)
        // Keep the legacy percent EXACT when neither override is present, so the
        // pre-spec-7 fallback contract stays bit-identical instead of drifting
        // by a float epsilon through the point round-trip.
        let timelineBottomPercent = (timelineStackHeights == nil && timelineStackBottomY == nil)
            ? landscapeEditingTimelineBottomY
            : max(0, min(100, 100 - (resolvedStackHeight / frameHeight) * 100))

        // Spec 6 horizontal ceiling / owner "무레터박스": the widest the stage may
        // ever be is the letterbox-free width for the resolved stack height.
        let aspectRatio = EditorWidgetLayoutBuilder.resolvedPadLandscapeVideoAspectRatio(
            sourceAspectRatio
        )
        let aspectMatchedVideoStartX = LandscapeEditingTimelineStackHeightPolicy
            .aspectMatchedVideoTrailingEdgePercent(
                timelineStackHeight: resolvedStackHeight,
                containerWidth: containerSize.width,
                aspectRatio: aspectRatio
            )
        let maximumVideoStartX = resolvedLandscapeEditingMaximumVideoStartX(
            aspectMatchedVideoStartX: aspectMatchedVideoStartX,
            containerWidth: containerSize.width
        )
        let resolvedVideoStartX = clampedLandscapeEditingVideoStartX(
            videoStartX ?? aspectMatchedVideoStartX,
            maximumVideoStartX: maximumVideoStartX
        )
        let base = make(
            containerSize: containerSize,
            frameTopY: topReservedHeight,
            keyboardTopY: keyboardTopY,
            percentRects: landscapeEditingPercentRects(
                forVideoStartX: resolvedVideoStartX,
                timelineBottomY: timelineBottomPercent,
                controlColumnOnLeading: controlColumnOnLeading
            ),
            orderedKinds: landscapeEditingOrder
        )
        return anchoringVideoAndControlColumnToTimelineBottom(base)
    }

    /// Percent height of the timeline stack when no normal-mode heights are
    /// supplied. Retained as the pre-spec-7 fallback only.
    nonisolated static var landscapeEditingTimelineStackHeightPercent: CGFloat {
        100 - landscapeEditingTimelineBottomY
    }

    /// The software-keyboard edit-mode video stage uses the complete timeline
    /// stack as its vertical guide: the video content begins on the same top
    /// line as the ruler/waveform and ends on the same bottom line as the
    /// subtitle/global-canvas stack, so its height IS the stack height and a 16:9
    /// width can never letterbox. The zoom/special column stays below that same
    /// stack bottom.
    ///
    /// Owner 2026-07-29 spec 6: the video no longer has an independent bottom.
    /// Dragging the "ㄴ" handle vertically moves the stack bottom, and this pass
    /// carries the video with it — that is what "세그먼트 뭉치를 최소화 해서 터치
    /// 위젯 영역 늘리기" means geometrically.
    nonisolated static func anchoringVideoAndControlColumnToTimelineBottom(
        _ layout: EditorFrameLayout
    ) -> EditorFrameLayout {
        guard let timeline = layout.slot(for: .timelineStack) else { return layout }
        let timelineBottomY = timeline.frame.maxY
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
                        height: max(1, timelineBottomY - top)
                    )
                )
            case .zoomWidget:
                return EditorFrameSlot(
                    kind: slot.kind,
                    percentRect: slot.percentRect,
                    frame: CGRect(
                        x: slot.frame.minX,
                        y: timelineBottomY,
                        width: slot.frame.width,
                        height: zoomHeight
                    )
                )
            case .specialButtons:
                let top = timelineBottomY + zoomHeight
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
        forVideoStartX videoStartX: CGFloat,
        timelineBottomY: CGFloat = landscapeEditingTimelineBottomY,
        controlColumnOnLeading: Bool = false
    ) -> [EditorFrameKind: EditorFramePercentRect] {
        // The caller has already applied the spec-6 aspect ceiling. Re-applying
        // the legacy `landscapeEditingMaximumVideoStartX` (-20) constant here
        // would cut the letterbox-free 16:9 width back down and re-introduce the
        // black bars the owner asked to remove, so this pass only enforces the
        // structural bounds: never past the leading edge, and always leave the
        // control rail's width for the timeline stack.
        let videoStartX = min(
            max(videoStartX, landscapeEditingMinimumVideoStartX),
            50 - landscapeEditingControlRailWidth
        )
        // Spec 8: the zoom/special column follows the same
        // `trackpadToolColumnSide` flip normal mode uses, so the view-only
        // subtitle overlay can be pinned to the opposite side by construction.
        let controlMinX: CGFloat = controlColumnOnLeading
            ? -50
            : 50 - landscapeEditingControlRailWidth
        let controlMaxX: CGFloat = controlColumnOnLeading
            ? -50 + landscapeEditingControlRailWidth
            : 50
        // Spec 1 + 5: with the subtitle editor panel removed, nothing occupies
        // the leading rail below the video, so the touch widget owns the whole
        // width from the stack bottom down to the keyboard. Zoom/special
        // controls remain overlays on one of its edges.
        let touchpadMinX: CGFloat = -50
        let touchpadMaxX: CGFloat = 50
        let touchpadCenterX = (touchpadMinX + touchpadMaxX) / 2
        return [
            .touchpad: EditorFramePercentRect(
                minX: touchpadMinX,
                maxX: touchpadMaxX,
                minY: 0,
                maxY: timelineBottomY
            ),
            .timelineStack: EditorFramePercentRect(
                minX: videoStartX,
                maxX: 50,
                minY: timelineBottomY,
                maxY: landscapeEditingTimelineTopY
            ),
            .mainPlayback: EditorFramePercentRect(
                minX: touchpadCenterX - landscapeEditingMainPlaybackHalfWidth,
                maxX: touchpadCenterX + landscapeEditingMainPlaybackHalfWidth,
                minY: 0,
                maxY: landscapeEditingMainPlaybackMaxY
            ),
            // Left-anchored player spanning exactly the timeline-stack height.
            // The mirrored bottom-right ㄴ handle moves this trailing edge, but
            // never past the letterbox-free width for that height.
            .videoPlayer: EditorFramePercentRect(
                minX: -50,
                maxX: videoStartX,
                minY: timelineBottomY,
                maxY: 100
            ),
            .specialButtons: EditorFramePercentRect(
                minX: controlMinX,
                maxX: controlMaxX,
                minY: 0,
                maxY: timelineBottomY - landscapeEditingZoomWidgetHeight
            ),
            .zoomWidget: EditorFramePercentRect(
                minX: controlMinX,
                maxX: controlMaxX,
                minY: timelineBottomY - landscapeEditingZoomWidgetHeight,
                maxY: timelineBottomY
            )
        ]
    }

    /// Sizes the left-anchored edit-mode video panel so the loaded source fills
    /// the stage without a black letterbox or crop. Software-keyboard edit mode
    /// hides the video top menu, so the complete panel height participates in
    /// the source-aspect width.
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
        let timelineBottomY = keyboardTopY
            - (landscapeEditingTimelineBottomY / 100) * frameHeight
        let panelHeight = max(1, timelineBottomY - frameTopY)
        let panelWidth = panelHeight * sourceAspectRatio
        let trailingEdgeX = -50 + (panelWidth / containerSize.width) * 100
        return clampedLandscapeEditingVideoStartX(trailingEdgeX)
    }

    nonisolated static func clampedLandscapeEditingVideoStartX(_ value: CGFloat) -> CGFloat {
        clampedLandscapeEditingVideoStartX(
            value,
            maximumVideoStartX: landscapeEditingMaximumVideoStartX
        )
    }

    nonisolated static func clampedLandscapeEditingVideoStartX(
        _ value: CGFloat,
        maximumVideoStartX: CGFloat
    ) -> CGFloat {
        let upperBound = max(landscapeEditingMinimumVideoStartX, maximumVideoStartX)
        return min(max(value, landscapeEditingMinimumVideoStartX), upperBound)
    }

    /// Spec 6: "좌우로 가능한데 비디오의 가로폭 이상 늘릴 수 없음".
    ///
    /// The stage may grow up to the letterbox-free width for the current stack
    /// height, and no further. A second floor keeps the centred transport from
    /// being squeezed out on narrow landscape canvases: the touch widget spans
    /// the whole width now, so this only binds on genuinely tiny canvases.
    nonisolated static func resolvedLandscapeEditingMaximumVideoStartX(
        aspectMatchedVideoStartX: CGFloat,
        containerWidth: CGFloat
    ) -> CGFloat {
        guard containerWidth > 1 else { return landscapeEditingMaximumVideoStartX }
        let transportReservedPercent =
            (landscapeEditingMainPlaybackReservedWidth / containerWidth) * 100
        let transportCeiling = 50 - transportReservedPercent
        return min(aspectMatchedVideoStartX, max(landscapeEditingMinimumVideoStartX, transportCeiling))
    }

    /// Mirrors `landscapeEditingMainPlaybackFrameView`'s reserved transport
    /// width (9 buttons at the 0.7 scale). Kept here so the width ceiling and
    /// the rendered transport cannot disagree.
    nonisolated static let landscapeEditingMainPlaybackReservedWidth: CGFloat = 646 * 0.7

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
