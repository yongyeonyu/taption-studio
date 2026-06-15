import SwiftUI

struct FloatingKeyboardNavigationOverlayView: View {
    @Binding var center: CGPoint

    let mode: KeyboardNavigationOverlayMode
    let clampCenter: (CGPoint) -> CGPoint
    let onDirectionalControlTouchBegan: () -> Void
    let onDirectionalControlTouchEnded: () -> Void
    let allowsPositionDrag: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void
    let onMoveToPreviousSegment: () -> Void
    let onMoveToNextSegment: () -> Void

    @State private var dragOrigin: CGPoint?
    @State private var localCenter: CGPoint = .zero
    @State private var isMoveArmed = false
    @State private var isLocked = true
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            // Invisible background to catch intentional moves from empty space.
            Circle()
                .fill(Color.black.opacity(0.001))
                .frame(width: overlaySize.width, height: overlaySize.height)
                .gesture(backgroundGesture)

            ForEach(controlPlacements, id: \.kind) { placement in
                controlButton(for: placement.kind)
                    .position(placement.center)
            }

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
                .gesture(centerGesture)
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

    private var centerGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if isLocked || !allowsPositionDrag { return }
                if dragOrigin == nil {
                    dragOrigin = localCenter
                    isMoveArmed = true
                }
                updateMove(translation: value.translation)
            }
            .onEnded { value in
                guard allowsPositionDrag else {
                    resetMoveState()
                    onDirectionalControlTouchEnded()
                    return
                }
                let magnitude = sqrt(value.translation.width * value.translation.width + value.translation.height * value.translation.height)
                if magnitude < 5 {
                    isLocked.toggle()
                } else if !isLocked {
                    if dragOrigin != nil {
                        updateMove(translation: value.translation)
                        center = localCenter
                    }
                }
                resetMoveState()
                onDirectionalControlTouchEnded()
            }
    }

    private var backgroundGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                if isLocked || !allowsPositionDrag { return }
                if dragOrigin == nil {
                    dragOrigin = localCenter
                    isMoveArmed = true
                }
                updateMove(translation: value.translation)
            }
            .onEnded { value in
                guard allowsPositionDrag else {
                    resetMoveState()
                    onDirectionalControlTouchEnded()
                    return
                }
                if !isLocked && dragOrigin != nil {
                    updateMove(translation: value.translation)
                    center = localCenter
                }
                resetMoveState()
                onDirectionalControlTouchEnded()
            }
    }

    private func armMoveIfNeeded() {
        if dragOrigin == nil {
            dragOrigin = localCenter
        }
        guard !isMoveArmed else { return }
        isMoveArmed = true
    }

    private func updateMove(translation: CGSize) {
        guard let dragOrigin else { return }
        let target = clampCenter(
            CGPoint(
                x: dragOrigin.x + translation.width,
                y: dragOrigin.y + translation.height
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

    private func resetMoveState() {
        dragOrigin = nil
        isMoveArmed = false
    }

    private var overlaySize: CGSize {
        KeyboardNavigationOverlayPolicy.overlaySize
    }

    private var enabledArrowFillColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayEnabledFill
    }

    private var enabledArrowStrokeColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayEnabledStroke
    }

    private var enabledArrowIconColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayEnabledIcon
    }

    private var disabledArrowFillColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayDisabledFill
    }

    private var disabledArrowStrokeColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayDisabledStroke
    }

    private var disabledArrowIconColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayDisabledIcon
    }

    private var centerFillColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayCenterFill
    }

    private var centerStrokeColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayCenterStroke
    }

    private var centerIconColor: Color {
        isLocked || !allowsPositionDrag
            ? editorInterfaceSettings.palette.keyboardOverlayMoveArmedCenterIcon
            : editorInterfaceSettings.palette.keyboardOverlayCenterIcon
    }

    private var controlPlacements: [KeyboardNavigationOverlayPolicy.ControlPlacement] {
        KeyboardNavigationOverlayPolicy.controlPlacements(for: mode, overlaySize: overlaySize)
    }

    @ViewBuilder
    private func controlButton(for kind: KeyboardNavigationOverlayPolicy.ControlKind) -> some View {
        let descriptor = controlDescriptor(for: kind)
        DirectionalKeyboardNavigationButton(
            content: descriptor.content,
            isEnabled: descriptor.isEnabled,
            fillColor: descriptor.isEnabled ? enabledArrowFillColor : disabledArrowFillColor,
            strokeColor: descriptor.isEnabled ? enabledArrowStrokeColor : disabledArrowStrokeColor,
            iconColor: descriptor.isEnabled ? enabledArrowIconColor : disabledArrowIconColor,
            onTouchBegan: onDirectionalControlTouchBegan,
            onTouchEnded: onDirectionalControlTouchEnded,
            onActivate: descriptor.action
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(descriptor.accessibilityLabel)
        .accessibilityIdentifier(descriptor.accessibilityIdentifier)
    }

    private func controlDescriptor(
        for kind: KeyboardNavigationOverlayPolicy.ControlKind
    ) -> KeyboardNavigationControlDescriptor {
        switch kind {
        case .up:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.up"),
                accessibilityIdentifier: "button.keyboard_navigation.up",
                accessibilityLabel: AppUIStrings.keyboardNavigationUpTitle,
                isEnabled: mode.supportsVerticalNavigation,
                action: onMoveUp
            )
        case .down:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.down"),
                accessibilityIdentifier: "button.keyboard_navigation.down",
                accessibilityLabel: AppUIStrings.keyboardNavigationDownTitle,
                isEnabled: mode.supportsVerticalNavigation,
                action: onMoveDown
            )
        case .left:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.left"),
                accessibilityIdentifier: "button.keyboard_navigation.left",
                accessibilityLabel: AppUIStrings.keyboardNavigationLeftTitle,
                isEnabled: true,
                action: onMoveLeft
            )
        case .right:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.right"),
                accessibilityIdentifier: "button.keyboard_navigation.right",
                accessibilityLabel: AppUIStrings.keyboardNavigationRightTitle,
                isEnabled: true,
                action: onMoveRight
            )
        case .previousSegment:
            return KeyboardNavigationControlDescriptor(
                content: .text("<<"),
                accessibilityIdentifier: "button.keyboard_navigation.previous_segment",
                accessibilityLabel: AppUIStrings.keyboardNavigationPreviousSegmentTitle,
                isEnabled: true,
                action: onMoveToPreviousSegment
            )
        case .nextSegment:
            return KeyboardNavigationControlDescriptor(
                content: .text(">>"),
                accessibilityIdentifier: "button.keyboard_navigation.next_segment",
                accessibilityLabel: AppUIStrings.keyboardNavigationNextSegmentTitle,
                isEnabled: true,
                action: onMoveToNextSegment
            )
        }
    }
}

