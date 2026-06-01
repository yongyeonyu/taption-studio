import SwiftUI

extension Color {
    static func playheadAccent(for state: PlayheadVisualState, whiteModeEnabled: Bool = false) -> Color {
        switch state {
        case .normal, .selected:
            if whiteModeEnabled {
                return EditorChromePalette(isWhiteModeEnabled: true).accentPrimary
            }
            return Color(red: 68.0 / 255.0, green: 1.0, blue: 136.0 / 255.0)
        case .moving:
            if whiteModeEnabled {
                return EditorChromePalette(isWhiteModeEnabled: true).accentSecondary
            }
            return Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0)
        }
    }
}
