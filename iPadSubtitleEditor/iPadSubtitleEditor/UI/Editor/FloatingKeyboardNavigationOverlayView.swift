import SwiftUI

struct FloatingKeyboardNavigationOverlayView: View {
    @Binding var center: CGPoint

    let mode: KeyboardNavigationOverlayMode
    let clampCenter: (CGPoint) -> CGPoint
    let onDirectionalControlTouchBegan: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void

    @State private var dragOrigin: CGPoint?
    @State private var localCenter: CGPoint = .zero
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            // Invisible background to catch drags from empty space
            Circle()
                .fill(Color.black.opacity(0.001))
                .frame(width: overlaySize.width, height: overlaySize.height)
                .gesture(dragGesture)

            button(
                systemName: "arrow.up",
                accessibilityIdentifier: "button.keyboard_navigation.up",
                accessibilityLabel: AppUIStrings.keyboardNavigationUpTitle,
                isEnabled: mode.supportsVerticalNavigation,
                action: onMoveUp
            )
            .position(x: overlaySize.width / 2, y: arrowRadius)

            button(
                systemName: "arrow.down",
                accessibilityIdentifier: "button.keyboard_navigation.down",
                accessibilityLabel: AppUIStrings.keyboardNavigationDownTitle,
                isEnabled: mode.supportsVerticalNavigation,
                action: onMoveDown
            )
            .position(x: overlaySize.width / 2, y: overlaySize.height - arrowRadius)

            button(
                systemName: "arrow.left",
                accessibilityIdentifier: "button.keyboard_navigation.left",
                accessibilityLabel: AppUIStrings.keyboardNavigationLeftTitle,
                isEnabled: true,
                action: onMoveLeft
            )
            .position(x: arrowRadius, y: overlaySize.height / 2)

            button(
                systemName: "arrow.right",
                accessibilityIdentifier: "button.keyboard_navigation.right",
                accessibilityLabel: AppUIStrings.keyboardNavigationRightTitle,
                isEnabled: true,
                action: onMoveRight
            )
            .position(x: overlaySize.width - arrowRadius, y: overlaySize.height / 2)

            Circle()
                .fill(centerFillColor)
                .overlay(
                    Circle()
                        .stroke(centerStrokeColor, lineWidth: 1.5)
                )
                .frame(width: KeyboardNavigationOverlayPolicy.centerDiameter, height: KeyboardNavigationOverlayPolicy.centerDiameter)
                .overlay(
                    Image(systemName: "circle.grid.2x2.fill")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(centerIconColor)
                )
                .gesture(dragGesture)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(AppUIStrings.keyboardNavigationMoveHandleTitle)
                .accessibilityIdentifier("handle.keyboard_navigation.move")
                .position(x: overlaySize.width / 2, y: overlaySize.height / 2)
        }
        .frame(width: overlaySize.width, height: overlaySize.height)
        .position(localCenter)
        .onAppear {
            localCenter = center
        }
        .onChange(of: center) { _, newValue in
            if dragOrigin == nil {
                localCenter = newValue
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppUIStrings.keyboardNavigationPanelTitle)
        .accessibilityIdentifier("panel.keyboard_navigation")
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if dragOrigin == nil {
                    dragOrigin = localCenter
                }
                guard let dragOrigin else { return }
                let target = clampCenter(
                    CGPoint(
                        x: dragOrigin.x + value.translation.width,
                        y: dragOrigin.y + value.translation.height
                    )
                )
                guard
                    abs(localCenter.x - target.x) >= KeyboardNavigationOverlayPolicy.dragUpdateMinimumDelta
                        || abs(localCenter.y - target.y) >= KeyboardNavigationOverlayPolicy.dragUpdateMinimumDelta
                else {
                    return
                }
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    localCenter = target
                }
            }
            .onEnded { _ in
                dragOrigin = nil
                center = localCenter
            }
    }

    private var overlaySize: CGSize {
        KeyboardNavigationOverlayPolicy.overlaySize
    }

    private var arrowRadius: CGFloat {
        KeyboardNavigationOverlayPolicy.arrowDiameter / 2
    }

    private var enabledArrowFillColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.white.opacity(0.58)
            : Color.white.opacity(0.50)
    }

    private var enabledArrowStrokeColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.white.opacity(0.80)
            : Color.white.opacity(0.66)
    }

    private var enabledArrowIconColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.white.opacity(0.96)
            : Color.white.opacity(0.92)
    }

    private var disabledArrowFillColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.gray.opacity(0.28)
            : Color.gray.opacity(0.34)
    }

    private var disabledArrowStrokeColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.gray.opacity(0.52)
            : Color.gray.opacity(0.62)
    }

    private var disabledArrowIconColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.gray.opacity(0.78)
            : Color.gray.opacity(0.70)
    }

    private var centerFillColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.white.opacity(0.46)
            : Color.white.opacity(0.40)
    }

    private var centerStrokeColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.white.opacity(0.78)
            : Color.white.opacity(0.68)
    }

    private var centerIconColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? Color.white.opacity(0.96)
            : Color.white.opacity(0.88)
    }

    @ViewBuilder
    private func button(
        systemName: String,
        accessibilityIdentifier: String,
        accessibilityLabel: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        DirectionalKeyboardNavigationButton(
            systemName: systemName,
            isEnabled: isEnabled,
            fillColor: isEnabled ? enabledArrowFillColor : disabledArrowFillColor,
            strokeColor: isEnabled ? enabledArrowStrokeColor : disabledArrowStrokeColor,
            iconColor: isEnabled ? enabledArrowIconColor : disabledArrowIconColor,
            onTouchBegan: onDirectionalControlTouchBegan,
            onActivate: action
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct DirectionalKeyboardNavigationButton: View {
    let systemName: String
    let isEnabled: Bool
    let fillColor: Color
    let strokeColor: Color
    let iconColor: Color
    let onTouchBegan: () -> Void
    let onActivate: () -> Void

    @State private var didBeginTouch = false

    var body: some View {
        Circle()
            .fill(fillColor)
            .overlay(
                Circle()
                    .stroke(strokeColor, lineWidth: 1.5)
            )
            .frame(width: KeyboardNavigationOverlayPolicy.arrowDiameter, height: KeyboardNavigationOverlayPolicy.arrowDiameter)
            .overlay(
                Image(systemName: systemName)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(iconColor)
            )
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard isEnabled, !didBeginTouch else { return }
                        didBeginTouch = true
                        onTouchBegan()
                    }
                    .onEnded { _ in
                        defer { didBeginTouch = false }
                        guard isEnabled else { return }
                        onActivate()
                    }
            )
    }
}
