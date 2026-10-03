import SwiftUI

/// Shared visual cell for Special and its peer controls; gestures remain caller-owned.
extension View {
    func taptionSpecialControlCellChrome(
        palette: EditorChromePalette,
        accent: Color,
        backgroundFill: Color,
        isPressed: Bool
    ) -> some View {
        background(backgroundFill)
            .overlay {
                Rectangle()
                    .stroke(
                        isPressed ? accent : palette.controlIslandDivider.opacity(0.32),
                        lineWidth: isPressed ? 1.5 : TaptionDesignMetrics.standardBorderWidth / 2
                    )
            }
            .shadow(color: isPressed ? accent.opacity(0.6) : .clear, radius: isPressed ? 3 : 0)
    }
}
