import SwiftUI

nonisolated enum EditorLayoutLHandleTouchTarget {
    static let topmostZIndex: Double = 10_000
    static let landscapeEditingDragSensitivity: CGFloat = 1.55
    static let nearbyNoStealMargin: CGFloat = 28
    static let invisibleHitAreaOpacity = 0.011
    static let visibleSize = CGSize(
        width: EditorLayoutSplitHandleMetrics.handleSize,
        height: EditorLayoutSplitHandleMetrics.handleSize
    )
    static let visibleCornerPoint = CGPoint(x: 6, y: 24)
    static let normalSize = CGSize(width: 44, height: 44)
    static let landscapeEditingSize = CGSize(width: 96, height: 96)
    static let landscapeEditingCornerPoint = CGPoint(x: 24, y: 24)

    // The edit-mode handle is mirrored into a bottom-right ㄴ shape. Its
    // visible corner is already local (24, 24), matching the enlarged touch
    // target's canonical corner without the legacy bottom-left offset.
    static let landscapeEditingVisibleOffset = CGSize.zero

    static func normalFrame(at origin: CGPoint) -> CGRect {
        CGRect(origin: origin, size: normalSize)
    }

    static func landscapeEditingFrame(
        anchoredAt visibleCorner: CGPoint,
        containerSize: CGSize
    ) -> CGRect {
        let maxX = max(0, containerSize.width - landscapeEditingSize.width)
        let maxY = max(0, containerSize.height - landscapeEditingSize.height)
        let origin = CGPoint(
            x: min(max(0, visibleCorner.x - landscapeEditingCornerPoint.x), maxX),
            y: min(max(0, visibleCorner.y - landscapeEditingCornerPoint.y), maxY)
        )
        return CGRect(origin: origin, size: landscapeEditingSize)
    }

    static func landscapeEditingVisibleCorner(videoFrame: CGRect) -> CGPoint {
        CGPoint(
            x: videoFrame.maxX,
            y: videoFrame.maxY
        )
    }

    static func visibleFrame(inTouchTargetFrame frame: CGRect, visibleOffset: CGSize = .zero) -> CGRect {
        CGRect(
            x: frame.minX + visibleOffset.width,
            y: frame.minY + visibleOffset.height,
            width: visibleSize.width,
            height: visibleSize.height
        )
    }

    static func visibleCorner(inTouchTargetFrame frame: CGRect, visibleOffset: CGSize = .zero) -> CGPoint {
        let visibleFrame = visibleFrame(inTouchTargetFrame: frame, visibleOffset: visibleOffset)
        return CGPoint(
            x: visibleFrame.minX + visibleCornerPoint.x,
            y: visibleFrame.minY + visibleCornerPoint.y
        )
    }

    static func verticalStrokeProbePoint(inTouchTargetFrame frame: CGRect, visibleOffset: CGSize = .zero) -> CGPoint {
        let corner = visibleCorner(inTouchTargetFrame: frame, visibleOffset: visibleOffset)
        return CGPoint(x: corner.x, y: corner.y - 16)
    }

    static func horizontalStrokeProbePoint(inTouchTargetFrame frame: CGRect, visibleOffset: CGSize = .zero) -> CGPoint {
        let corner = visibleCorner(inTouchTargetFrame: frame, visibleOffset: visibleOffset)
        return CGPoint(x: corner.x + 16, y: corner.y)
    }

    static func outsideLeadingNoStealProbePoint(inTouchTargetFrame frame: CGRect) -> CGPoint {
        CGPoint(x: frame.minX - nearbyNoStealMargin, y: frame.midY)
    }

    static func outsideTrailingNoStealProbePoint(inTouchTargetFrame frame: CGRect) -> CGPoint {
        CGPoint(x: frame.maxX + nearbyNoStealMargin, y: frame.midY)
    }

    static func landscapeEditingTargetVideoStartX(
        startVideoStartX: CGFloat,
        translationX: CGFloat,
        frameWidth: CGFloat
    ) -> CGFloat {
        let percentDelta = ((translationX * landscapeEditingDragSensitivity) / max(1, frameWidth)) * 100
        return startVideoStartX + percentDelta
    }
}

struct EditorLayoutSplitHandleLayer: View {
    let layout: EditorPadLandscapeLayout
    let topReservedHeight: CGFloat
    let isEditing: Bool
    // The canvas-settings popup opens over the video player's bottom-left
    // corner; the L-handle rides a .overlay layer that no inner zIndex can
    // sink below the popup, so it hides while the popup is open (owner).
    var hidesCornerHandle: Bool = false
    let onPreferenceChanged: (EditorWidgetLayoutPreference?) -> Void

    @State private var dragStartSubtitleWidth: CGFloat?
    @State private var dragStartTopHeight: CGFloat?
    @State private var isDragActive = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !isEditing, !hidesCornerHandle {
                cornerHandleView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
    }

