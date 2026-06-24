import SwiftUI
import Foundation

// PreferenceKey for measuring widget widths
struct PlayheadWidgetWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// Decoupled Time/Frame Widget (placed on the left of tail line)
struct PlayheadTimeFrameWidget: View {
    let timeText: String
    let frameText: String
    let onTap: (() -> Void)?
    let onWidthMeasured: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        let size = CGFloat(8 + settings.displayedTextSizeStep + 5)
        VStack(alignment: .leading, spacing: 1) {
            Text(timeText)
                .font(.system(size: size, weight: .bold, design: .monospaced))
                .foregroundStyle(Color.white)
            Text(frameText)
                .font(.system(size: size, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.cyan)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(Color.black.opacity(0.72))
        .cornerRadius(3)
        .overlay(
            RoundedRectangle(cornerRadius: 3)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
        .background(
            GeometryReader { proxy in
                Color.clear
                    .preference(key: PlayheadWidgetWidthPreferenceKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(PlayheadWidgetWidthPreferenceKey.self) { width in
            if width > 0 {
                onWidthMeasured(width)
            }
        }
    }
}

// Decoupled Subtitle Preview Widget (placed on the right of tail line)
struct PlayheadSubtitleWidget: View {
    let activeSubtitleText: String
    let onWidthMeasured: (CGFloat) -> Void

    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        let size = CGFloat(8 + settings.displayedTextSizeStep + 5)
        Text(activeSubtitleText.isEmpty ? "No Subtitle" : activeSubtitleText)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(activeSubtitleText.isEmpty ? settings.palette.mutedText : settings.palette.rowBaseText)
            .lineLimit(nil)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.black.opacity(0.85))
            .cornerRadius(4)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 3, y: 1)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .preference(key: PlayheadWidgetWidthPreferenceKey.self, value: proxy.size.width)
                }
            )
            .onPreferenceChange(PlayheadWidgetWidthPreferenceKey.self) { width in
                if width > 0 {
                    onWidthMeasured(width)
                }
            }
    }
}

// Bounds-aware unified container for decoupled widgets
struct PlayheadUnifiedOverlayView: View {
    let timeText: String
    let frameText: String
    let activeSubtitleText: String
    let clampedXPosition: CGFloat
    let viewportWidth: CGFloat
    let rulerHeight: CGFloat
    let onTapTimeFrame: (() -> Void)?

    @State private var measuredTimeWidth: CGFloat = 46.0
    @State private var measuredSubtitleWidth: CGFloat = 80.0
    @Environment(\.editorInterfaceSettings) private var settings

    var body: some View {
        let showTime = settings.showsTimeFrameWidget
        let showSub = settings.showsSubtitlePreviewWidget

        let X = clampedXPosition
        let W = viewportWidth
        let TW = measuredTimeWidth
        let SW = measuredSubtitleWidth

        let timeX: CGFloat
        let subtitleX: CGFloat

        if showTime && showSub {
            let leftLimit = TW + 2 + 4
            let rightLimit = W - SW - 2 - 4

            if leftLimit >= rightLimit {
                timeX = 4
                subtitleX = 4 + TW + 4
            } else if X < leftLimit {
                timeX = 4
                subtitleX = 4 + TW + 4
            } else if X > rightLimit {
                subtitleX = W - 4 - SW
                timeX = subtitleX - 4 - TW
            } else {
                timeX = X - 2 - TW
                subtitleX = X + 2
            }
        } else if showTime {
            let limit = W - 4 - TW
            timeX = min(max(4, X - 2 - TW), limit)
            subtitleX = 0
        } else if showSub {
            let limit = W - 4 - SW
            subtitleX = min(max(4, X + 2), limit)
            timeX = 0
        } else {
            timeX = 0
            subtitleX = 0
        }

        return Group {
            if showTime || showSub {
                ZStack(alignment: .topLeading) {
                    if showTime {
                        PlayheadTimeFrameWidget(timeText: timeText, frameText: frameText, onTap: onTapTimeFrame) { width in
                            measuredTimeWidth = width
                        }
                        .frame(height: rulerHeight, alignment: .center)
                        .offset(x: timeX)
                    }

                    if showSub {
                        PlayheadSubtitleWidget(activeSubtitleText: activeSubtitleText) { width in
                            measuredSubtitleWidth = width
                        }
                        .frame(minHeight: rulerHeight, alignment: .center)
                        .offset(x: subtitleX)
                    }
                }
                .frame(minHeight: rulerHeight)
            }
        }
    }
}

