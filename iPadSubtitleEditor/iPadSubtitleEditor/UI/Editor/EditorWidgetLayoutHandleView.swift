import SwiftUI

struct EditorLayoutSplitHandleLayer: View {
    let layout: EditorPadLandscapeLayout
    let onPreferenceChanged: (EditorWidgetLayoutPreference) -> Void

    @State private var verticalDragOriginY: CGFloat?
    @State private var isVerticalHandleActive = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            verticalHandleView
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var verticalHandleView: some View {
        let visualState = EditorLayoutSplitHandleVisualPolicy.resolve(isActive: isVerticalHandleActive)
        return RoundedRectangle(cornerRadius: 4)
            .fill(visualState.fillColor)
            .frame(
                width: EditorLayoutSplitHandleMetrics.horizontalHandleLength,
                height: EditorLayoutSplitHandleMetrics.thickness
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(visualState.strokeColor, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.32), radius: 6, x: 0, y: 2)
            .contentShape(Rectangle())
            .offset(
                x: layout.verticalHandleFrame.minX,
                y: layout.verticalHandleFrame.minY
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppUIStrings.editorLayoutVerticalResizeHandleTitle)
            .accessibilityHint(AppUIStrings.editorLayoutVerticalResizeHandleHint)
            .accessibilityValue(visualState.accessibilityValue)
            .accessibilityIdentifier("handle.editor_layout.vertical")
            .gesture(verticalHandleGesture)
    }

    private var verticalHandleGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if !isVerticalHandleActive {
                    var transaction = Transaction(animation: nil)
                    transaction.disablesAnimations = true
                    withTransaction(transaction) {
                        isVerticalHandleActive = true
                    }
                }
                if verticalDragOriginY == nil {
                    verticalDragOriginY = layout.verticalHandleCenter.y
                }
                let originY = verticalDragOriginY ?? layout.verticalHandleCenter.y
                let targetY = originY + value.translation.height
                onPreferenceChanged(layout.preference(forVerticalHandleCenterY: targetY))
            }
            .onEnded { _ in
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    isVerticalHandleActive = false
                }
                verticalDragOriginY = nil
            }
    }
}

struct EditorLayoutSplitHandleVisualState: Equatable {
    let fillRed: Double
    let fillGreen: Double
    let fillBlue: Double
    let strokeOpacity: Double
    let accessibilityValue: String

    var fillColor: Color {
        Color(red: fillRed, green: fillGreen, blue: fillBlue)
    }

    var strokeColor: Color {
        Color.white.opacity(strokeOpacity)
    }
}

enum EditorLayoutSplitHandleVisualPolicy {
    static func resolve(isActive: Bool) -> EditorLayoutSplitHandleVisualState {
        if isActive {
            return EditorLayoutSplitHandleVisualState(
                fillRed: 196.0 / 255.0,
                fillGreen: 96.0 / 255.0,
                fillBlue: 1.0,
                strokeOpacity: 0.64,
                accessibilityValue: "active"
            )
        }
        return EditorLayoutSplitHandleVisualState(
            fillRed: 0.36,
            fillGreen: 0.38,
            fillBlue: 0.41,
            strokeOpacity: 0.22,
            accessibilityValue: "idle"
        )
    }
}
