import CoreGraphics
import Foundation

nonisolated enum PlayheadVisualState: Sendable {
    case normal
    case selected
    case moving

    static let subtitleTrackRestingY = 8.0
    static let subtitleTrackMarkerDiameter = 14.0
    static let playheadHandleWidth = subtitleTrackMarkerDiameter * 0.8
    static let waveformHandleVisibleWidthScale = 0.90
    static let waveformHandleVisibleHeightScale = 0.81
    static let waveformSliceGripCenterYOffset = 0.0
    static let playheadLineOpacity = 0.72
    static let subtitleTrackHandleVisibleHeight = subtitleTrackRestingY + subtitleTrackMarkerDiameter / 2
    static let subtitleTrackHandleTouchTargetSize = 44.0
    static let subtitleTrackSliceKnobRevealThreshold = 6.0
    static let subtitleTrackDiamondCenterY = 25.0
    static let subtitleTrackDiamondSize = 18.0
    static let minimumDiamondClearance = 1.0

    static func resolve(isSelected: Bool) -> PlayheadVisualState {
        isSelected ? .selected : .normal
    }

    static var clearsSubtitleDiamondVisual: Bool {
        let playheadBottom = subtitleTrackHandleVisibleHeight
        let diamondTop = subtitleTrackDiamondCenterY - subtitleTrackDiamondSize / 2
        return playheadBottom + minimumDiamondClearance <= diamondTop
    }

    static func subtitleTrackHandleTopY(restingY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        let handleBottomY = restingY + dragOffsetY + CGFloat(subtitleTrackMarkerDiameter / 2)
        return handleBottomY - CGFloat(subtitleTrackHandleVisibleHeight)
    }

    static func subtitleTrackHandleCenterY(restingY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        subtitleTrackHandleTopY(restingY: restingY, dragOffsetY: dragOffsetY)
            + CGFloat(subtitleTrackHandleVisibleHeight / 2)
    }

    static func subtitleTrackHandleTouchTargetCenterY(restingY: CGFloat, dragOffsetY: CGFloat) -> CGFloat {
        subtitleTrackHandleTopY(restingY: restingY, dragOffsetY: dragOffsetY)
            + CGFloat(max(subtitleTrackHandleTouchTargetSize, subtitleTrackHandleVisibleHeight) / 2)
    }

    static func subtitleTrackSliceKnobCenterY(segmentTopY: CGFloat) -> CGFloat {
        segmentTopY + CGFloat(subtitleTrackMarkerDiameter / 2)
    }

    static func subtitleTrackSliceKnobCenterY(
        segmentTopY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> CGFloat {
        segmentTopY + max(0, segmentBlockHeight) / 2
    }

    static func subtitleTrackSliceKnobCenterY(
        gripRestingCenterY: CGFloat,
        segmentKnobCenterY: CGFloat,
        dragOffsetY: CGFloat
    ) -> CGFloat {
        let maxOffsetY = max(0, segmentKnobCenterY - gripRestingCenterY)
        return gripRestingCenterY + SubtitleSegmentSliceGesture.playheadSliceOffsetY(
            translationY: dragOffsetY,
            maxOffsetY: maxOffsetY
        )
    }

    static func subtitleTrackSegmentTailLocalX(
        playheadContentX: CGFloat,
        segmentStartX: CGFloat,
        segmentWidth: CGFloat
    ) -> CGFloat? {
        let safeWidth = max(0, segmentWidth)
        guard safeWidth > 0 else { return nil }
        let localX = playheadContentX - segmentStartX
        guard localX >= 0, localX <= safeWidth else { return nil }
        return min(max(0, localX), safeWidth)
    }

    static func subtitleTrackSegmentTailGlobalX(
        playheadContentX: CGFloat?,
        segmentStartX: CGFloat,
        segmentWidth: CGFloat
    ) -> CGFloat? {
        guard let playheadContentX,
              let localX = subtitleTrackSegmentTailLocalX(
                playheadContentX: playheadContentX,
                segmentStartX: segmentStartX,
                segmentWidth: segmentWidth
              ) else {
            return nil
        }
        return segmentStartX + localX
    }

    var accentName: String {
        switch self {
        case .normal, .selected:
            return "fluorescent_green"
        case .moving:
            return "fluorescent_purple"
        }
    }
}

nonisolated enum TimelineSliceEditTarget: String, Equatable, Sendable, Codable {
    case clip
    case subtitle

    /// Long-pressing the transport scissors flips the cut target
    /// (yellow clip cut ↔ blue subtitle cut).
    nonisolated var toggled: TimelineSliceEditTarget {
        self == .clip ? .subtitle : .clip
    }
}

nonisolated enum TimelineWaveformPlayheadMetrics {
    static let rulerHeight: CGFloat = 46
    static let rulerDividerHeight: CGFloat = 1
    /// Shared ruler geometry. The ruler's one-second tick and the global
    /// playhead tail read these exact endpoints so a change cannot leave the
    /// tail starting below the visible ruler mark.
    static let rulerSecondMarkTopY: CGFloat = 26
    static let rulerSecondMarkBottomY: CGFloat = 43.5

    static var waveformAreaTopY: CGFloat {
        rulerHeight + rulerDividerHeight
    }

    static func scaledRulerHeight(verticalScale: CGFloat = 1) -> CGFloat {
        max(1, rulerHeight * max(0.25, min(1, verticalScale)))
    }

    static func waveformAreaTopY(verticalScale: CGFloat = 1) -> CGFloat {
        scaledRulerHeight(verticalScale: verticalScale) + rulerDividerHeight
    }

    static func clampedLineEndY(canvasHeight: CGFloat, lineEndY: CGFloat?) -> CGFloat {
        max(1, min(canvasHeight, lineEndY ?? max(1, canvasHeight)))
    }

    static func waveformAreaHeight(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        let lineEnd = clampedLineEndY(canvasHeight: canvasHeight, lineEndY: lineEndY)
        return max(0, lineEnd - waveformAreaTopY(verticalScale: verticalScale))
    }

    static func waveformHandleHeight(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        waveformAreaHeight(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
            * CGFloat(PlayheadVisualState.waveformHandleVisibleHeightScale)
    }

    static func waveformLineTopY(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        let waveformLineHeight = waveformAreaHeight(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
        let handleHeight = waveformHandleHeight(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
        let areaClearance = max(0, waveformLineHeight - handleHeight)
        return waveformAreaTopY(verticalScale: verticalScale) + areaClearance / 2
    }

    static func waveformHandleTopY(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        waveformLineTopY(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
    }

    static func waveformHandleCenterY(
        canvasHeight: CGFloat,
        lineEndY: CGFloat?,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        let handleTopY = waveformHandleTopY(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
        return handleTopY + waveformHandleHeight(
            canvasHeight: canvasHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        ) / 2
    }

    static func resolvedWaveformHandleCenterY(
        waveformWidgetHeight: CGFloat,
        lineEndY: CGFloat? = nil,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        let safeHeight = max(1, waveformWidgetHeight)
        return waveformHandleCenterY(
            canvasHeight: safeHeight,
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
    }

    static func resolvedSliceGripCenterY(
        waveformWidgetHeight: CGFloat,
        lineEndY: CGFloat? = nil,
        verticalScale: CGFloat = 1
    ) -> CGFloat {
        let actualHandleCenterY = waveformHandleCenterY(
            canvasHeight: max(1, waveformWidgetHeight),
            lineEndY: lineEndY,
            verticalScale: verticalScale
        )
        return actualHandleCenterY + CGFloat(PlayheadVisualState.waveformSliceGripCenterYOffset)
    }
}

nonisolated struct TimelinePlayheadBadgePlacement: Equatable, Sendable {
    nonisolated enum Side: Equatable, Sendable {
        case right
        case left
    }

    let originX: CGFloat
    let badgeWidth: CGFloat
    let side: Side

    static let sideInset: CGFloat = 4
    static let horizontalGap: CGFloat = 0

    nonisolated func contentOriginX(contentOffsetX: CGFloat) -> CGFloat {
        originX - contentOffsetX
    }

    nonisolated static func resolve(
        playheadScreenX: CGFloat,
        badgeWidth: CGFloat,
        viewportWidth: CGFloat
    ) -> TimelinePlayheadBadgePlacement {
        let safeViewportWidth = max(1, viewportWidth)
        let safeSideInset = min(sideInset, max(0, (safeViewportWidth - 1) / 2))
        let maxBadgeWidth = max(1, safeViewportWidth - safeSideInset * 2)
        let safeBadgeWidth = min(max(1, badgeWidth), maxBadgeWidth)
        let safePlayheadX = min(max(0, playheadScreenX), safeViewportWidth)
        let minOriginX = safeSideInset
        let maxOriginX = max(minOriginX, safeViewportWidth - safeSideInset - safeBadgeWidth)
        let rightOriginX = safePlayheadX + horizontalGap

        if rightOriginX + safeBadgeWidth <= safeViewportWidth - safeSideInset {
            return TimelinePlayheadBadgePlacement(
                originX: min(max(minOriginX, rightOriginX), maxOriginX),
                badgeWidth: safeBadgeWidth,
                side: .right
            )
        }

        let leftOriginX = safePlayheadX - horizontalGap - safeBadgeWidth
        return TimelinePlayheadBadgePlacement(
            originX: min(max(minOriginX, leftOriginX), maxOriginX),
            badgeWidth: safeBadgeWidth,
            side: .left
        )
    }
}

struct TimelineSubtitleTrackGeometry: Equatable, Sendable {
    let segmentBlockHeight: CGFloat
    let trackHeight: CGFloat
    let trackpadHeight: CGFloat
    let segmentTopY: CGFloat
    let segmentKnobCenterY: CGFloat
    let emoticonCanvasHeight: CGFloat

    init(
        segmentBlockHeight: CGFloat,
        trackHeight: CGFloat,
        trackpadHeight: CGFloat,
        segmentTopY: CGFloat,
        segmentKnobCenterY: CGFloat,
        emoticonCanvasHeight: CGFloat = 0
    ) {
        self.segmentBlockHeight = segmentBlockHeight
        self.trackHeight = trackHeight
        self.trackpadHeight = trackpadHeight
        self.segmentTopY = segmentTopY
        self.segmentKnobCenterY = segmentKnobCenterY
        self.emoticonCanvasHeight = emoticonCanvasHeight
    }

    static func resolve(
        subtitleSegmentsFrame: CGRect,
        editorInterfaceSettings: EditorInterfaceSettings
    ) -> TimelineSubtitleTrackGeometry {
        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(
            for: editorInterfaceSettings
        )
        let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition
            .usesTopPlaybackLane
        let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
            for: subtitleSegmentsFrame.height,
            trackHeightOverride: segmentBlockHeight + 6,
            isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
        )
        let segmentTopY = subtitleSegmentsFrame.minY + metrics.trackHeight / 2 - segmentBlockHeight / 2
        let segmentKnobCenterY = PlayheadVisualState.subtitleTrackSliceKnobCenterY(
            segmentTopY: segmentTopY,
            segmentBlockHeight: segmentBlockHeight
        )
        return TimelineSubtitleTrackGeometry(
            segmentBlockHeight: segmentBlockHeight,
            trackHeight: metrics.trackHeight,
            trackpadHeight: metrics.trackpadHeight,
            segmentTopY: segmentTopY,
            segmentKnobCenterY: segmentKnobCenterY,
            emoticonCanvasHeight: metrics.emoticonCanvasHeight
        )
    }
}

enum SubtitleBoundaryHandleSnapAnchorPolicy {
    static let playheadTailVisualOverlap: CGFloat = 2

    static func diamondCenterX(
        boundaryX: CGFloat,
        edge: SubtitleBoundaryEdge,
        isSnappedToPlayhead: Bool
    ) -> CGFloat {
        guard isSnappedToPlayhead else { return boundaryX }
        let halfDiamondWidth = CGFloat(PlayheadVisualState.subtitleTrackDiamondSize / 2)
        switch edge {
        case .start:
            return boundaryX + halfDiamondWidth - playheadTailVisualOverlap
        case .end:
            return boundaryX - halfDiamondWidth + playheadTailVisualOverlap
        }
    }

    static func arrowCenterX(
        boundaryX: CGFloat,
        edge: SubtitleBoundaryEdge,
        inset: CGFloat,
        arrowWidth: CGFloat,
        stackShift: CGFloat,
        isSnappedToPlayhead: Bool
    ) -> CGFloat {
        if isSnappedToPlayhead {
            let halfArrowWidth = arrowWidth / 2
            switch edge {
            case .start:
                return boundaryX + halfArrowWidth - playheadTailVisualOverlap
            case .end:
                return boundaryX - halfArrowWidth + playheadTailVisualOverlap
            }
        }
        let effectiveInset = inset
        let effectiveStackShift = stackShift
        let halfArrowWidth = arrowWidth / 2
        switch edge {
        case .start:
            return boundaryX + effectiveInset + halfArrowWidth - effectiveStackShift
        case .end:
            return boundaryX - effectiveInset - halfArrowWidth + effectiveStackShift
        }
    }
}

struct PlayheadInteractiveSliceLayout: Equatable, Sendable {
    let ovalHandleCenterY: CGFloat
    let ovalHandleTouchHeight: CGFloat
    let gripRestingCenterY: CGFloat
    let clipTopY: CGFloat
    let clipBottomY: CGFloat
    let segmentTopY: CGFloat
    let segmentKnobCenterY: CGFloat
    let segmentBlockHeight: CGFloat
    let subtitleBottomY: CGFloat

    var handleRailMinY: CGFloat {
        min(clipBottomY, segmentTopY)
    }

    var handleRailMaxY: CGFloat {
        max(clipBottomY, segmentTopY)
    }

    static func resolve(
        waveformWidgetFrame: CGRect,
        subtitleSegmentsWidgetFrame: CGRect,
        editorInterfaceSettings: EditorInterfaceSettings,
        waveformVerticalScale: CGFloat = 1,
        editTarget: TimelineSliceEditTarget = .clip
    ) -> PlayheadInteractiveSliceLayout {
        let trackGeometry = TimelineSubtitleTrackGeometry.resolve(
            subtitleSegmentsFrame: subtitleSegmentsWidgetFrame,
            editorInterfaceSettings: editorInterfaceSettings
        )
        let waveformOvalHandleCenterY = waveformWidgetFrame.minY + TimelineWaveformPlayheadMetrics.waveformHandleCenterY(
            canvasHeight: waveformWidgetFrame.height,
            lineEndY: nil,
            verticalScale: waveformVerticalScale
        )
        let waveformOvalHandleHeight = max(
            CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize),
            TimelineWaveformPlayheadMetrics.waveformAreaHeight(
                canvasHeight: waveformWidgetFrame.height,
                lineEndY: nil,
                verticalScale: waveformVerticalScale
            )
        )
        let waveformTopY = waveformWidgetFrame.minY + TimelineWaveformPlayheadMetrics.waveformAreaTopY(
            verticalScale: waveformVerticalScale
        )
        let waveformBottomY = waveformWidgetFrame.maxY
        let subtitleTopY = trackGeometry.segmentTopY
        let subtitleBottomY = trackGeometry.segmentTopY + trackGeometry.segmentBlockHeight
        let gapCenterY: CGFloat
        if subtitleTopY > waveformBottomY {
            gapCenterY = (waveformBottomY + subtitleTopY) / 2
        } else {
            gapCenterY = (waveformOvalHandleCenterY + trackGeometry.segmentKnobCenterY) / 2
        }
        // The playhead slice handle owns only its 44-point gap target. Letting
        // this transparent hit rectangle expand across the waveform meant a
        // hold-and-lift on the waveform armed the vertical slice guide instead
        // of continuing the waveform's horizontal navigation gesture.
        let ovalHandleHeight = CGFloat(
            PlayheadVisualState.subtitleTrackHandleTouchTargetSize
        )
        return PlayheadInteractiveSliceLayout(
            ovalHandleCenterY: gapCenterY,
            ovalHandleTouchHeight: ovalHandleHeight,
            gripRestingCenterY: gapCenterY,
            clipTopY: waveformTopY,
            clipBottomY: waveformBottomY,
            segmentTopY: trackGeometry.segmentTopY,
            segmentKnobCenterY: trackGeometry.segmentKnobCenterY,
            segmentBlockHeight: trackGeometry.segmentBlockHeight,
            subtitleBottomY: subtitleBottomY
        )
    }
}

nonisolated struct TimelineCollapsedSubtitlePopupPlacement: Equatable, Sendable {
    nonisolated enum Side: Equatable, Sendable {
        case right
        case left
    }

    let originX: CGFloat
    let popupWidth: CGFloat
    let side: Side

    static let sideInset: CGFloat = 6
    static let preferredWidth: CGFloat = 280
    static let popupHeight: CGFloat = 64

    nonisolated static func resolve(
        playheadScreenX: CGFloat,
        popupWidth: CGFloat = preferredWidth,
        viewportWidth: CGFloat,
        playheadHandleMargin: CGFloat = CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize)
    ) -> TimelineCollapsedSubtitlePopupPlacement {
        let safeViewportWidth = max(1, viewportWidth)
        let safeSideInset = min(sideInset, max(0, (safeViewportWidth - 1) / 2))
        let maxPopupWidth = max(1, safeViewportWidth - safeSideInset * 2)
        let safePopupWidth = min(max(1, popupWidth), maxPopupWidth)
        let safePlayheadX = min(max(0, playheadScreenX), safeViewportWidth)
        let margin = max(0, playheadHandleMargin)
        let minOriginX = safeSideInset
        let maxOriginX = max(minOriginX, safeViewportWidth - safeSideInset - safePopupWidth)
        let rightOriginX = safePlayheadX + margin

        if rightOriginX + safePopupWidth <= safeViewportWidth - safeSideInset {
            return TimelineCollapsedSubtitlePopupPlacement(
                originX: min(max(minOriginX, rightOriginX), maxOriginX),
                popupWidth: safePopupWidth,
                side: .right
            )
        }

        let leftOriginX = safePlayheadX - margin - safePopupWidth
        return TimelineCollapsedSubtitlePopupPlacement(
            originX: min(max(minOriginX, leftOriginX), maxOriginX),
            popupWidth: safePopupWidth,
            side: .left
        )
    }
}

struct TimelinePlayheadBridgeLayout: Equatable, Sendable {
    let topY: CGFloat
    let bottomY: CGFloat

    static func resolve(
        waveformFrame: CGRect,
        subtitleSegmentsFrame: CGRect,
        trackGeometry: TimelineSubtitleTrackGeometry,
        waveformVerticalScale: CGFloat = 1
    ) -> TimelinePlayheadBridgeLayout? {
        // One shared overlay owns the full visible playhead tail, starting at
        // the clip/waveform lane and continuing through the subtitle body.
        // Lane-local playhead lines stay disabled so no independently updated
        // SwiftUI tail can lag this retained overlay during live touch input.
        // The tail starts at the solid one-second-mark span in the ruler,
        // then continues into waveform and subtitle geometry. Previously it
        // began below the ruler divider, which made the playhead look severed
        // from its time scale even though every lane used the same frame.
        let scaledRulerScale = max(0.25, min(1, waveformVerticalScale))
        let topY = waveformFrame.minY
            + TimelineWaveformPlayheadMetrics.rulerSecondMarkTopY
                * scaledRulerScale
        let subtitleBottomY = trackGeometry.segmentTopY + trackGeometry.segmentBlockHeight
        // EMOPLH1215: when the emoticon segment row is shown directly under the
        // subtitle track, the single shared bridge line continues through it so
        // no second per-lane playhead line is needed.
        let contentBottomY = trackGeometry.emoticonCanvasHeight > 0
            ? max(
                subtitleBottomY,
                subtitleSegmentsFrame.minY + trackGeometry.trackHeight + trackGeometry.emoticonCanvasHeight
            )
            : subtitleBottomY
        let bottomY = max(subtitleSegmentsFrame.minY, contentBottomY)
        guard bottomY > topY else { return nil }
        return TimelinePlayheadBridgeLayout(topY: topY, bottomY: bottomY)
    }
}