struct KeyboardNavigationFixedWidgetView: View {
    let mode: KeyboardNavigationOverlayMode
    let sideLength: CGFloat
    let onDirectionalControlTouchBegan: () -> Void
    let onDirectionalControlTouchEnded: () -> Void
    let onEnter: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 0)
                .fill(editorInterfaceSettings.palette.touchWidgetBase.opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(editorInterfaceSettings.palette.touchWidgetBorder.opacity(0.72), lineWidth: 1)
                )

            FixedKeyboardNavigationButton(
                content: .system("return"),
                isEnabled: true,
                diameter: centerDiameter,
                fillColor: centerFillColor,
                strokeColor: centerStrokeColor,
                iconColor: centerIconColor,
                onTouchBegan: onDirectionalControlTouchBegan,
                onTouchEnded: onDirectionalControlTouchEnded,
                onActivate: onEnter
            )
                .position(x: sideLength / 2, y: sideLength / 2)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(AppUIStrings.keyboardNavigationEnterTitle)
                .accessibilityIdentifier("button.keyboard_navigation.enter")

            ForEach(controlPlacements, id: \.kind) { placement in
                controlButton(for: placement.kind)
                    .position(placement.center)
            }
        }
        .frame(width: sideLength, height: sideLength)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppUIStrings.keyboardNavigationPanelTitle)
        .accessibilityIdentifier("widget.keyboard_navigation.fixed")
    }

    private var arrowDiameter: CGFloat {
        KeyboardNavigationOverlayPolicy.fixedTouchWidgetArrowDiameter(side: sideLength)
    }

    private var centerDiameter: CGFloat {
        KeyboardNavigationOverlayPolicy.fixedTouchWidgetCenterDiameter(side: sideLength)
    }

    private var centerFillColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayCenterFill
    }

    private var centerStrokeColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayCenterStroke
    }

    private var centerIconColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayMoveArmedCenterIcon
    }

    private var enabledArrowFillColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayEnabledFill
    }

    private var enabledArrowStrokeColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayEnabledStroke
    }

    private var enabledArrowIconColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayEnabledIcon
    }

    private var disabledArrowFillColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayDisabledFill
    }

    private var disabledArrowStrokeColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayDisabledStroke
    }

    private var disabledArrowIconColor: Color {
        editorInterfaceSettings.palette.keyboardOverlayDisabledIcon
    }

    private var controlPlacements: [KeyboardNavigationOverlayPolicy.ControlPlacement] {
        let horizontalY = sideLength / 2
        let topY = arrowDiameter / 2
        let bottomY = sideLength - arrowDiameter / 2
        return [
            KeyboardNavigationOverlayPolicy.ControlPlacement(kind: .up, center: CGPoint(x: sideLength / 2, y: topY)),
            KeyboardNavigationOverlayPolicy.ControlPlacement(kind: .down, center: CGPoint(x: sideLength / 2, y: bottomY)),
            KeyboardNavigationOverlayPolicy.ControlPlacement(kind: .left, center: CGPoint(x: arrowDiameter / 2, y: horizontalY)),
            KeyboardNavigationOverlayPolicy.ControlPlacement(kind: .right, center: CGPoint(x: sideLength - arrowDiameter / 2, y: horizontalY))
        ]
    }

    @ViewBuilder
    private func controlButton(for kind: KeyboardNavigationOverlayPolicy.ControlKind) -> some View {
        let descriptor = controlDescriptor(for: kind)
        FixedKeyboardNavigationButton(
            content: descriptor.content,
            isEnabled: descriptor.isEnabled,
            diameter: arrowDiameter,
            fillColor: descriptor.isEnabled ? enabledArrowFillColor : disabledArrowFillColor,
            strokeColor: descriptor.isEnabled ? enabledArrowStrokeColor : disabledArrowStrokeColor,
            iconColor: descriptor.isEnabled ? enabledArrowIconColor : disabledArrowIconColor,
            onTouchBegan: onDirectionalControlTouchBegan,
            onTouchEnded: onDirectionalControlTouchEnded,
            onActivate: descriptor.action
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(descriptor.accessibilityLabel)
        .accessibilityIdentifier(descriptor.accessibilityIdentifier)
    }

    private func controlDescriptor(
        for kind: KeyboardNavigationOverlayPolicy.ControlKind
    ) -> KeyboardNavigationControlDescriptor {
        switch kind {
        case .up:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.up"),
                accessibilityIdentifier: "button.keyboard_navigation.up",
                accessibilityLabel: AppUIStrings.keyboardNavigationUpTitle,
                isEnabled: mode.supportsVerticalNavigation,
                action: onMoveUp
            )
        case .down:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.down"),
                accessibilityIdentifier: "button.keyboard_navigation.down",
                accessibilityLabel: AppUIStrings.keyboardNavigationDownTitle,
                isEnabled: mode.supportsVerticalNavigation,
                action: onMoveDown
            )
        case .left:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.left"),
                accessibilityIdentifier: "button.keyboard_navigation.left",
                accessibilityLabel: AppUIStrings.keyboardNavigationLeftTitle,
                isEnabled: true,
                action: onMoveLeft
            )
        case .right:
            return KeyboardNavigationControlDescriptor(
                content: .system("arrow.right"),
                accessibilityIdentifier: "button.keyboard_navigation.right",
                accessibilityLabel: AppUIStrings.keyboardNavigationRightTitle,
                isEnabled: true,
                action: onMoveRight
            )
        case .previousSegment:
            return KeyboardNavigationControlDescriptor(
                content: .text("<<"),
                accessibilityIdentifier: "button.keyboard_navigation.previous_segment",
                accessibilityLabel: AppUIStrings.keyboardNavigationPreviousSegmentTitle,
                isEnabled: false,
                action: {}
            )
        case .nextSegment:
            return KeyboardNavigationControlDescriptor(
                content: .text(">>"),
                accessibilityIdentifier: "button.keyboard_navigation.next_segment",
                accessibilityLabel: AppUIStrings.keyboardNavigationNextSegmentTitle,
                isEnabled: false,
                action: {}
            )
        }
    }
}

