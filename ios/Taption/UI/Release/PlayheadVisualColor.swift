import SwiftUI

extension Color {
    static func playheadAccent(for state: PlayheadVisualState, whiteModeEnabled: Bool = false) -> Color {
        switch state {
        case .normal, .selected:
            if whiteModeEnabled {
                return EditorChromePalette(isWhiteModeEnabled: true).accentPrimary
            }
            return EditorAccentThemeRuntime.currentTheme.playheadRestingAccent
        case .moving:
            if whiteModeEnabled {
                return EditorChromePalette(isWhiteModeEnabled: true).accentSecondary
            }
            return EditorAccentThemeRuntime.currentTheme.playheadMovingAccent
        }
    }
}
