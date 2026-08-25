import SwiftUI

extension Color {
    static func playheadAccent(for state: PlayheadVisualState, whiteModeEnabled: Bool = false) -> Color {
        _ = state
        _ = whiteModeEnabled
        return EditorChromePalette.runtimeMirror.playheadRestingAccent
    }
}
