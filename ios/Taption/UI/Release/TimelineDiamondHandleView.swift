import SwiftUI

struct DiamondGuideLineView: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0.5, y: 0))
            path.addLine(to: CGPoint(x: 0.5, y: 1_000))
        }
        .trim(from: 0, to: 1)
        .stroke(
            Color.white.opacity(0.34),
            style: StrokeStyle(lineWidth: 0.7, lineCap: .round, dash: [2, 4])
        )
        .frame(width: 1)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleBoundaryArrowView: View {
    let edge: SubtitleBoundaryEdge

    var body: some View {
        SubtitleBoundaryArrowShape(edge: edge)
            .fill(Color.white.opacity(0.56))
            .overlay(
                SubtitleBoundaryArrowShape(edge: edge)
                    .stroke(Color.black.opacity(0.92), lineWidth: 1)
            )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SubtitleBoundaryArrowHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let isMergePreviewActive: Bool
    let isErrorSegment: Bool
    let isMovingMode: Bool
    let allowsMovingMode: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    let totalFrames: Int
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
    let onBeginDrag: (SubtitleBoundaryDragBehavior) -> Void
    let onSelectSegment: () -> Void
    let onDragChanged: (Int, SubtitleBoundaryDragBehavior) -> Void
    let onDragEnded: (Int, SubtitleBoundaryDragBehavior) -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false
    @State private var didSelectByTouch = false
    @State private var localIsMovingMode = false
    @State private var longPressWorkItem: DispatchWorkItem? = nil

    var body: some View {
        let originalWidth = BoundaryHandleInteractionTuning.touchTargetSize
        let extraWidth: CGFloat = 20
        let expandedWidth = originalWidth + extraWidth
        let offsetX = edge == .start ? (extraWidth / 2) : -(extraWidth / 2)
        let arrowOffsetX = edge == .start ? -(extraWidth / 2) : (extraWidth / 2)

        ZStack {
            Rectangle().fill(Color.clear)
            SubtitleBoundaryArrowShape(edge: edge)
                .fill(Color(arrowVisualState.fill))
                .overlay(
                    SubtitleBoundaryArrowShape(edge: edge)
                        .stroke(Color.black.opacity(0.94), lineWidth: isInteractionActive ? 1.4 : 1)
                )
                .frame(
                    width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                    height: BoundaryHandleInteractionTuning.arrowVisibleHeight
                )
                .offset(x: arrowOffsetX, y: visualOffsetY)
        }
        .frame(
            width: expandedWidth,
            height: touchTargetHeight
        )
        .contentShape(Rectangle())
        .offset(x: offsetX)
        .onHover { hovering in
            isHovered = hovering
        }
        .highPriorityGesture(dragGesture)
        .simultaneousGesture(
            TapGesture().onEnded {
                guard !isInteractionActive else { return }
                onSelectSegment()
            }
        )
        .accessibilityLabel(edge == .start ? "Start segment arrow handle" : "End segment arrow handle")
        .accessibilityValue(arrowVisualState.accessibilityValue)
        .accessibilityIdentifier(edge == .start ? "handle.subtitle_arrow.start" : "handle.subtitle_arrow.end")
        .onDisappear {
            resetInteractionState()
        }
    }

    private var isInteractionActive: Bool {
        isHovered || isTouchActive || isReleaseGraceActive || isMergePreviewActive
    }

    private var arrowVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: isHovered || isTouchActive || isReleaseGraceActive,
            isMergePreviewActive: isMergePreviewActive,
            isErrorSegment: isErrorSegment,
            isMovingMode: isMovingMode || localIsMovingMode
        )
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: 0,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .onChanged { value in
                if !didSelectByTouch {
                    didSelectByTouch = true
                    onSelectSegment()
                }
                if dragTouchOffsetX == nil {
                    dragTouchOffsetX = value.startLocation.x - originX
                    beginTouchFeedback()
                    onBeginDrag(localIsMovingMode ? .singleEdgeMove : .singleEdge)
                    
                    let workItem = DispatchWorkItem {
                        guard allowsMovingMode else { return }
                        localIsMovingMode = true
                        EditorHaptics.triggerMediumFeedback()
                        onBeginDrag(.singleEdgeMove)
                    }
                    longPressWorkItem = workItem
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: workItem)
                }
                
                if !localIsMovingMode {
                    let travel = sqrt(value.translation.width * value.translation.width + value.translation.height * value.translation.height)
                    if travel > 10 {
                        longPressWorkItem?.cancel()
                        longPressWorkItem = nil
                    }
                }
                
                onDragChanged(targetFrame(locationX: value.location.x), localIsMovingMode ? .singleEdgeMove : .singleEdge)
            }
            .onEnded { value in
                longPressWorkItem?.cancel()
                longPressWorkItem = nil
                
                onDragEnded(targetFrame(locationX: value.location.x), localIsMovingMode ? .singleEdgeMove : .singleEdge)
                dragTouchOffsetX = nil
                endTouchFeedbackWithGrace()
                didSelectByTouch = false
                localIsMovingMode = false
            }
    }

    private func resetInteractionState() {
        longPressWorkItem?.cancel()
        longPressWorkItem = nil
        dragTouchOffsetX = nil
        isTouchActive = false
        isReleaseGraceActive = false
        releaseGraceToken = UUID()
        isHovered = false
        didSelectByTouch = false
        localIsMovingMode = false
    }

    private func beginTouchFeedback() {
        releaseGraceToken = UUID()
        isReleaseGraceActive = false
        isTouchActive = true
    }

    private func endTouchFeedbackWithGrace() {
        isTouchActive = false
        isReleaseGraceActive = true
        let token = UUID()
        releaseGraceToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + BoundaryHandleInteractionTuning.releaseGraceDuration) {
            guard releaseGraceToken == token else { return }
            isReleaseGraceActive = false
        }
    }

    private func targetFrame(locationX: CGFloat) -> Int {
        let offset = dragTouchOffsetX ?? 0
        let targetX = max(0, min(contentWidth, locationX - offset))
        let frame = Int((targetX / max(contentWidth, 1) * CGFloat(max(totalFrames, 1))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }
}

struct SubtitleBoundaryArrowShape: Shape {
    let edge: SubtitleBoundaryEdge

    func path(in rect: CGRect) -> Path {
        let centerY = rect.midY
        let headX = edge == .start ? rect.minX : rect.maxX
        let neckX = edge == .start
            ? rect.minX + rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
            : rect.maxX - rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
        let tailX = edge == .start ? rect.maxX : rect.minX
        let pointTopY = rect.minY
        let pointBottomY = rect.maxY
        let shaftTopY = centerY - rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
        let shaftBottomY = centerY + rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio

        let v0 = CGPoint(x: headX, y: centerY)
        let v1 = CGPoint(x: neckX, y: pointTopY)
        let v2 = CGPoint(x: neckX, y: shaftTopY)
        let v3 = CGPoint(x: tailX, y: shaftTopY)
        let v4 = CGPoint(x: tailX, y: shaftBottomY)
        let v5 = CGPoint(x: neckX, y: shaftBottomY)
        let v6 = CGPoint(x: neckX, y: pointBottomY)

        var path = Path()
        let r: CGFloat = 1.2

        path.move(to: CGPoint(x: (headX + neckX) / 2, y: (centerY + pointTopY) / 2))
        path.addArc(tangent1End: v1, tangent2End: v2, radius: r)
        path.addArc(tangent1End: v2, tangent2End: v3, radius: r)
        path.addArc(tangent1End: v3, tangent2End: v4, radius: r)
        path.addArc(tangent1End: v4, tangent2End: v5, radius: r)
        path.addArc(tangent1End: v5, tangent2End: v6, radius: r)
        path.addArc(tangent1End: v6, tangent2End: v0, radius: r)
        path.addArc(tangent1End: v0, tangent2End: v1, radius: r)
        path.closeSubpath()
        return path
    }
}

struct DiamondHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let isSelectedSegment: Bool
    let isMergePreviewActive: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    let totalFrames: Int
    let onBeginDrag: () -> Void
    let onDragChanged: (Int) -> Void
    let onDragEnded: (Int) -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false

    var body: some View {
        DesktopLikeDiamondView(visualState: diamondVisualState)
            .frame(width: 18, height: 18)
            .scaleEffect(CGFloat(diamondVisualState.scale))
            .shadow(
                color: Color(diamondVisualState.fill).opacity(diamondShadowOpacity),
                radius: diamondShadowRadius
            )
            .frame(
                width: BoundaryHandleInteractionTuning.touchTargetSize,
                height: BoundaryHandleInteractionTuning.touchTargetSize
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
            .highPriorityGesture(dragGesture)
            .accessibilityLabel(edge == .start ? "Start diamond handle" : "End diamond handle")
            .accessibilityValue(diamondVisualState.accessibilityValue)
            .accessibilityIdentifier(edge == .start ? "handle.diamond.start" : "handle.diamond.end")
            .onDisappear {
                resetInteractionState()
            }
    }

    private var isInteractionActive: Bool {
        isHovered || isTouchActive || isReleaseGraceActive || isMergePreviewActive
    }

    private var diamondVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: isSelectedSegment,
            isMergePreviewActive: isMergePreviewActive
        )
    }

    private var diamondShadowOpacity: Double {
        if isMergePreviewActive {
            return 0.76
        }
        return isInteractionActive || isSelectedSegment ? 0.28 : 0
    }

    private var diamondShadowRadius: CGFloat {
        if isMergePreviewActive {
            return 8
        }
        return isInteractionActive || isSelectedSegment ? 3 : 0
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: BoundaryHandleInteractionTuning.dragMinimumDistance,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .onChanged { value in
                if dragTouchOffsetX == nil {
                    dragTouchOffsetX = value.startLocation.x - originX
                    beginTouchFeedback()
                    onBeginDrag()
                }
                onDragChanged(targetFrame(locationX: value.location.x))
            }
            .onEnded { value in
                onDragEnded(targetFrame(locationX: value.location.x))
                dragTouchOffsetX = nil
                endTouchFeedbackWithGrace()
            }
    }

    private func resetInteractionState() {
        dragTouchOffsetX = nil
        isTouchActive = false
        isReleaseGraceActive = false
        releaseGraceToken = UUID()
        isHovered = false
    }

    private func beginTouchFeedback() {
        releaseGraceToken = UUID()
        isReleaseGraceActive = false
        isTouchActive = true
    }

    private func endTouchFeedbackWithGrace() {
        isTouchActive = false
        isReleaseGraceActive = true
        let token = UUID()
        releaseGraceToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + BoundaryHandleInteractionTuning.releaseGraceDuration) {
            guard releaseGraceToken == token else { return }
            isReleaseGraceActive = false
        }
    }

    private func targetFrame(locationX: CGFloat) -> Int {
        let offset = dragTouchOffsetX ?? 0
        let targetX = max(0, min(contentWidth, locationX - offset))
        let frame = Int((targetX / max(contentWidth, 1) * CGFloat(max(totalFrames, 1))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }
}

enum BoundaryHandleInteractionTuning {
    static let maxVisibleDurationForArrows: TimeInterval = 60
    static let touchTargetSize: CGFloat = 52
    static let diamondWidgetCenterY: CGFloat = touchTargetSize / 2
    static let arrowVisibleWidth: CGFloat = SubtitleBoundaryArrowMetrics.visibleWidth
    static let arrowVisibleHeight: CGFloat = SubtitleBoundaryArrowMetrics.visibleHeight
    static let arrowInteriorInset: CGFloat = 6
    static let arrowStackOffset: CGFloat = 12
    static let arrowStackShiftX: CGFloat = 8
    static let dragMinimumDistance: CGFloat = 3
    static let releaseGraceDuration: TimeInterval = 0.18
    static let mergeProposalPauseDuration: TimeInterval = 0.60
    static let mergeProposalPauseSnapDistance: Int = 4
}

struct DesktopLikeDiamondView: View {
    let visualState: SubtitleBoundaryHandleVisualState

    var body: some View {
        ZStack {
            DiamondShape()
                .fill(Color(visualState.fill).opacity(visualState.fill == .fluorescentRed ? 0.7 : 1.0))
                .overlay(
                    DiamondShape()
                        .stroke(Color.black.opacity(0.94), lineWidth: visualState.isHighlighted ? 1.8 : 1.2)
                )
            Rectangle()
                .fill(Color.black.opacity(0.82))
                .frame(width: 8, height: 1)
        }
    }
}

private extension Color {
    init(_ rgb: SubtitleBoundaryHandleRGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}