private struct KeyboardNavigationControlDescriptor {
    let content: DirectionalKeyboardNavigationButton.Content
    let accessibilityIdentifier: String
    let accessibilityLabel: String
    let isEnabled: Bool
    let action: () -> Void
}

private struct FixedKeyboardNavigationButton: View {
    let content: DirectionalKeyboardNavigationButton.Content
    let isEnabled: Bool
    let diameter: CGFloat
    let fillColor: Color
    let strokeColor: Color
    let iconColor: Color
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onActivate: () -> Void

    @State private var didBeginTouch = false
    @State private var isPressed = false

    var body: some View {
        Circle()
            .fill(isPressed ? fillColor.opacity(0.78) : fillColor)
            .overlay(
                Circle()
                    .stroke(strokeColor.opacity(isPressed ? 1.0 : 0.86), lineWidth: isPressed ? 2 : 1.2)
            )
            .frame(width: diameter, height: diameter)
            .overlay(
                Group {
                    switch content {
                    case .system(let systemName):
                        Image(systemName: systemName)
                            .font(.system(size: max(14, diameter * 0.40), weight: .semibold))
                    case .text(let text):
                        Text(text)
                            .font(.system(size: max(12, diameter * 0.35), weight: .black, design: .rounded))
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(iconColor)
                .scaleEffect(isPressed ? 0.92 : 1.0)
            )
            .scaleEffect(isPressed ? 0.91 : 1.0)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard isEnabled else { return }
                        isPressed = true
                        guard !didBeginTouch else { return }
                        didBeginTouch = true
                        onTouchBegan()
                        EditorHaptics.triggerLightFeedback()
                        onActivate()
                    }
                    .onEnded { _ in
                        if didBeginTouch {
                            onTouchEnded()
                        }
                        didBeginTouch = false
                        isPressed = false
                    }
            )
            .onChange(of: isEnabled) { _, enabled in
                if !enabled {
                    didBeginTouch = false
                    isPressed = false
                }
            }
    }
}