// TimelineViewportPlayheadView (웨이브폼 영역에서 플레이헤드 마커 + 라인 + 프리뷰 팝업 렌더링)
struct TimelineViewportPlayheadView: View {
    let xPosition: CGFloat
    let circleY: CGFloat
    let showsMarker: Bool
    let showsLine: Bool
    let lineEndY: CGFloat?
    let visualState: PlayheadVisualState
    let isPlayheadSnapped: Bool
    let whiteModeEnabled: Bool
    
    // 신규 추가: 시간/프레임 및 실시간 자막 프리뷰 연동을 위한 프로퍼티
    let videoState: VideoPresentationState
    let activeSubtitleText: String

    var body: some View {
        GeometryReader { proxy in
            let clampedXPosition = min(max(0, xPosition), max(0, proxy.size.width))
            let markerY = max(6, min(proxy.size.height - 6, circleY))
            let resolvedLineHeight = max(1, min(proxy.size.height, lineEndY ?? proxy.size.height))
            let accent = Color.playheadAccent(
                for: visualState,
                whiteModeEnabled: whiteModeEnabled
            )
            let lineColor = isPlayheadSnapped
                ? Color(red: 1.0, green: 0.1, blue: 0.1)
                : accent
            let isWaveformPlayhead = showsMarker && lineEndY == nil
            let showsSubtitleBodyTail = showsLine && !showsMarker && lineEndY != nil
            let handleTopY = isWaveformPlayhead
                ? TimelineWaveformPlayheadMetrics.waveformHandleTopY(canvasHeight: proxy.size.height, lineEndY: lineEndY)
                : max(0, markerY - CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2))
            let handleHeight = isWaveformPlayhead
                ? TimelineWaveformPlayheadMetrics.waveformAreaHeight(canvasHeight: proxy.size.height, lineEndY: lineEndY)
                : max(
                    CGFloat(PlayheadVisualState.playheadHandleWidth),
                    resolvedLineHeight - handleTopY
                )
            let handleWidth = CGFloat(PlayheadVisualState.playheadHandleWidth * PlayheadVisualState.waveformHandleVisibleWidthScale)
            let handleCornerRadius = handleWidth / 2
            let resolvedHandleHeight = isWaveformPlayhead
                ? handleHeight * CGFloat(PlayheadVisualState.waveformHandleVisibleHeightScale)
                : handleHeight
            let resolvedHandleTopY = isWaveformPlayhead
                ? handleTopY + (handleHeight - resolvedHandleHeight) / 2
                : handleTopY

            ZStack(alignment: .topLeading) {
                if showsLine {
                    Rectangle()
                        .fill(lineColor.opacity(PlayheadVisualState.playheadLineOpacity))
                        .frame(width: 1, height: resolvedLineHeight)
                        .position(x: clampedXPosition, y: resolvedLineHeight / 2)
                }
                if showsSubtitleBodyTail {
                    let tailStartY = min(max(0, resolvedLineHeight), proxy.size.height)
                    let tailHeight = max(0, proxy.size.height - tailStartY)
                    Rectangle()
                        .fill(lineColor.opacity(PlayheadVisualState.subtitleTrackSegmentTailOpacity))
                        .frame(width: 1, height: tailHeight)
                        .position(x: clampedXPosition, y: tailStartY + tailHeight / 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                if showsMarker {
                    RoundedRectangle(
                        cornerRadius: handleCornerRadius,
                        style: .continuous
                    )
                        .fill(accent)
                        .frame(width: handleWidth, height: resolvedHandleHeight)
                        .overlay(
                            RoundedRectangle(
                                cornerRadius: handleCornerRadius,
                                style: .continuous
                            )
                            .stroke(Color.white.opacity(0.8), lineWidth: 1)
                        )
                        .shadow(color: accent.opacity(0.22), radius: 2, y: 1)
                        .position(x: clampedXPosition, y: resolvedHandleTopY + resolvedHandleHeight / 2)
                        .opacity(0.3)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// PlayheadInteractiveSliceOverlay (기존 EditorCanvasView.swift에서 이전)
struct PlayheadInteractiveSliceOverlay: View {
    let xPosition: CGFloat
    let ovalHandleVisualState: PlayheadVisualState
    let ovalHandleCenterY: CGFloat
    let ovalHandleTouchHeight: CGFloat
    let gripRestingCenterY: CGFloat
    let segmentTopY: CGFloat
    let segmentKnobCenterY: CGFloat
    let segmentBlockHeight: CGFloat
    let externalSliceDragOffsetY: CGFloat
    let playheadScrubLayout: TimelineViewportLayout
    let timelineTotalFrames: Int
    let target: PlayheadSliceTarget?
    let silenceTarget: PlayheadSilenceTarget?
    let onBeginSliceDrag: () -> Void
    let onSliceDragActivityChanged: (Bool) -> Void
    let onBeginPlayheadScrub: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubPlayheadFrame: (Int, Bool) -> Void
    let onCommitSlice: (PlayheadSliceTarget) -> Void
    let onCommitSilenceAdd: (PlayheadSilenceTarget) -> Void
    let onCommitDelete: (UUID) -> Void
    let onSliceDragOffsetChanged: (CGFloat) -> Void

    @State private var isDragging = false
    @State private var dragIntent: PlayheadHandleDragIntentDecision = .pending
    @State private var dragStartLocY: CGFloat = 0
    @State private var dragCurrentLocY: CGFloat = 0
    @State private var playheadDragStartLayout: TimelineViewportLayout?
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var isScrubbingActive: Bool {
        ovalHandleVisualState == .moving && dragIntent == .pending && !isDragging
    }

    var body: some View {
        let effectiveVisualState = isSliceVisualActive ? PlayheadVisualState.moving : ovalHandleVisualState
        let accent = Color.playheadAccent(
            for: effectiveVisualState,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
        let knobDiameter = CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter)
        let gripDiameter: CGFloat = 8

        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: CGPoint(x: xPosition, y: segmentTopY))
                path.addLine(to: CGPoint(x: xPosition, y: segmentTopY + segmentBlockHeight))
            }
            .stroke(Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            .allowsHitTesting(false)
            .opacity((revealsSliceKnob && draggingKnobCenterY >= segmentKnobCenterY - 0.5) ? 1.0 : 0.0)
            .zIndex(1)

            Path { path in
                path.move(to: CGPoint(x: xPosition, y: currentHandleLineStartY))
                path.addLine(to: CGPoint(x: xPosition, y: draggingKnobTopY))
            }
            .stroke(accent.opacity(0.9), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .allowsHitTesting(false)
            .opacity(revealsSliceKnob ? 1.0 : 0.0)
            .zIndex(1)

            Circle()
                .fill(isCommitAvailable ? accent : accent.opacity(0.48))
                .frame(width: knobDiameter, height: knobDiameter)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.86), lineWidth: 1)
                )
                .shadow(color: accent.opacity(0.65), radius: 8, y: 2)
                .position(x: xPosition, y: draggingKnobCenterY)
                .allowsHitTesting(false)
                .opacity(revealsSliceKnob ? 1.0 : 0.0)
                .zIndex(2)

            Circle()
                .fill(Color(red: 1.0, green: 0.24, blue: 0.16))
                .frame(width: gripDiameter, height: gripDiameter)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.88), lineWidth: 0.8)
                )
                .position(x: xPosition, y: redKnobCenterY)
                .allowsHitTesting(false)
                .zIndex(2)
                .opacity(redKnobOpacity)

            Rectangle()
                .fill(Color.white.opacity(0.001))
                .frame(
                    width: CGFloat(PlayheadVisualState.subtitleTrackHandleTouchTargetSize),
                    height: ovalHandleTouchHeight
                )
                .contentShape(Rectangle())
                .position(x: xPosition, y: ovalHandleCenterY)
                .allowsHitTesting(!isScrubbingActive)
                .highPriorityGesture(playheadSliceGesture)
                .zIndex(3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
    }

    private var currentHandleLineStartY: CGFloat {
        gripRestingCenterY + CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2)
    }

