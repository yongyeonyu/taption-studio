import Foundation

nonisolated struct DiamondHandlePresentationPolicy: Equatable, Sendable {
    let showsAbove: Bool
    let showsBelow: Bool

    nonisolated static func resolve(
        position: EditorInterfaceSettings.DiamondHandlePosition
    ) -> DiamondHandlePresentationPolicy {
        switch position {
        case .above:
            return DiamondHandlePresentationPolicy(showsAbove: true, showsBelow: false)
        case .below:
            return DiamondHandlePresentationPolicy(showsAbove: false, showsBelow: true)
        case .both:
            return DiamondHandlePresentationPolicy(showsAbove: true, showsBelow: true)
        }
    }
}