private struct DirectionalKeyboardNavigationButton: View {
    enum Content {
        case system(String)
        case text(String)
    }

    let content: Content
    let isEnabled: Bool
    let fillColor: Color
    let strokeColor: Color
    let iconColor: Color
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onActivate: () -> Void

    @State private var didBeginTouch = false
    @State private var isPressed = false

    var body: some View {
        Circle()
            .fill(isPressed ? fillColor.opacity(0.78) : fillColor)
            .overlay(
                Circle()
                    .stroke(strokeColor.opacity(isPressed ? 1.0 : 0.86), lineWidth: isPressed ? 2.5 : 1.5)
            )
            .frame(width: KeyboardNavigationOverlayPolicy.arrowDiameter, height: KeyboardNavigationOverlayPolicy.arrowDiameter)
            .overlay(
                Group {
                    switch content {
                    case .system(let systemName):
                        Image(systemName: systemName)
                            .font(.system(size: 28, weight: .semibold))
                    case .text(let text):
                        Text(text)
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(iconColor)
                .scaleEffect(isPressed ? 0.92 : 1.0)
            )
            .scaleEffect(isPressed ? 0.91 : 1.0)
            .shadow(color: strokeColor.opacity(isPressed ? 0.45 : 0.0), radius: isPressed ? 8 : 0, x: 0, y: 0)
            .animation(.easeOut(duration: 0.08), value: isPressed)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        guard isEnabled else { return }
                        isPressed = true
                        guard !didBeginTouch else { return }
                        didBeginTouch = true
                        // Contract: keep this before onActivate. Fast floating-button taps
                        // must not let UITextView blur close subtitle edit mode.
                        onTouchBegan()
                        EditorHaptics.triggerLightFeedback()
                        onActivate()
                    }
                    .onEnded { _ in
                        if didBeginTouch {
                            onTouchEnded()
                        }
                        didBeginTouch = false
                        isPressed = false
                    }
            )
            .onChange(of: isEnabled) { _, enabled in
                if !enabled {
                    didBeginTouch = false
                    isPressed = false
                }
            }
    }
}

