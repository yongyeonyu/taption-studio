import SwiftUI

struct EditorLayoutSplitHandleLayer: View {
    let layout: EditorPadLandscapeLayout
    let topReservedHeight: CGFloat
    let isEditing: Bool
    let onPreferenceChanged: (EditorWidgetLayoutPreference?) -> Void

    @State private var dragStartSubtitleWidth: CGFloat?
    @State private var dragStartTopHeight: CGFloat?
    @State private var isDragActive = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            if !isEditing {
                cornerHandleView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .zIndex(160)
    }

    private var cornerHandleView: some View {
        let videoPlayerMinX = layout.topHorizontalInset + layout.subtitleWidth + layout.splitHandleReservedWidth
        let videoPlayerMaxY = layout.topHeight + topReservedHeight

        return LShapeHandle(isActive: isDragActive)
            .shadow(color: Color.black.opacity(0.48), radius: 5, x: -1, y: 1)
            .offset(
                x: videoPlayerMinX,
                y: videoPlayerMaxY - 30
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppUIStrings.editorLayoutVerticalResizeHandleTitle)
            .accessibilityHint("Drag the bottom-left corner to resize subtitle and video panels simultaneously")
            .accessibilityIdentifier("handle.editor_layout.corner")
            .highPriorityGesture(
                TapGesture(count: 2)
                    .onEnded {
                        withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                            onPreferenceChanged(nil)
                        }
                    }
            )
            .gesture(cornerDragGesture)
    }

    private var cornerDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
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

                let initialWidth = dragStartSubtitleWidth ?? layout.subtitleWidth
                let initialHeight = dragStartTopHeight ?? layout.topHeight

                let targetWidth = initialWidth + value.translation.width
                let targetHeight = initialHeight + value.translation.height

                let clampedWidth = min(max(targetWidth, layout.minSubtitleWidth), layout.maxSubtitleWidth)
                let clampedHeight = min(max(targetHeight, layout.minTopHeight), layout.maxTopHeight)

                let preference = EditorWidgetLayoutPreference(
                    subtitleWidthFraction: Double(clampedWidth / max(1, layout.topContentWidth)),
                    topHeightFraction: Double(clampedHeight / max(1, layout.canvasSize.height))
                )
                onPreferenceChanged(preference)
            }
            .onEnded { _ in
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

struct EditorLayoutEditingBottomLeftHandleView: View {
    let layout: EditorPadLandscapeLayout
    let onPreferenceChanged: (EditorWidgetLayoutPreference?) -> Void

    @State private var dragStartSubtitleWidth: CGFloat?
    @State private var isDragActive = false

    var body: some View {
        LShapeHandle(isActive: isDragActive)
            .shadow(color: Color.black.opacity(0.48), radius: 5, x: -1, y: 1)
            .frame(
                width: EditorLayoutSplitHandleMetrics.handleSize + 8,
                height: EditorLayoutSplitHandleMetrics.handleSize + 8,
                alignment: .topLeading
            )
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppUIStrings.editorLayoutVerticalResizeHandleTitle)
            .accessibilityHint("Drag horizontally to resize the timeline and video panels")
            .accessibilityIdentifier("handle.editor_layout.editing_bottom_left")
            .gesture(cornerDragGesture)
    }

    private var cornerDragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if !isDragActive {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isDragActive = true
                    }
                }
                handleDragChanged(translationX: value.translation.width)
            }
            .onEnded { _ in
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

struct LShapeHandle: View {
    let isActive: Bool

    var body: some View {
        Path { path in
            // Start at top of the 'ㄴ' (local y=6, x=6)
            path.move(to: CGPoint(x: 6, y: 6))
            // Line down to bottom-left corner (local y=24, x=6)
            path.addLine(to: CGPoint(x: 6, y: 24))
            // Line right to bottom of the 'ㄴ' (local y=24, x=24)
            path.addLine(to: CGPoint(x: 24, y: 24))
        }
        .stroke(
            isActive ? Color(red: 0, green: 200/255, blue: 1.0) : Color.white.opacity(0.85),
            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        )
        .frame(width: 30, height: 30)
        .background(
            Color.black.opacity(0.01) // Invisible background to ensure a reliable touch target inside the 30x30 frame
        )
    }
}