    private var cornerHandleView: some View {
        let videoPlayerMinX = layout.topHorizontalInset + layout.subtitleWidth + layout.splitHandleReservedWidth
        let videoPlayerMaxY = layout.topHeight + topReservedHeight

        return LShapeHandle(isActive: isDragActive)
            .colorMultiply(
                editorInterfaceSettings.whiteModeEnabled
                    ? Color(red: 0.12, green: 0.15, blue: 0.19)
                    : Color.white
            )
            .shadow(color: Color.black.opacity(0.48), radius: 5, x: -1, y: 1)
            .frame(
                width: EditorLayoutLHandleTouchTarget.normalSize.width,
                height: EditorLayoutLHandleTouchTarget.normalSize.height,
                alignment: .topLeading
            )
            .contentShape(Rectangle())
            .offset(
                x: videoPlayerMinX - EditorLayoutSplitHandleMetrics.cornerHandleOutwardShiftX,
                y: videoPlayerMaxY - EditorLayoutSplitHandleMetrics.cornerHandleOutwardShiftY
            )
            .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                appUILocalization.text(
                    AppUIStrings.editorLayoutVerticalResizeHandleTitle
                )
            )
            .accessibilityHint(
                appUILocalization.text(
                    "Drag the bottom-left corner to resize subtitle and video panels simultaneously"
                )
            )
            .accessibilityIdentifier("handle.editor_layout.corner")
            .highPriorityGesture(
                TapGesture(count: 2)
                    .onEnded {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                            onPreferenceChanged(nil)
                        }
                    }
            )
            .highPriorityGesture(cornerDragGesture, including: .all)
    }

    private var cornerDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let isStarting = dragStartSubtitleWidth == nil && dragStartTopHeight == nil
                if !isDragActive {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDragActive = true
                    }
                }
                if dragStartSubtitleWidth == nil {
                    dragStartSubtitleWidth = layout.subtitleWidth
                }
                if dragStartTopHeight == nil {
                    dragStartTopHeight = layout.topHeight
                }
                if isStarting {
                    logEditorLayoutLHandleDrag(
                        phase: "began",
                        mode: "normal",
                        hitTarget: "corner",
                        translation: value.translation,
                        layout: layout
                    )
                }

                let initialWidth = dragStartSubtitleWidth ?? layout.subtitleWidth
                let initialHeight = dragStartTopHeight ?? layout.topHeight
                let preference = layout.preferenceForCornerHandleDrag(
                    startSubtitleWidth: initialWidth,
                    startTopHeight: initialHeight,
                    translation: value.translation
                )
                onPreferenceChanged(preference)
            }
            .onEnded { value in
                logEditorLayoutLHandleDrag(
                    phase: "ended",
                    mode: "normal",
                    hitTarget: "corner",
                    translation: value.translation,
                    layout: layout
                )
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isDragActive = false
                }
                dragStartSubtitleWidth = nil
                dragStartTopHeight = nil
            }
    }
}

