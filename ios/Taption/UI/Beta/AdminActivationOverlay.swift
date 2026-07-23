import SwiftUI

public struct AdminActivationGestureModifier: ViewModifier {
    private static let tapMovementTolerance: CGFloat = 24

    let containerSize: CGSize
    let cardFrame: CGRect
    let onToggleAdminMode: () -> Void
    let onDismiss: () -> Void

    @State private var inputSequence: [Int] = []
    @State private var isActivationAlertPresented = false
    @Environment(\.appUILocalization) private var appUILocalization

    private var isAdminModeActive: Bool {
        AppEnvironment.adminModeOverride ?? false
    }

    public func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onEnded { value in
                        let translation = value.translation
                        let distance = sqrt(translation.width * translation.width + translation.height * translation.height)
                        let isInsideCard = cardFrame.contains(value.startLocation)

                        guard distance < Self.tapMovementTolerance else {
                            if !isInsideCard {
                                onDismiss()
                            }
                            return
                        }

                        guard AppEnvironment.current.supportsInternalBuildControls else {
                            if !isInsideCard {
                                onDismiss()
                            }
                            return
                        }

                        let x = value.location.x
                        let y = value.location.y
                        let w = containerSize.width
                        let h = containerSize.height

                        let quadrant: Int
                        if x < w / 2 {
                            if y < h / 2 {
                                quadrant = 1
                            } else {
                                quadrant = 3
                            }
                        } else {
                            if y < h / 2 {
                                quadrant = 2
                            } else {
                                quadrant = 4
                            }
                        }

                        handleQuadrantTap(quadrant, isInsideCard: isInsideCard)
                    }
            )
            .alert(
                appUILocalization.text(
                    isAdminModeActive
                        ? "Release Mode Activation"
                        : "Admin Mode Activation"
                ),
                isPresented: $isActivationAlertPresented
            ) {
                Button(appUILocalization.text("OK")) {
                    onToggleAdminMode()
                    onDismiss()
                }
            } message: {
                Text(
                    appUILocalization.text(
                        isAdminModeActive
                            ? "Release Mode has been activated."
                            : "Admin Mode has been activated."
                    )
                )
            }
    }

    private func handleQuadrantTap(_ quadrant: Int, isInsideCard: Bool) {
        let result = AdminGestureSequencePolicy.nextSequence(
            currentSequence: inputSequence,
            quadrant: quadrant
        )
        inputSequence = result.nextSequence
        if result.isTriggered {
            isActivationAlertPresented = true
        } else if inputSequence.isEmpty && !isInsideCard {
            onDismiss()
        }
    }
}

public extension View {
    func adminActivationGesture(
        containerSize: CGSize,
        cardFrame: CGRect,
        onToggleAdminMode: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        self.modifier(
            AdminActivationGestureModifier(
                containerSize: containerSize,
                cardFrame: cardFrame,
                onToggleAdminMode: onToggleAdminMode,
                onDismiss: onDismiss
            )
        )
    }
}
