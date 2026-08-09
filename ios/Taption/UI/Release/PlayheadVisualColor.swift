import SwiftUI
import TaptionThemeKit

extension Color {
    static func playheadAccent(for state: PlayheadVisualState, whiteModeEnabled: Bool = false) -> Color {
        _ = state
        _ = whiteModeEnabled
        // The tail has its own authored item leaf. It initially remains the
        // exact complement of the main background, while a future JSON edit
        // can tune it independently from the rear selection bean.
        let theme = EditorAccentThemeRuntime.currentTheme
        return EditorThemePaletteCatalog.bundled.itemColor(
            themeID: theme.rawValue,
            colorID: EditorThemeColorID.playheadTail,
            onLightSurface: theme.prefersLightAppearance
        )
    }
}