/// One non-interactive chrome layer owns the pad-landscape subtitle/video
/// boundaries. The center divider begins below the shared top menu bar, so the
/// status/menu chrome stays continuous while the two panel bodies remain
/// visually separated. The horizontal rule uses the same palette and thickness.
struct EditorPanelBoundaryLayer: View {
    let layout: EditorPadLandscapeLayout
    let topReservedHeight: CGFloat
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.topMenuBarBackground)
                    .frame(height: min(EditorTopChromePresentation.topMenuBarHeight, layout.topHeight))
                Rectangle()
                    .fill(editorInterfaceSettings.palette.panelBackground)
            }
            .frame(
                width: layout.splitHandleReservedWidth,
                height: layout.topHeight
            )
            .offset(
                x: layout.topHorizontalInset + layout.subtitleWidth,
                y: topReservedHeight
            )

            Rectangle()
                .fill(editorInterfaceSettings.palette.divider)
                .frame(
                    width: EditorTopChromePresentation.interWidgetDividerThickness,
                    height: max(
                        0,
                        layout.verticalSplitY - EditorTopChromePresentation.topMenuBarHeight
                    )
                )
                .offset(
                    x: layout.horizontalSplitX
                        - EditorTopChromePresentation.interWidgetDividerThickness / 2,
                    y: topReservedHeight + EditorTopChromePresentation.topMenuBarHeight
                )

            Rectangle()
                .fill(editorInterfaceSettings.palette.divider)
                .frame(
                    width: layout.canvasSize.width,
                    height: EditorTopChromePresentation.interWidgetDividerThickness
                )
                .offset(
                    x: 0,
                    y: topReservedHeight + layout.verticalSplitY
                        - EditorTopChromePresentation.interWidgetDividerThickness / 2
                )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct EditorLayoutEditingBottomLeftHandleView: View {
    let layout: EditorPadLandscapeLayout
    let onPreferenceChanged: (EditorWidgetLayoutPreference?) -> Void

    @State private var dragStartSubtitleWidth: CGFloat?
    @State private var isDragActive = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        LShapeHandle(isActive: isDragActive)
            .colorMultiply(
                editorInterfaceSettings.whiteModeEnabled
                    ? Color(red: 0.12, green: 0.15, blue: 0.19)
                    : Color.white
            )
            .shadow(color: Color.black.opacity(0.48), radius: 5, x: -1, y: 1)
            .offset(EditorLayoutLHandleTouchTarget.landscapeEditingVisibleOffset)
            .frame(
                width: EditorLayoutLHandleTouchTarget.landscapeEditingSize.width,
                height: EditorLayoutLHandleTouchTarget.landscapeEditingSize.height,
                alignment: .topLeading
            )
            .background(Color.black.opacity(0.001))
            .contentShape(Rectangle())
            .zIndex(EditorLayoutLHandleTouchTarget.topmostZIndex)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                appUILocalization.text(
                    AppUIStrings.editorLayoutVerticalResizeHandleTitle
                )
            )
            .accessibilityHint(
                appUILocalization.text(
                    "Drag horizontally to resize the timeline and video panels"
                )
            )
            .accessibilityIdentifier("handle.editor_layout.editing_bottom_left")
            .highPriorityGesture(cornerDragGesture, including: .all)
    }

    private var cornerDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                let isStarting = dragStartSubtitleWidth == nil
                if !isDragActive {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDragActive = true
                    }
                }
                if isStarting {
                    logEditorLayoutLHandleDrag(
                        phase: "began",
                        mode: "editing",
                        hitTarget: "bottom_left",
                        translation: CGSize(width: value.translation.width, height: 0),
                        layout: layout,
                        touchTargetSize: EditorLayoutLHandleTouchTarget.landscapeEditingSize
                    )
                }
                handleDragChanged(translationX: value.translation.width)
            }
            .onEnded { value in
                logEditorLayoutLHandleDrag(
                    phase: "ended",
                    mode: "editing",
                    hitTarget: "bottom_left",
                    translation: CGSize(width: value.translation.width, height: 0),
                    layout: layout,
                    touchTargetSize: EditorLayoutLHandleTouchTarget.landscapeEditingSize
                )
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isDragActive = false
                }
                dragStartSubtitleWidth = nil
            }
    }

    private func handleDragChanged(translationX: CGFloat) {
        if dragStartSubtitleWidth == nil {
            dragStartSubtitleWidth = layout.subtitleWidth
        }
        let preference = layout.preferenceForHorizontalWidthDrag(
            startSubtitleWidth: dragStartSubtitleWidth ?? layout.subtitleWidth,
            translationX: translationX
        )
        onPreferenceChanged(preference)
    }
}

private func logEditorLayoutLHandleDrag(
    phase: String,
    mode: String,
    hitTarget: String,
    translation: CGSize,
    layout: EditorPadLandscapeLayout,
    touchTargetSize: CGSize = EditorLayoutLHandleTouchTarget.normalSize
) {
    AutomationLogger.shared.log(
        "editor_layout_l_handle_drag",
        fields: [
            "phase": .string(phase),
            "mode": .string(mode),
            "touch_source": .string("l_handle"),
            "hit_target": .string(hitTarget),
            "translation_x": .double(Double(translation.width)),
            "translation_y": .double(Double(translation.height)),
            "subtitle_width": .double(Double(layout.subtitleWidth)),
            "top_height": .double(Double(layout.topHeight)),
            "video_width": .double(Double(layout.videoWidth)),
            "touch_target_width": .double(Double(touchTargetSize.width)),
            "touch_target_height": .double(Double(touchTargetSize.height)),
            "topmost_z_index": .double(EditorLayoutLHandleTouchTarget.topmostZIndex),
            "hit_test_priority": .string("frontmost_l_handle")
        ]
    )
}

struct LShapeHandle: View {
    let isActive: Bool
    var isMirrored = false

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Path { path in
            let verticalX: CGFloat = isMirrored ? 24 : 6
            let horizontalEndX: CGFloat = isMirrored ? 6 : 24
            path.move(to: CGPoint(x: verticalX, y: 6))
            path.addLine(to: CGPoint(x: verticalX, y: 24))
            path.addLine(to: CGPoint(x: horizontalEndX, y: 24))
        }
        .stroke(
            isActive ? editorInterfaceSettings.palette.infoAccentColor : Color.white.opacity(0.85),
            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        )
        .frame(width: 30, height: 30)
        .background(
            Color.black.opacity(0.01) // Invisible background to ensure a reliable touch target inside the 30x30 frame
        )
    }
}
