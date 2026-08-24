import SwiftUI
import TaptionThemeKit

// App-facing compatibility names keep the existing editor integration stable
// while TaptionThemeKit owns schema, decoding, validation and RGB data.
typealias EditorThemeColorGroupID = TaptionThemeKit.EditorThemeColorGroupID
typealias EditorThemeColorID = TaptionThemeKit.EditorThemeColorID
typealias EditorThemeRoleID = TaptionThemeKit.EditorThemeRoleID
typealias EditorThemeRGB = TaptionThemeKit.EditorThemeRGB
typealias EditorThemeColorNode = TaptionThemeKit.EditorThemeColorNode
typealias EditorThemePaletteDefinition = TaptionThemeKit.EditorThemePaletteDefinition
typealias EditorThemeStateRules = TaptionThemeKit.EditorThemeStateRules
typealias EditorThemePaletteCatalogError = TaptionThemeKit.EditorThemePaletteCatalogError
typealias EditorThemePaletteCatalog = TaptionThemeKit.EditorThemePaletteCatalog
typealias EditorThemeCustomPalette = TaptionThemeKit.EditorThemeCustomPalette
typealias EditorThemeColorMath = TaptionThemeKit.EditorThemeColorMath

extension Color {
    init(editorThemeRGB color: EditorThemeRGB) {
        self.init(
            red: Double(color.red) / 255,
            green: Double(color.green) / 255,
            blue: Double(color.blue) / 255
        )
    }
}

extension EditorThemePaletteDefinition {
    func color(_ id: String) -> Color {
        Color(editorThemeRGB: rgb(id))
    }

    func pairedColor(_ id: String, onLightSurface: Bool) -> Color {
        Color(editorThemeRGB: pairedRGB(id, onLightSurface: onLightSurface))
    }
}

extension EditorThemePaletteCatalog {
    func roleColor(
        themeID: String,
        roleID: String,
        onLightSurface: Bool
    ) -> Color {
        Color(editorThemeRGB: roleRGB(
            themeID: themeID,
            roleID: roleID,
            onLightSurface: onLightSurface
        ))
    }

    func itemColor(
        themeID: String,
        colorID: String,
        onLightSurface: Bool
    ) -> Color {
        Color(editorThemeRGB: itemRGB(
            themeID: themeID,
            colorID: colorID,
            onLightSurface: onLightSurface
        ))
    }

    func stateColor(
        themeID: String,
        id: String,
        onLightSurface: Bool
    ) -> Color {
        Color(editorThemeRGB: stateRGB(
            themeID: themeID,
            id: id,
            onLightSurface: onLightSurface
        ))
    }

    func globalCanvasColor(themeID: String) -> Color {
        Color(editorThemeRGB: globalCanvasRGB(themeID: themeID))
    }
}