class PassThroughWindow: UIWindow {
    var controlCenter: CGPoint = .zero
    var mode: KeyboardNavigationOverlayMode = .subtitleEditor
    var onKeyboardNavigationHit: (() -> Void)?
    
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let size = KeyboardNavigationOverlayPolicy.overlaySize
        let rect = CGRect(
            x: controlCenter.x - size.width / 2,
            y: controlCenter.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        let touchSafeRects = KeyboardNavigationOverlayPolicy.touchSafeRects(
            for: mode,
            center: controlCenter,
            overlaySize: size
        )
        if touchSafeRects.contains(where: { $0.contains(point) }) {
            // Do not remove this pre-arm. UIKit can blur the active UITextView
            // before SwiftUI receives a fast floating-arrow tap.
            notifyKeyboardNavigationHitIfNeeded(for: event)
            return super.hitTest(point, with: event) ?? rootViewController?.view
        }
        if rect.contains(point) {
            notifyKeyboardNavigationHitIfNeeded(for: event)
            return super.hitTest(point, with: event)
        }
        return nil
    }

    private func notifyKeyboardNavigationHitIfNeeded(for event: UIEvent?) {
        guard event?.type == .touches else { return }
        onKeyboardNavigationHit?()
    }
}

struct KeyboardNavigationWindowBridge: View {
    @Binding var center: CGPoint
    let mode: KeyboardNavigationOverlayMode
    let clampCenter: (CGPoint) -> CGPoint
    let onDirectionalControlTouchBegan: () -> Void
    let onDirectionalControlTouchEnded: () -> Void
    let allowsPositionDrag: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void
    let onMoveToPreviousSegment: () -> Void
    let onMoveToNextSegment: () -> Void

    var body: some View {
        WindowBridgeView(
            center: $center,
            mode: mode,
            clampCenter: clampCenter,
            onDirectionalControlTouchBegan: onDirectionalControlTouchBegan,
            onDirectionalControlTouchEnded: onDirectionalControlTouchEnded,
            allowsPositionDrag: allowsPositionDrag,
            onMoveUp: onMoveUp,
            onMoveDown: onMoveDown,
            onMoveLeft: onMoveLeft,
            onMoveRight: onMoveRight,
            onMoveToPreviousSegment: onMoveToPreviousSegment,
            onMoveToNextSegment: onMoveToNextSegment
        )
    }
}

private struct WindowBridgeView: UIViewRepresentable {
    @Binding var center: CGPoint
    let mode: KeyboardNavigationOverlayMode
    let clampCenter: (CGPoint) -> CGPoint
    let onDirectionalControlTouchBegan: () -> Void
    let onDirectionalControlTouchEnded: () -> Void
    let allowsPositionDrag: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onMoveLeft: () -> Void
    let onMoveRight: () -> Void
    let onMoveToPreviousSegment: () -> Void
    let onMoveToNextSegment: () -> Void

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        context.coordinator.setupWindow(uiView: view)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.update(
            center: center,
            mode: mode,
            clampCenter: clampCenter,
            onDirectionalControlTouchBegan: onDirectionalControlTouchBegan,
            onDirectionalControlTouchEnded: onDirectionalControlTouchEnded,
            allowsPositionDrag: allowsPositionDrag,
            onMoveUp: onMoveUp,
            onMoveDown: onMoveDown,
            onMoveLeft: onMoveLeft,
            onMoveRight: onMoveRight,
            onMoveToPreviousSegment: onMoveToPreviousSegment,
            onMoveToNextSegment: onMoveToNextSegment
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.destroyWindow()
    }