    private var draggingKnobCenterY: CGFloat {
        let anchorY = isDragging ? dragStartLocY : gripRestingCenterY
        let offsetY = isDragging ? dragCurrentLocY - dragStartLocY : externalSliceDragOffsetY
        return PlayheadVisualState.subtitleTrackSliceKnobCenterY(
            gripRestingCenterY: anchorY,
            segmentKnobCenterY: segmentKnobCenterY,
            dragOffsetY: offsetY
        )
    }

    private var draggingKnobTopY: CGFloat {
        draggingKnobCenterY - CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2)
    }

    private var redKnobCenterY: CGFloat {
        let offsetY = isDragging ? dragCurrentLocY - dragStartLocY : externalSliceDragOffsetY
        if offsetY < 0 {
            let cappedOffsetY = SubtitleSegmentSliceGesture.playheadSliceOffsetY(
                translationY: offsetY,
                maxOffsetY: 0
            )
            return gripRestingCenterY + cappedOffsetY
        }
        return gripRestingCenterY
    }

    private var redKnobOpacity: Double {
        let offsetY = isDragging ? dragCurrentLocY - dragStartLocY : externalSliceDragOffsetY
        if offsetY < 0 {
            let progress = min(1.0, abs(offsetY) / 34.0)
            return 0.3 + 0.7 * Double(progress)
        }
        return 0.3
    }

    private var isCommitAvailable: Bool {
        target != nil || silenceTarget != nil
    }

    private var revealsSliceKnob: Bool {
        isSliceVisualActive && effectiveOvalHandleIsPurple
    }

    private var isSliceVisualActive: Bool {
        isDragging || externalSliceDragOffsetY >= CGFloat(PlayheadVisualState.subtitleTrackSliceKnobRevealThreshold)
    }

    private var effectiveOvalHandleIsPurple: Bool {
        isSliceVisualActive || ovalHandleVisualState == .moving
    }

    private var playheadSliceGesture: some Gesture {
        DragGesture(minimumDistance: TimelineTrackpadGesturePolicy.playheadHandleDragMinimumDistance, coordinateSpace: .local)
            .onChanged { value in
                if dragIntent == .pending {
                    switch TimelineTrackpadGesturePolicy.playheadHandleDragIntent(translation: value.translation) {
                    case .pending:
                        return
                    case .slice:
                        dragIntent = .slice
                        isDragging = true
                        dragStartLocY = gripRestingCenterY
                        onBeginSliceDrag()
                        onSliceDragActivityChanged(true)
                    case .playheadDrag:
                        dragIntent = .playheadDrag
                        playheadDragStartLayout = playheadScrubLayout
                        onBeginPlayheadScrub()
                        onPlayheadScrubActivityChanged(true)
                    }
                }

                switch dragIntent {
                case .slice:
                    dragCurrentLocY = gripRestingCenterY + value.translation.height
                    onSliceDragOffsetChanged(value.translation.height)
                case .playheadDrag:
                    onScrubPlayheadFrame(
                        playheadFrame(forHorizontalTranslation: value.translation.width),
                        false
                    )
                case .pending:
                    break
                }
            }
            .onEnded { value in
                switch dragIntent {
                case .slice:
                    guard isDragging else {
                        resetDragState()
                        return
                    }
                    let finalStartLocY = dragStartLocY
                    let finalCurrentLocY = draggingKnobCenterY

                    defer {
                        onSliceDragActivityChanged(false)
                        onSliceDragOffsetChanged(0)
                        withAnimation(.easeOut(duration: 0.12)) {
                            resetDragState()
                        }
                    }

                    if value.translation.height <= -34,
                       abs(value.translation.height) > abs(value.translation.width) * 1.2 {
                        if let targetSegmentID = target?.segmentID {
                            onCommitDelete(targetSegmentID)
                            return
                        } else if let silenceSegmentID = silenceTarget?.silenceSegment.id {
                            onCommitDelete(silenceSegmentID)
                            return
                        }
                    }

                    guard SubtitleSegmentSliceGesture.isCommittedPlayheadSlice(
                            translation: value.translation,
                            startY: finalStartLocY,
                            currentY: finalCurrentLocY,
                            segmentTopY: segmentTopY
                          ) else {
                        return
                    }
                    if let target {
                        onCommitSlice(target)
                    } else if let silenceTarget {
                        onCommitSilenceAdd(silenceTarget)
                    }
                case .playheadDrag:
                    onScrubPlayheadFrame(
                        playheadFrame(forHorizontalTranslation: value.translation.width),
                        true
                    )
                    onPlayheadScrubActivityChanged(false)
                    resetDragState()
                case .pending:
                    resetDragState()
                }
            }
    }

    private func playheadFrame(forHorizontalTranslation translationX: CGFloat) -> Int {
        let layout = playheadDragStartLayout ?? playheadScrubLayout
        let adjustedTranslation = TimelineTrackpadGesturePolicy
            .directPlayheadHandleViewportTranslationX(
                translationX,
                invertsTrackpadDirection: editorInterfaceSettings.invertsTrackpadDirection
            )
        let viewportX = layout.playheadScreenX + adjustedTranslation
        return layout.frame(atViewportX: viewportX, totalFrames: timelineTotalFrames)
    }

    private func resetDragState() {
        isDragging = false
        dragIntent = .pending
        dragStartLocY = 0
        dragCurrentLocY = 0
        playheadDragStartLayout = nil
    }
}