    class Coordinator: NSObject {
        var parent: WindowBridgeView
        var window: PassThroughWindow?
        var hostingController: UIHostingController<AnyView>?

        init(_ parent: WindowBridgeView) {
            self.parent = parent
        }

        func setupWindow(uiView: UIView) {
            guard let windowScene = uiView.window?.windowScene ?? UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else {
                DispatchQueue.main.async { [weak self] in
                    self?.setupWindow(uiView: uiView)
                }
                return
            }

            let passThroughWindow = PassThroughWindow(windowScene: windowScene)
            passThroughWindow.frame = windowScene.coordinateSpace.bounds
            // Keep the floating keyboard navigation controls above app popups and panels.
            passThroughWindow.windowLevel = UIWindow.Level.alert + 1
            passThroughWindow.backgroundColor = .clear
            passThroughWindow.mode = parent.mode
            passThroughWindow.onKeyboardNavigationHit = parent.onDirectionalControlTouchBegan
            
            let binding = Binding<CGPoint>(
                get: { [weak self] in self?.parent.center ?? .zero },
                set: { [weak self] newValue in self?.parent.center = newValue }
            )

            let contentView = FloatingKeyboardNavigationOverlayView(
                center: binding,
                mode: parent.mode,
                clampCenter: parent.clampCenter,
                onDirectionalControlTouchBegan: parent.onDirectionalControlTouchBegan,
                onDirectionalControlTouchEnded: parent.onDirectionalControlTouchEnded,
                allowsPositionDrag: parent.allowsPositionDrag,
                onMoveUp: parent.onMoveUp,
                onMoveDown: parent.onMoveDown,
                onMoveLeft: parent.onMoveLeft,
                onMoveRight: parent.onMoveRight,
                onMoveToPreviousSegment: parent.onMoveToPreviousSegment,
                onMoveToNextSegment: parent.onMoveToNextSegment
            )

            let hostingController = UIHostingController(rootView: AnyView(contentView))
            hostingController.view.backgroundColor = .clear
            
            passThroughWindow.rootViewController = hostingController
            passThroughWindow.controlCenter = parent.center
            passThroughWindow.isHidden = false
            
            self.window = passThroughWindow
            self.hostingController = hostingController
        }

        func update(
            center: CGPoint,
            mode: KeyboardNavigationOverlayMode,
            clampCenter: @escaping (CGPoint) -> CGPoint,
            onDirectionalControlTouchBegan: @escaping () -> Void,
            onDirectionalControlTouchEnded: @escaping () -> Void,
            allowsPositionDrag: Bool,
            onMoveUp: @escaping () -> Void,
            onMoveDown: @escaping () -> Void,
            onMoveLeft: @escaping () -> Void,
            onMoveRight: @escaping () -> Void,
            onMoveToPreviousSegment: @escaping () -> Void,
            onMoveToNextSegment: @escaping () -> Void
        ) {
            if let windowScene = window?.windowScene {
                window?.frame = windowScene.coordinateSpace.bounds
            }
            self.window?.controlCenter = center
            self.window?.mode = mode
            self.window?.onKeyboardNavigationHit = onDirectionalControlTouchBegan
            
            let binding = Binding<CGPoint>(
                get: { center },
                set: { [weak self] newValue in self?.parent.center = newValue }
            )

            let contentView = FloatingKeyboardNavigationOverlayView(
                center: binding,
                mode: mode,
                clampCenter: clampCenter,
                onDirectionalControlTouchBegan: onDirectionalControlTouchBegan,
                onDirectionalControlTouchEnded: onDirectionalControlTouchEnded,
                allowsPositionDrag: allowsPositionDrag,
                onMoveUp: onMoveUp,
                onMoveDown: onMoveDown,
                onMoveLeft: onMoveLeft,
                onMoveRight: onMoveRight,
                onMoveToPreviousSegment: onMoveToPreviousSegment,
                onMoveToNextSegment: onMoveToNextSegment
            )
            
            hostingController?.rootView = AnyView(contentView)
        }

        func destroyWindow() {
            window?.isHidden = true
            window = nil
            hostingController = nil
        }
    }
}
