import SwiftUI

/// Mode-aware surface ramp for one editor theme.
///
/// The layers are semantic rather than opacity-based: base canvas, content
/// panel, raised popup, recessed work area, toolbar, top rail, light scroll
/// surface and touch-widget surface. Dark, light and split appearances can
/// therefore change elevation without inverting one another or leaking a
/// hard-coded neutral from a different theme.
fileprivate struct EditorThemeSurfaceDesign {
    let app: Color
    let panel: Color
    let elevated: Color
    let recessed: Color
    let toolbar: Color
    let topRail: Color
    let scroll: Color
    let touchWidget: Color
    let primaryInk: Color
    let secondaryInk: Color
    let mutedInk: Color

    init(
        app: UInt32,
        panel: UInt32,
        elevated: UInt32,
        recessed: UInt32,
        toolbar: UInt32,
        topRail: UInt32,
        scroll: UInt32,
        touchWidget: UInt32,
        primaryInk: UInt32,
        secondaryInk: UInt32,
        mutedInk: UInt32
    ) {
        self.app = Self.color(app)
        self.panel = Self.color(panel)
        self.elevated = Self.color(elevated)
        self.recessed = Self.color(recessed)
        self.toolbar = Self.color(toolbar)
        self.topRail = Self.color(topRail)
        self.scroll = Self.color(scroll)
        self.touchWidget = Self.color(touchWidget)
        self.primaryInk = Self.color(primaryInk)
        self.secondaryInk = Self.color(secondaryInk)
        self.mutedInk = Self.color(mutedInk)
    }

    private static func color(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

/// User-selectable semantic color palettes for the editor chrome.
///
/// The first four raw values are retained for settings written by older builds.
/// Every palette owns a complete functional family instead of a single tint:
/// primary/secondary accents, timeline handles, waveform, warnings and surfaces.
enum EditorAccentTheme: String, CaseIterable, Codable, Sendable {
    case blue
    case orange
    case green
    case yellow
    case violetNoir = "violet-noir"
    case arcticBlue = "arctic-blue"
    case rosePaper = "rose-paper"
    case sageStudio = "sage-studio"
    case warmSand = "warm-sand"
    case lavenderFog = "lavender-fog"
    case auroraContrast = "aurora-contrast"
    case monoContrast = "mono-contrast"
    case roseSplit = "rose-split"
    case sageSplit = "sage-split"
    case sandSplit = "sand-split"
    case cobaltSplit = "cobalt-split"
    // Owner (666 follow-up): eye-strain palettes. Every surface, ink and
    // accent in these two is drawn from the warm half of the wheel
    // (0-90 degrees), so the blue channel is always the smallest of the three
    // and never exceeds 90% of red. See `LowBlueChromeContract`.
    case amberShieldLight = "amber-shield-light"
    case amberShieldDark = "amber-shield-dark"

    enum AppearanceFamily: String, Sendable {
        case dark
        case light
        case split
    }

    enum SplitArrangement: String, Sendable {
        case lightUpperDarkLower
        case darkUpperLightLower
    }

    /// Presentation family shown on the settings swatch. Split palettes keep
    /// the editor light while drawing the touch and direct-control islands dark.
    var appearanceFamily: AppearanceFamily {
        switch self {
        case .blue, .orange, .green, .yellow, .violetNoir:
            return .dark
        case .arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog:
            return .light
        case .auroraContrast, .monoContrast, .roseSplit, .sageSplit, .sandSplit, .cobaltSplit:
            return .split
        case .amberShieldLight:
            return .light
        case .amberShieldDark:
            return .dark
        }
    }

    var splitArrangement: SplitArrangement? {
        switch self {
        case .auroraContrast, .roseSplit, .sandSplit:
            return .lightUpperDarkLower
        case .monoContrast, .sageSplit, .cobaltSplit:
            return .darkUpperLightLower
        default:
            return nil
        }
    }

    /// Split palettes deliberately support both polarities. The upper editor
    /// surface owns this value; the lower direct-control surface is the inverse.
    var prefersLightAppearance: Bool {
        switch splitArrangement {
        case .lightUpperDarkLower:
            return true
        case .darkUpperLightLower:
            return false
        case nil:
            return appearanceFamily == .light
        }
    }

    static let darkThemes = Self.allCases.filter { $0.appearanceFamily == .dark }

    static let lightThemes = Self.allCases.filter { $0.appearanceFamily == .light }

    static let splitThemes = Self.allCases.filter { $0.appearanceFamily == .split }

    /// The final three light-mode choices stay in their persisted/menu order,
    /// but form one intentional warm-white ramp.  Do not infer this from raw
    /// values: settings persistence relies on those identifiers staying put.
    /// `nil` means the palette keeps its own established surface family.
    var warmWhiteSurfaceRank: Int? {
        switch self {
        case .warmSand:
            return 1
        case .lavenderFog:
            return 2
        case .amberShieldLight:
            return 3
        default:
            return nil
        }
    }

    var usesDarkTouchWidgetAppearance: Bool {
        splitArrangement == .lightUpperDarkLower
    }

    /// Surface hierarchy tuned as one family. Light and split themes use a
    /// soft near-white editor instead of pure white; split themes reserve the
    /// dark surface for the touch widget and direct-control islands.
    fileprivate var surfaceDesign: EditorThemeSurfaceDesign {
        switch self {
        case .blue:
            return EditorThemeSurfaceDesign(
                app: 0x111827, panel: 0x1F2937, elevated: 0x293548,
                recessed: 0x0B1220, toolbar: 0x182235, topRail: 0x0B1220,
                scroll: 0x1F2937, touchWidget: 0x101827,
                primaryInk: 0xF8FAFC, secondaryInk: 0xCBD5E1, mutedInk: 0x94A3B8
            )
        case .orange:
            return EditorThemeSurfaceDesign(
                app: 0x1B1613, panel: 0x27201B, elevated: 0x342A23,
                recessed: 0x100D0B, toolbar: 0x211A16, topRail: 0x120E0C,
                scroll: 0x27201B, touchWidget: 0x16110E,
                primaryInk: 0xFCF7F2, secondaryInk: 0xD8C8BC, mutedInk: 0xAA9687
            )
        case .green:
            return EditorThemeSurfaceDesign(
                app: 0x111915, panel: 0x19251F, elevated: 0x243229,
                recessed: 0x0B110E, toolbar: 0x152019, topRail: 0x0B130F,
                scroll: 0x19251F, touchWidget: 0x0E1712,
                primaryInk: 0xF2F8F4, secondaryInk: 0xC8D9CE, mutedInk: 0x94AA9B
            )
        case .yellow:
            return EditorThemeSurfaceDesign(
                app: 0x1B1810, panel: 0x272218, elevated: 0x342E20,
                recessed: 0x100E09, toolbar: 0x211D13, topRail: 0x120F0A,
                scroll: 0x272218, touchWidget: 0x16130C,
                primaryInk: 0xFBF7EA, secondaryInk: 0xD6CFB8, mutedInk: 0xA99F82
            )
        case .violetNoir:
            return EditorThemeSurfaceDesign(
                app: 0x171126, panel: 0x251A3A, elevated: 0x33244C,
                recessed: 0x0F0A19, toolbar: 0x201532, topRail: 0x120B20,
                scroll: 0x251A3A, touchWidget: 0x140C22,
                primaryInk: 0xFAF5FF, secondaryInk: 0xD8C7E8, mutedInk: 0xAD96C2
            )
        case .arcticBlue:
            return EditorThemeSurfaceDesign(
                app: 0xF4F7FB, panel: 0xFBFCFE, elevated: 0xFCFDFE,
                recessed: 0xE7EDF5, toolbar: 0xEEF3F8, topRail: 0xE9EFF6,
                scroll: 0xF8FAFD, touchWidget: 0xF8FAFD,
                primaryInk: 0x111827, secondaryInk: 0x475569, mutedInk: 0x5B6472
            )
        case .rosePaper:
            return EditorThemeSurfaceDesign(
                app: 0xF9F4F6, panel: 0xFFFBFC, elevated: 0xFFFDFE,
                recessed: 0xF1E5EA, toolbar: 0xF6EDF1, topRail: 0xF0E5EA,
                scroll: 0xFDF8FA, touchWidget: 0xFDF8FA,
                primaryInk: 0x21161B, secondaryInk: 0x5F4A53, mutedInk: 0x6D5660
            )
        case .sageStudio:
            return EditorThemeSurfaceDesign(
                app: 0xF2F7F4, panel: 0xFAFDFA, elevated: 0xFCFDFC,
                recessed: 0xE2ECE6, toolbar: 0xEAF2ED, topRail: 0xE4EEE8,
                scroll: 0xF7FBF8, touchWidget: 0xF7FBF8,
                primaryInk: 0x122119, secondaryInk: 0x40584A, mutedInk: 0x53695B
            )
        case .warmSand:
            return EditorThemeSurfaceDesign(
                // Warm-white step 1: nearly neutral, but never pure white.
                app: 0xFBF9F4, panel: 0xFDFBF6, elevated: 0xFCF9F2,
                recessed: 0xEFE5D7, toolbar: 0xF7F0E6, topRail: 0xF1E8DB,
                scroll: 0xFCF9F3, touchWidget: 0xFCF9F3,
                primaryInk: 0x241A10, secondaryInk: 0x5E4B37, mutedInk: 0x6D5943
            )
        case .lavenderFog:
            return EditorThemeSurfaceDesign(
                // Warm-white step 2: retain the violet accent, not a cool
                // paper surface, so white mode reads as one ordered family.
                app: 0xF9F4EA, panel: 0xFCF7EE, elevated: 0xFBF5EB,
                recessed: 0xEDE3D2, toolbar: 0xF4EDDF, topRail: 0xEEE5D7,
                scroll: 0xFAF5EB, touchWidget: 0xFAF5EB,
                primaryInk: 0x241532, secondaryInk: 0x594467, mutedInk: 0x6E587A
            )
        case .auroraContrast:
            return EditorThemeSurfaceDesign(
                app: 0xF6F4ED, panel: 0xFBF8F0, elevated: 0xFCF9F1,
                recessed: 0xE6E7DE, toolbar: 0xEEF1E9, topRail: 0xE8EBE2,
                scroll: 0xF9F7F0, touchWidget: 0x1C2527,
                primaryInk: 0x102125, secondaryInk: 0x405B61, mutedInk: 0x526A70
            )
        case .monoContrast:
            return EditorThemeSurfaceDesign(
                app: 0x181A1F, panel: 0x23262D, elevated: 0x30343D,
                recessed: 0x101216, toolbar: 0x1E2127, topRail: 0x121419,
                scroll: 0x23262D, touchWidget: 0xF5F4F1,
                primaryInk: 0xF8F7F4, secondaryInk: 0xD0D1D3, mutedInk: 0xA3A6AC
            )
        case .roseSplit:
            return EditorThemeSurfaceDesign(
                app: 0xFBF6F1, panel: 0xFDF9F3, elevated: 0xFCF7F1,
                recessed: 0xF0E6DF, toolbar: 0xF7EFE9, topRail: 0xF1E8E1,
                scroll: 0xFBF7F1, touchWidget: 0x252023,
                primaryInk: 0x21161B, secondaryInk: 0x5F4A53, mutedInk: 0x6D5660
            )
        case .sageSplit:
            return EditorThemeSurfaceDesign(
                app: 0x1B221E, panel: 0x27312B, elevated: 0x344039,
                recessed: 0x151A17, toolbar: 0x222A25, topRail: 0x171D19,
                scroll: 0x27312B, touchWidget: 0xF4F0E6,
                primaryInk: 0xF1FAF4, secondaryInk: 0xC5DACB, mutedInk: 0x93B09D
            )
        case .sandSplit:
            return EditorThemeSurfaceDesign(
                app: 0xFAF6EF, panel: 0xFFFCF7, elevated: 0xFEFDF9,
                recessed: 0xEFE4D4, toolbar: 0xF6EEE2, topRail: 0xF0E6D8,
                scroll: 0xFDF9F3, touchWidget: 0x251A0F,
                primaryInk: 0x241A10, secondaryInk: 0x5E4B37, mutedInk: 0x6D5943
            )
        case .cobaltSplit:
            return EditorThemeSurfaceDesign(
                app: 0x1D2130, panel: 0x2A3043, elevated: 0x384056,
                recessed: 0x161923, toolbar: 0x252A3B, topRail: 0x181B28,
                scroll: 0x2A3043, touchWidget: 0xF3EFE5,
                primaryInk: 0xF4F7FF, secondaryInk: 0xCBD6F2, mutedInk: 0x98A9D0
            )
        case .amberShieldLight:
            return EditorThemeSurfaceDesign(
                // Warm-white step 3: the most amber of the white-mode ramp,
                // while preserving the readable amber-shield ink/accent pair.
                app: 0xF5ECDD, panel: 0xF9F0E2, elevated: 0xF7EDDC,
                recessed: 0xE7D9C1, toolbar: 0xF4E9D5, topRail: 0xEBDDCA,
                scroll: 0xF8EDDA, touchWidget: 0xF8EDDA,
                primaryInk: 0x211A12, secondaryInk: 0x5F5140, mutedInk: 0x695A47
            )
        case .amberShieldDark:
            return EditorThemeSurfaceDesign(
                app: 0x2A2622, panel: 0x37322C, elevated: 0x423C34,
                recessed: 0x221F1B, toolbar: 0x312B25, topRail: 0x242019,
                scroll: 0x37322C, touchWidget: 0x221F1B,
                primaryInk: 0xEAE0CC, secondaryInk: 0xB5AC9C, mutedInk: 0xB0A89A
            )
        }
    }

    /// Primary hue that drives selection chrome in either appearance.
    var darkAccent: Color {
        switch self {
        case .blue:   return Color(red: 96.0 / 255.0, green: 165.0 / 255.0, blue: 250.0 / 255.0) // #60A5FA
        case .orange: return Color(red: 251.0 / 255.0, green: 146.0 / 255.0, blue: 60.0 / 255.0) // #FB923C
        case .green:  return Color(red: 52.0 / 255.0, green: 211.0 / 255.0, blue: 153.0 / 255.0) // #34D399
        case .yellow: return Color(red: 251.0 / 255.0, green: 191.0 / 255.0, blue: 36.0 / 255.0) // #FBBF24
        case .violetNoir: return Color(red: 192.0 / 255.0, green: 132.0 / 255.0, blue: 252.0 / 255.0) // #C084FC
        // Light-appearance themes are always white mode (`whiteModeEnabled ==
        // prefersLightAppearance`), so their accents are white-mode values and
        // must clear 3:1 against the light panel/recessed surfaces. Hue family
        // preserved; lightness lowered only as far as the bar requires.
        case .arcticBlue: return Color(red: 37.0 / 255.0, green: 99.0 / 255.0, blue: 235.0 / 255.0) // #2563EB
        case .rosePaper: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0) // #BE185D
        case .roseSplit: return Color(red: 157.0 / 255.0, green: 23.0 / 255.0, blue: 77.0 / 255.0) // #9D174D
        case .sageStudio: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0) // #047857
        case .sageSplit: return Color(red: 22.0 / 255.0, green: 101.0 / 255.0, blue: 52.0 / 255.0) // #166534
        case .warmSand: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .lavenderFog: return Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0) // #6D28D9
        case .sandSplit: return Color(red: 146.0 / 255.0, green: 64.0 / 255.0, blue: 14.0 / 255.0) // #92400E
        case .auroraContrast: return Color(red: 14.0 / 255.0, green: 116.0 / 255.0, blue: 144.0 / 255.0) // #0E7490
        case .monoContrast: return Color(red: 15.0 / 255.0, green: 107.0 / 255.0, blue: 115.0 / 255.0) // #0F6B73
        case .cobaltSplit: return Color(red: 67.0 / 255.0, green: 56.0 / 255.0, blue: 202.0 / 255.0) // #4338CA
        case .amberShieldLight: return Color(red: 154.0 / 255.0, green: 52.0 / 255.0, blue: 18.0 / 255.0) // #9A3412
        case .amberShieldDark: return Color(red: 240.0 / 255.0, green: 168.0 / 255.0, blue: 104.0 / 255.0) // #F0A868
        }
    }

    // MARK: - Per-theme functional color families (owner: switching themes must
    // move whole color families together, complementary-paired — not just the
    // single accent. The blue theme preserves today's exact colors.)

    /// The old "clip yellow" family: selected clip box, cut-boundary arrows,
    /// clip-jump transport accents, clip scissors. Complement of the primary.
    var clipEmphasis: Color {
        switch self {
        case .blue:   return Color.yellow
        case .orange: return Color(red: 125.0 / 255.0, green: 207.0 / 255.0, blue: 255.0 / 255.0) // #7DCFFF sky
        case .green:  return Color(red: 187.0 / 255.0, green: 154.0 / 255.0, blue: 247.0 / 255.0) // #BB9AF7 violet
        case .yellow: return Color(red: 122.0 / 255.0, green: 162.0 / 255.0, blue: 247.0 / 255.0) // #7AA2F7 blue
        case .violetNoir: return Color(red: 163.0 / 255.0, green: 230.0 / 255.0, blue: 53.0 / 255.0) // #A3E635
        case .auroraContrast: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        // Split/surface themes render global chrome on light panels, so their
        // amber is darkened to clear the 3:1 graphic bar.
        case .arcticBlue: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .lavenderFog: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0) // #047857
        case .rosePaper, .roseSplit: return Color(red: 37.0 / 255.0, green: 99.0 / 255.0, blue: 235.0 / 255.0) // #2563EB
        case .sageStudio, .sageSplit: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0) // #7C3AED
        case .warmSand, .sandSplit: return Color(red: 79.0 / 255.0, green: 70.0 / 255.0, blue: 229.0 / 255.0) // #4F46E5
        case .monoContrast: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .cobaltSplit: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .amberShieldLight: return Color(red: 107.0 / 255.0, green: 107.0 / 255.0, blue: 8.0 / 255.0) // #6B6B08
        case .amberShieldDark: return Color(red: 217.0 / 255.0, green: 206.0 / 255.0, blue: 106.0 / 255.0) // #D9CE6A
        }
    }

    /// The old "subtitle blue" family: subtitle scissors, unselected clip box.
    /// Must contrast with clipEmphasis inside every theme.
    var subtitleCutTint: Color {
        switch self {
        case .blue: return Color.blue
        // Drives `inactiveWaveformAccent`, which renders on the recessed
        // (darkest light) surface, so the light themes need >= 3:1 there.
        case .arcticBlue: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0) // #0F766E
        case .lavenderFog: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0) // #0369A1
        case .rosePaper: return Color(red: 147.0 / 255.0, green: 51.0 / 255.0, blue: 234.0 / 255.0)
        case .roseSplit: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .sageStudio: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0)
        case .sageSplit: return Color(red: 14.0 / 255.0, green: 116.0 / 255.0, blue: 144.0 / 255.0)
        case .warmSand: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0) // #0369A1
        case .sandSplit: return Color(red: 67.0 / 255.0, green: 56.0 / 255.0, blue: 202.0 / 255.0) // #4338CA
        case .auroraContrast: return Color(red: 29.0 / 255.0, green: 78.0 / 255.0, blue: 216.0 / 255.0)
        case .monoContrast: return Color(red: 55.0 / 255.0, green: 65.0 / 255.0, blue: 81.0 / 255.0)
        case .cobaltSplit: return Color(red: 14.0 / 255.0, green: 116.0 / 255.0, blue: 144.0 / 255.0) // #0E7490
        case .amberShieldLight: return Color(red: 77.0 / 255.0, green: 124.0 / 255.0, blue: 15.0 / 255.0) // #4D7C0F
        case .amberShieldDark: return Color(red: 168.0 / 255.0, green: 195.0 / 255.0, blue: 106.0 / 255.0) // #A8C36A
        case .orange, .green, .yellow, .violetNoir: return darkAccent
        }
    }

    /// The old "silence purple" family: silence lanes, secondary structures.
    var silenceLane: Color {
        switch self {
        case .blue:   return Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0) // #BF5AF2
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0) // #F7768E rose
        case .green:  return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0) // #73DACA aqua
        case .yellow: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0) // #FF9E64 orange
        case .violetNoir: return Color(red: 34.0 / 255.0, green: 211.0 / 255.0, blue: 238.0 / 255.0) // #22D3EE
        case .arcticBlue: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0)
        case .lavenderFog: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0) // #BE185D
        case .rosePaper, .roseSplit: return Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 2.0 / 255.0, green: 132.0 / 255.0, blue: 199.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 147.0 / 255.0, green: 51.0 / 255.0, blue: 234.0 / 255.0)
        case .auroraContrast: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .monoContrast: return Color(red: 107.0 / 255.0, green: 33.0 / 255.0, blue: 168.0 / 255.0)
        case .cobaltSplit: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0) // #BE185D
        case .amberShieldLight: return Color(red: 133.0 / 255.0, green: 77.0 / 255.0, blue: 14.0 / 255.0) // #854D0E
        case .amberShieldDark: return Color(red: 224.0 / 255.0, green: 160.0 / 255.0, blue: 90.0 / 255.0) // #E0A05A
        }
    }

    /// The old "cyan info" family: zoom badge, recognized-voice text.
    var infoAccent: Color {
        switch self {
        case .blue:   return Color(red: 0.000, green: 0.920, blue: 1.000)
        case .orange: return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0) // #73DACA
        case .green:  return Color(red: 125.0 / 255.0, green: 207.0 / 255.0, blue: 255.0 / 255.0) // #7DCFFF
        case .yellow: return Color(red: 42.0 / 255.0, green: 195.0 / 255.0, blue: 222.0 / 255.0) // #2AC3DE
        case .violetNoir: return Color(red: 103.0 / 255.0, green: 232.0 / 255.0, blue: 249.0 / 255.0) // #67E8F9
        // Also drives `recognizedVoiceInputTextAccent`, which is TEXT, so the
        // light themes are held to 4.5:1 rather than the 3:1 graphic bar.
        case .arcticBlue, .rosePaper, .roseSplit, .lavenderFog: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0) // #0369A1
        case .sageStudio, .sageSplit: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 12.0 / 255.0, green: 107.0 / 255.0, blue: 130.0 / 255.0) // #0C6B82
        case .auroraContrast: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0)
        case .monoContrast: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0)
        case .cobaltSplit: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0) // #0F766E
        case .amberShieldLight: return Color(red: 122.0 / 255.0, green: 92.0 / 255.0, blue: 8.0 / 255.0) // #7A5C08
        case .amberShieldDark: return Color(red: 215.0 / 255.0, green: 192.0 / 255.0, blue: 119.0 / 255.0) // #D7C077
        }
    }

    /// Existing hot-pink menu selection family.
    var menuSelectionAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 10.0 / 255.0, blue: 168.0 / 255.0) // #FF0AA8
        case .orange: return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0)
        case .green:  return Color(red: 187.0 / 255.0, green: 154.0 / 255.0, blue: 247.0 / 255.0)
        case .yellow: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0)
        case .violetNoir: return Color(red: 244.0 / 255.0, green: 114.0 / 255.0, blue: 182.0 / 255.0) // #F472B6
        case .arcticBlue: return Color(red: 219.0 / 255.0, green: 39.0 / 255.0, blue: 119.0 / 255.0)
        case .lavenderFog: return Color(red: 8.0 / 255.0, green: 145.0 / 255.0, blue: 178.0 / 255.0) // #0891B2
        case .rosePaper, .roseSplit: return Color(red: 190.0 / 255.0, green: 18.0 / 255.0, blue: 60.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 192.0 / 255.0, green: 38.0 / 255.0, blue: 211.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 219.0 / 255.0, green: 39.0 / 255.0, blue: 119.0 / 255.0)
        case .auroraContrast: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0)
        case .monoContrast: return Color(red: 190.0 / 255.0, green: 18.0 / 255.0, blue: 60.0 / 255.0)
        case .cobaltSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .amberShieldLight: return Color(red: 122.0 / 255.0, green: 31.0 / 255.0, blue: 18.0 / 255.0) // #7A1F12
        case .amberShieldDark: return Color(red: 232.0 / 255.0, green: 138.0 / 255.0, blue: 106.0 / 255.0) // #E88A6A
        }
    }

    /// Error/destructive family. Blue preserves the existing iOS-red tone.
    var destructiveAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.27, blue: 0.23)
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0)
        case .green:  return Color(red: 255.0 / 255.0, green: 122.0 / 255.0, blue: 110.0 / 255.0)
        case .yellow: return Color(red: 214.0 / 255.0, green: 101.0 / 255.0, blue: 120.0 / 255.0)
        case .violetNoir: return Color(red: 251.0 / 255.0, green: 113.0 / 255.0, blue: 133.0 / 255.0) // #FB7185
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .lavenderFog: return Color(red: 220.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0)
        case .auroraContrast: return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0)
        case .monoContrast: return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0)
        case .cobaltSplit: return Color(red: 220.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0)
        case .amberShieldLight: return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 24.0 / 255.0) // #B91C18
        case .amberShieldDark: return Color(red: 240.0 / 255.0, green: 138.0 / 255.0, blue: 106.0 / 255.0) // #F08A6A
        }
    }

    /// Attention/boundary-adjustment family.
    var alertAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.12, blue: 0.35)
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0)
        case .green:  return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0)
        case .yellow: return Color(red: 187.0 / 255.0, green: 86.0 / 255.0, blue: 143.0 / 255.0)
        case .violetNoir: return Color(red: 251.0 / 255.0, green: 146.0 / 255.0, blue: 60.0 / 255.0) // #FB923C
        // Drives the transport stop/pause glyph, so the light themes need the
        // 3:1 graphic bar on both panel and app surfaces.
        case .arcticBlue: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .lavenderFog: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .rosePaper, .roseSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .sageStudio, .sageSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .warmSand, .sandSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .auroraContrast: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .monoContrast: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .cobaltSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .amberShieldLight: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .amberShieldDark: return Color(red: 240.0 / 255.0, green: 160.0 / 255.0, blue: 90.0 / 255.0) // #F0A05A
        }
    }

    /// Existing fluorescent-yellow message/unsaved-text family.
    var warningAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.93, blue: 0.0)
        case .orange: return Color(red: 224.0 / 255.0, green: 175.0 / 255.0, blue: 104.0 / 255.0)
        case .green:  return Color(red: 255.0 / 255.0, green: 196.0 / 255.0, blue: 104.0 / 255.0)
        case .yellow: return Color(red: 255.0 / 255.0, green: 202.0 / 255.0, blue: 113.0 / 255.0)
        case .violetNoir: return Color(red: 253.0 / 255.0, green: 224.0 / 255.0, blue: 71.0 / 255.0) // #FDE047
        case .arcticBlue: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0)
        case .lavenderFog: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .rosePaper, .roseSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .sageStudio, .sageSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 146.0 / 255.0, green: 64.0 / 255.0, blue: 14.0 / 255.0)
        case .auroraContrast: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0)
        case .monoContrast: return Color(red: 146.0 / 255.0, green: 64.0 / 255.0, blue: 14.0 / 255.0)
        case .cobaltSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .amberShieldLight: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .amberShieldDark: return Color(red: 232.0 / 255.0, green: 192.0 / 255.0, blue: 106.0 / 255.0) // #E8C06A
        }
    }

    /// Existing subtitle-preview fluorescent yellow is slightly brighter than
    /// the generic warning family in the default blue table.
    var subtitlePreviewAccent: Color {
        self == .blue
            ? Color(red: 1.0, green: 242.0 / 255.0, blue: 0.0)
            : warningAccent
    }

    /// Existing selected-clip playhead highlight (#FFD84A) is retained for blue.
    var clipPlayheadAccent: Color {
        self == .blue
            ? Color(red: 1.0, green: 216.0 / 255.0, blue: 74.0 / 255.0)
            : clipEmphasis
    }

    /// Existing magenta dirty-timing family.
    var timingEditAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.10, blue: 0.78)
        case .orange: return Color(red: 187.0 / 255.0, green: 154.0 / 255.0, blue: 247.0 / 255.0)
        case .green:  return Color(red: 125.0 / 255.0, green: 207.0 / 255.0, blue: 255.0 / 255.0)
        case .yellow: return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0)
        case .violetNoir: return Color(red: 45.0 / 255.0, green: 212.0 / 255.0, blue: 191.0 / 255.0) // #2DD4BF
        case .arcticBlue: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0)
        case .lavenderFog: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0) // #BE185D
        case .rosePaper, .roseSplit: return Color(red: 147.0 / 255.0, green: 51.0 / 255.0, blue: 234.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0)
        case .auroraContrast: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .monoContrast: return Color(red: 91.0 / 255.0, green: 33.0 / 255.0, blue: 182.0 / 255.0)
        case .cobaltSplit: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0) // #BE185D
        case .amberShieldLight: return Color(red: 92.0 / 255.0, green: 111.0 / 255.0, blue: 12.0 / 255.0) // #5C6F0C
        case .amberShieldDark: return Color(red: 200.0 / 255.0, green: 206.0 / 255.0, blue: 114.0 / 255.0) // #C8CE72
        }
    }

    /// Resting/moving playhead colors keep their blue-theme green/purple identity.
    var playheadRestingAccent: Color {
        switch self {
        case .blue:   return Color(red: 68.0 / 255.0, green: 1.0, blue: 136.0 / 255.0)
        case .orange: return Color(red: 125.0 / 255.0, green: 207.0 / 255.0, blue: 255.0 / 255.0)
        case .green:  return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0)
        case .yellow: return Color(red: 42.0 / 255.0, green: 195.0 / 255.0, blue: 222.0 / 255.0)
        case .violetNoir: return Color(red: 74.0 / 255.0, green: 222.0 / 255.0, blue: 128.0 / 255.0) // #4ADE80
        case .arcticBlue: return Color(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)
        case .lavenderFog: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0) // #0369A1
        case .rosePaper, .roseSplit: return Color(red: 13.0 / 255.0, green: 148.0 / 255.0, blue: 136.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 8.0 / 255.0, green: 145.0 / 255.0, blue: 178.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)
        case .auroraContrast: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0)
        case .monoContrast: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0)
        case .cobaltSplit: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0)
        case .amberShieldLight: return Color(red: 63.0 / 255.0, green: 98.0 / 255.0, blue: 18.0 / 255.0) // #3F6212
        case .amberShieldDark: return Color(red: 168.0 / 255.0, green: 206.0 / 255.0, blue: 122.0 / 255.0) // #A8CE7A
        }
    }

    /// Three-token preview used by the settings swatch.
    var previewColors: [Color] {
        if appearanceFamily == .split {
            return [surfaceDesign.panel, surfaceDesign.touchWidget, darkAccent]
        }
        return [surfaceDesign.app, surfaceDesign.panel, darkAccent]
    }

    var playheadMovingAccent: Color {
        silenceLane
    }

    /// Selected-gap (silence gap chosen for cut) bases — clipEmphasis family.
    var selectedGapFillBase: Color {
        self == .blue ? Color(red: 1.0, green: 0.93, blue: 0.0) : clipEmphasis
    }

    var selectedGapStrokeBase: Color {
        self == .blue ? Color(red: 1.0, green: 0.95, blue: 0.0) : clipEmphasis
    }
}

/// Speaker-slot colors as they render in editor **chrome** — the subtitle-row
/// speaker badge, the badge picker, the speaker lane.
///
/// `SpeakerSlot.colorHex` is persisted identity, not a chrome color: it is
/// written into SRT through `SRTSpeakerColorCodec` and it seeds the user's
/// subtitle style. It must never change. White mode therefore keeps each
/// slot's hue family and only lowers its lightness, so the four slots stay
/// mutually distinguishable while the badge glyph clears the 4.5:1 text bar on
/// the light panel (which also carries the 1pt badge stroke past 3:1).
///
/// A literal complement (hue rotation) would have made every slot readable too,
/// but it would have destroyed the thing the color is for: S1 must stay "the
/// blue speaker" in both appearances. Darkening inside the family keeps that.
nonisolated enum SpeakerSlotChromePalette {
    /// Stored slot hex (uppercase, no `#`) -> white-mode chrome hex.
    nonisolated static let whiteModeHexByStoredHex: [String: String] = [
        "579DFF": "1D4ED8", // Speaker 1 · blue    2.38:1 -> 4.89:1
        "75C76B": "166534", // Speaker 2 · green   1.80:1 -> 5.20:1
        "FF9F2F": "92400E", // Speaker 3 · orange  1.78:1 -> 5.17:1
        "D682FF": "7E22CE"  // Speaker 4 · violet  2.15:1 -> 5.09:1
    ]

    nonisolated static func normalizedKey(_ rawHex: String) -> String {
        var raw = rawHex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        return raw
    }

    /// Dark mode returns the stored color untouched.
    nonisolated static func chromeHex(for storedHex: String, isWhiteModeEnabled: Bool) -> String {
        guard isWhiteModeEnabled,
              let mapped = whiteModeHexByStoredHex[normalizedKey(storedHex)] else {
            return storedHex
        }
        return "#" + mapped
    }

    /// Fill/stroke base for a line with no speaker assigned (the dashed `--`
    /// badge). Dark mode keeps the legacy white wash.
    nonisolated static func unassignedChrome(isWhiteModeEnabled: Bool) -> Color {
        isWhiteModeEnabled ? Color.black.opacity(0.62) : Color.white.opacity(0.46)
    }

    /// The `--` glyph itself, held to the text bar.
    nonisolated static func unassignedGlyph(isWhiteModeEnabled: Bool) -> Color {
        isWhiteModeEnabled ? Color.black.opacity(0.74) : Color.white.opacity(0.58)
    }

    /// An imported speaker that maps onto no slot.
    nonisolated static func unmappedSpeakerChrome(isWhiteModeEnabled: Bool) -> Color {
        isWhiteModeEnabled ? Color.black.opacity(0.80) : Color.white.opacity(0.72)
    }
}

/// Owner (666 follow-up, eye strain): "지정해서 블루가 제일 적게 혹은 안 들어가게".
///
/// The rule this repo enforces, so "warm" is a number and not a feeling:
/// for every surface, ink and accent of a low-blue theme,
///   1. the blue channel is **strictly the smallest** of the three, and
///   2. `B <= 0.90 * R`.
///
/// (2) is deliberately relative rather than an absolute channel gap: a warm
/// near-black (#2A2622) and a warm near-white (#F8EEDC) cannot both satisfy a
/// fixed absolute distance, but both satisfy the ratio. `0.90` is the loosest
/// value that still forces a visible warm cast on a near-white surface, where
/// all three channels are compressed near 255 — roughly a 2700-3000K paper
/// white — while leaving the saturated accents (B/R around 0.1) far inside it.
///
/// Cost, stated rather than hidden: dropping the cool half of the wheel leaves
/// only 0-90 degrees of hue for eleven functional families, so a low-blue
/// palette cannot keep every family 25 degrees apart. Families that collide in
/// hue are separated by lightness instead (destructive #B91C18 vs the
/// menu-selection maroon #7A1F12 are 1.5 and 7.5 degrees apart but 5.6:1 vs
/// 9.0:1 on the panel). This is already how the shipped `orange` theme
/// behaves, where silence/destructive/alert are one single #F7768E.
///
/// Speaker slots are NOT part of this contract: `SpeakerSlotChromePalette` is
/// theme-independent (it maps persisted SRT identity, not chrome), so the four
/// slots keep their existing >= 25 degree separation in every theme including
/// these two.
nonisolated enum LowBlueChromeContract {
    static let maximumBlueOverRedRatio = 0.90

    static let themes: [EditorAccentTheme] = [.amberShieldLight, .amberShieldDark]

    /// True when `color` satisfies both clauses above.
    nonisolated static func satisfies(red: Double, green: Double, blue: Double) -> Bool {
        blue < red && blue < green && blue <= maximumBlueOverRedRatio * red
    }
}

/// Process-wide mirror of the active accent theme for static tint contexts
/// (NLEClipStripVisualStyle, ScissorsTintPolicy) that cannot read the SwiftUI
/// environment. Written only from the main actor when editor settings load or
/// apply; reads are benign (word-sized enum) UI tinting.
nonisolated enum EditorAccentThemeRuntime {
    nonisolated(unsafe) static var currentTheme: EditorAccentTheme = .blue
}

struct EditorChromePalette {
    let isWhiteModeEnabled: Bool
    var accentTheme: EditorAccentTheme = .blue

    /// Palette resolved from `EditorAccentThemeRuntime` for the few contexts
    /// that structurally cannot read the SwiftUI environment — `ButtonStyle`
    /// is not a `View`, so `@Environment` is never populated inside
    /// `makeBody`. `whiteModeEnabled == accentTheme.prefersLightAppearance`
    /// (see `EditorInterfaceSettings`), so the mirror is sufficient.
    static var runtimeMirror: EditorChromePalette {
        let theme = EditorAccentThemeRuntime.currentTheme
        return EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
    }

    private var surfaceDesign: EditorThemeSurfaceDesign {
        accentTheme.surfaceDesign
    }

    /// Active dark-mode accent hue (drives primary/selection chrome + derived fills).
    private var darkAccent: Color {
        accentTheme.darkAccent
    }

    var appBackground: Color { surfaceDesign.app }

    /// One continuous top rail across the subtitle and video panels.
    var topMenuBarBackground: Color { surfaceDesign.topRail }

    var panelBackground: Color { surfaceDesign.panel }

    /// Recessed working wells (global mini-map, trackpad touch surface) sit a
    /// step darker than the app base so they read as carved-in, never black.
    var surfaceRecessed: Color { surfaceDesign.recessed }

    /// Floating control strips (transport pill, zoom toolbar, keyboard edit
    /// bar) sit between panel and popup so the chrome keeps tonal variety.
    var toolbarBackground: Color { surfaceDesign.toolbar }

    var panelBackgroundAlt: Color {
        isWhiteModeEnabled ? surfaceDesign.app : surfaceDesign.toolbar
    }

    var border: Color {
        isWhiteModeEnabled
            ? Color(red: 0.420, green: 0.451, blue: 0.502) // #6B7380
            : Color.white.opacity(0.48)
    }

    var divider: Color {
        isWhiteModeEnabled
            ? Color(red: 0.620, green: 0.655, blue: 0.722) // #9EA7B8
            : Color.white.opacity(0.14)
    }

    var primaryText: Color {
        surfaceDesign.primaryInk
    }

    var secondaryText: Color {
        surfaceDesign.secondaryInk
    }

    var mutedText: Color {
        surfaceDesign.mutedInk
    }

    /// Placeholder / hint text. Still the faintest text step, but now above the
    /// 4.5:1 text bar instead of 2.7:1.
    var faintText: Color {
        surfaceDesign.mutedInk
    }

    var overlayScrim: Color {
        Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)
    }

    var popupBackground: Color { surfaceDesign.elevated }

    var popupBorder: Color {
        accentPrimaryBorder
    }

    /// Floating chrome always uses the theme's raised surface.
    var floatingPopupSurface: Color { popupBackground }

    /// Legacy call sites may still provide their old dark literal; the semantic
    /// raised surface intentionally replaces it in every appearance.
    func floatingPopupSurface(replacingDark _: Color) -> Color { popupBackground }

    var accentPrimary: Color {
        darkAccent
    }

    var accentSecondary: Color {
        accentTheme.silenceLane
    }

    var accentWarning: Color {
        accentTheme.warningAccent
    }

    var recognizedVoiceInputTextAccent: Color {
        accentTheme.infoAccent
    }

    /// Theme-following info hue for chrome badges (zoom readout etc.).
    var infoAccentColor: Color {
        accentTheme.infoAccent
    }

    /// Theme-following old-yellow family for env-capable call sites.
    var clipEmphasisAccent: Color {
        accentTheme.clipEmphasis
    }

    var accentAlert: Color {
        accentTheme.alertAccent
    }

    var destructiveAccent: Color {
        accentTheme.destructiveAccent
    }

    var menuSelectionAccent: Color {
        accentTheme.menuSelectionAccent
    }

    var timingEditAccent: Color {
        accentTheme.timingEditAccent
    }

    var playheadRestingAccent: Color {
        accentTheme.playheadRestingAccent
    }

    var playheadMovingAccent: Color {
        accentTheme.playheadMovingAccent
    }

    /// Signature color for the main transport's play state.
    var playbackPlayAccent: Color {
        accentPrimary
    }

    /// Palette-owned stop/pause color for the main transport.
    var playbackStopAccent: Color {
        accentAlert
    }

    /// One blue waveform family across idle, touch, drag, release and
    /// playback. Opacity may communicate amplitude, but no interaction state
    /// is allowed to swap the waveform to yellow or another theme accent.
    var waveformBlueAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.00, green: 0.33, blue: 0.78)
            : Color(red: 0.19, green: 0.68, blue: 1.00)
    }

    var waveformAccent: Color { waveformBlueAccent }

    var inactiveWaveformAccent: Color { waveformBlueAccent }

    var inactiveClipWaveformSurface: Color {
        waveformBlueAccent.opacity(isWhiteModeEnabled ? 0.10 : 0.055)
    }

    var accentOnPrimary: Color {
        if accentTheme.splitArrangement == .darkUpperLightLower {
            return Color.white
        }
        return isWhiteModeEnabled ? Color.white : Color.black
    }

    var accentPrimarySoftFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.08)
            : darkAccent.opacity(0.08)
    }

    var selectedSubtitleSegmentFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.24)
            : darkAccent.opacity(0.22)
    }

    var selectedGapFill: Color {
        let base = accentTheme.selectedGapFillBase
        return isWhiteModeEnabled ? base.opacity(0.26) : base.opacity(0.24)
    }

    /// White mode renders this at full strength: any alpha wash toward a light
    /// background both drops the fill under 3:1 and drops the `accentOnPrimary`
    /// label on top of it under 4.5:1.
    var accentPrimaryStrongFill: Color {
        accentPrimary
    }

    var accentPrimaryBorder: Color {
        accentPrimary
    }

    var accentPrimaryStroke: Color {
        accentPrimary
    }

    var selectedGapStroke: Color {
        let base = accentTheme.selectedGapStrokeBase
        return isWhiteModeEnabled ? base : base.opacity(0.98)
    }

    var accentPrimaryOutline: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.38)
            : darkAccent.opacity(0.34)
    }

    var accentTrackpadTouchFill: Color {
        if accentTheme.appearanceFamily == .split {
            return accentPrimary.opacity(accentTheme.usesDarkTouchWidgetAppearance ? 0.34 : 0.16)
        }
        return isWhiteModeEnabled
            ? accentPrimary.opacity(0.16)
            : darkAccent.opacity(0.22)
    }

    var accentTrackpadTouchStroke: Color {
        if accentTheme.appearanceFamily == .split {
            return accentPrimary.opacity(0.98)
        }
        return isWhiteModeEnabled
            ? accentPrimary
            : darkAccent.opacity(0.90)
    }

    /// Trackpad surface. Split themes intentionally diverge here: the editor
    /// stays light while this one interaction surface stays dark.
    var touchWidgetBase: Color { surfaceDesign.touchWidget }

    var hasSplitControlAppearance: Bool {
        accentTheme.appearanceFamily == .split
    }

    /// True only for the three light-upper/dark-lower split palettes. Reverse
    /// split palettes share the same direct-control routing with light ink.
    var usesDarkControlAppearance: Bool {
        accentTheme.usesDarkTouchWidgetAppearance
    }

    var usesLightControlAppearance: Bool {
        hasSplitControlAppearance ? !usesDarkControlAppearance : isWhiteModeEnabled
    }

    /// UIKit keyboards do not inherit SwiftUI's surface colors. Keep their
    /// appearance on the same contract as the editor: dark editors get the
    /// dark keyboard, white editors get the light keyboard, and split themes
    /// follow the touch-widget surface the user is actively manipulating.
    var usesDarkSoftwareKeyboardAppearance: Bool {
        hasSplitControlAppearance
            ? usesDarkControlAppearance
            : !isWhiteModeEnabled
    }

    var bottomMenuBackground: Color {
        hasSplitControlAppearance ? touchWidgetBase : panelBackground
    }

    var controlIslandBackground: Color {
        hasSplitControlAppearance ? touchWidgetBase : toolbarBackground
    }

    var controlIslandPrimaryText: Color {
        guard hasSplitControlAppearance else { return primaryText }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.96)
            : Color(red: 0.08, green: 0.11, blue: 0.18).opacity(0.96)
    }

    var controlIslandMutedText: Color {
        guard hasSplitControlAppearance else { return mutedText }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.42)
            : Color.black.opacity(0.52)
    }

    var controlIslandDivider: Color {
        guard hasSplitControlAppearance else { return divider }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.16)
            : Color.black.opacity(0.16)
    }

    var controlIslandSubtleFill: Color {
        guard hasSplitControlAppearance else { return subtleControlFill }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.06)
            : Color.black.opacity(0.05)
    }

    var controlIslandSubtleStroke: Color {
        guard hasSplitControlAppearance else { return subtleControlStroke }
        return usesDarkControlAppearance
            ? Color.white.opacity(0.18)
            : Color.black.opacity(0.18)
    }

    var controlIslandSelectedFill: Color {
        hasSplitControlAppearance ? accentPrimary.opacity(0.18) : selectedControlFill
    }

    /// Owner (667): "스크롤 배경은 터치패드 배경으로 전부 변경" — every
    /// scrollable working surface reads as the same material as the timeline
    /// trackpad instead of picking up whatever panel/popup/wash it happened to
    /// sit on.
    ///
    /// Light and split scroll areas use the light surface in their theme ramp.
    /// Dark call sites retain their local surface so established timeline
    /// layering remains intact.
    func scrollSurface(replacingDark darkSurface: Color) -> Color {
        guard isWhiteModeEnabled else { return darkSurface }
        return surfaceDesign.scroll
    }

    /// Owner (667): "화이트 모드에서 ㄴ 핸들은 전부 흰색으로 통일".
    ///
    /// The three ㄴ handles ride the *video's* own corner, not the chrome
    /// panel, so the light-mode ink that used to be multiplied over them made
    /// them a dark navy against video while the identical shape stayed white
    /// in dark mode. They are one control with one color; the drop shadow the
    /// call sites carry is what separates it from the frame, which is why this
    /// token is deliberately outside the surface-contrast audits.
    var layoutCornerHandleStroke: Color {
        isWhiteModeEnabled
            ? Color.white
            : Color.white.opacity(0.85)
    }

    var touchWidgetBorder: Color {
        if accentTheme.appearanceFamily == .split {
            return accentTheme.usesDarkTouchWidgetAppearance
                ? Color.white.opacity(0.48)
                : Color.black.opacity(0.48)
        }
        return isWhiteModeEnabled
            ? border
            : Color.white.opacity(0.48)
    }

    var trackpadDot: Color {
        if accentTheme.appearanceFamily == .split {
            return accentTheme.usesDarkTouchWidgetAppearance
                ? Color(white: 0.82, opacity: 0.20)
                : Color(white: 0.26, opacity: 0.26)
        }
        return isWhiteModeEnabled
            ? Color(white: 0.34, opacity: 0.36)
            : Color(white: 0.76, opacity: 0.18)
    }

    var rowAlternateFill: Color {
        isWhiteModeEnabled ? toolbarBackground : panelBackgroundAlt
    }

    var rowSelectionFill: Color {
        selectedSubtitleSegmentFill
    }

    var rowBaseText: Color { primaryText }

    var gapStroke: Color {
        Color.black
    }

    var inactiveSegmentFill: Color {
        isWhiteModeEnabled ? surfaceRecessed : toolbarBackground
    }

    /// High-contrast subtitle fill used at low zoom (whole timeline visible) where
    /// per-block strokes and boundary arrows are suppressed. The normal dark-mode
    /// inactive fill (~1.5% white) is invisible there, so subtitle regions get an
    /// opaque-enough bar to read as aggregated blocks against the dim gaps.
    /// On-device tuning value. White mode already uses a visible opaque fill.
    var lowZoomAggregatedSubtitleFill: Color {
        isWhiteModeEnabled ? surfaceRecessed : border.opacity(0.36)
    }

    /// The inactive subtitle-segment fill is almost the background, so this
    /// stroke is the only thing that delimits a subtitle block: 3:1 applies.
    var inactiveSegmentStroke: Color {
        border
    }

    var subtleControlFill: Color {
        toolbarBackground
    }

    /// Same argument as `inactiveSegmentStroke`: the subtle control's fill is
    /// within a hair of the panel, so the outline identifies the control.
    var subtleControlStroke: Color {
        border
    }

    var badgeBackground: Color {
        toolbarBackground
    }

    var badgeShadow: Color {
        .clear
    }

    // MARK: - Taption Studio Soft decorative surfaces

    /// Raised card material for Home, settings groups and non-modal editor
    /// chrome. It stays inside the selected theme family; accents and semantic
    /// warning colors remain unchanged.
    var cardBackground: Color {
        popupBackground
    }

    /// Low-emphasis outline used only where shape needs separation. Functional
    /// focus, selection and warning borders continue to use their stronger
    /// semantic tokens.
    var cardBorder: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.10)
            : Color.white.opacity(0.10)
    }

    /// Decorative separator for cards and control islands. Timeline boundaries
    /// deliberately continue to use `border`, `divider` and segment strokes.
    var decorativeDivider: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.09)
            : Color.white.opacity(0.09)
    }

    /// Filled selected state for segmented controls and compact tool buttons.
    var selectedControlFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.14)
            : accentPrimary.opacity(0.18)
    }

    /// Marker previews are informational chrome; destructive red remains
    /// reserved for delete and error actions.
    var markerInformationAccent: Color {
        infoAccentColor
    }

    // MARK: - Timeline marker content roles

    /// Marker flags communicate persisted content, not the selected theme's
    /// primary accent.  Keeping the four roles here gives dark, light and
    /// split themes one contrast-reviewed owner while preserving the semantic
    /// red / blue / yellow / green meaning across every marker surface.
    var markerUnannotatedAccent: Color {
        destructiveAccent
    }

    var markerChapterAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.00, green: 0.29, blue: 0.74)
            : Color(red: 0.32, green: 0.65, blue: 1.00)
    }

    var markerMemoAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.56, green: 0.38, blue: 0.00)
            : Color(red: 1.00, green: 0.80, blue: 0.24)
    }

    var markerChapterAndMemoAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.00, green: 0.42, blue: 0.20)
            : Color(red: 0.29, green: 0.84, blue: 0.49)
    }

    func markerFlagAccent(for contentKind: TimelineMarkerContentKind) -> Color {
        switch contentKind {
        case .unannotated:
            markerUnannotatedAccent
        case .chapter:
            markerChapterAccent
        case .memo:
            markerMemoAccent
        case .chapterAndMemo:
            markerChapterAndMemoAccent
        }
    }

    /// Warning preview cards intentionally dim their own raised surface to
    /// 70%, rather than borrowing a generic black scrim.  The role keeps text
    /// contrast and theme ownership intact in white, dark and split modes.
    var warningPreviewDimmedBackground: Color {
        popupBackground.opacity(0.70)
    }

    var floatingCardShadow: Color {
        Color.black.opacity(isWhiteModeEnabled ? 0.12 : 0.30)
    }

    // MARK: - Legacy white-on-dark chrome

    /// Chrome written before the palette existed reads `Color.white.opacity(x)`
    /// on a dark surface. On a light surface that is invisible.
    ///
    /// `chromeInk` is for FOREGROUND use — text, glyphs, strokes. Dark mode
    /// returns exactly the original literal, byte-identical; white mode returns
    /// the ink-side equivalent. The two sides are not symmetric (black ink needs
    /// more coverage than a white wash to reach the same weight), so white mode
    /// applies one monotone curve: relative emphasis order is preserved, and
    /// everything the original used as body text lands above 4.5:1.
    func chromeInk(_ darkWashOpacity: Double) -> Color {
        isWhiteModeEnabled
            ? Color.black.opacity(Self.inkOpacityOnLight(forWhiteWash: darkWashOpacity))
            : Color.white.opacity(darkWashOpacity)
    }

    /// `chromeWash` is the BACKGROUND counterpart — the faint surface tints that
    /// separate a row or a control from its panel. These must stay faint, so
    /// they scale rather than follow the ink curve.
    func chromeWash(_ darkWashOpacity: Double) -> Color {
        isWhiteModeEnabled
            ? Color.black.opacity(darkWashOpacity * 0.9)
            : Color.white.opacity(darkWashOpacity)
    }

    /// The third role a legacy `Color.white.opacity(x)` plays on a dark popup:
    /// the 1pt outline that delimits a field or a button. `chromeInk` is tuned
    /// for TEXT weight and lands these at 2.4:1 on a light popup, under the
    /// 1.4.11 graphic bar, so outlines resolve to the control stroke instead.
    /// Dark returns the literal unchanged.
    func chromeOutline(_ darkWashOpacity: Double) -> Color {
        isWhiteModeEnabled
            ? subtleControlStroke
            : Color.white.opacity(darkWashOpacity)
    }

    static func inkOpacityOnLight(forWhiteWash darkWashOpacity: Double) -> Double {
        min(1.0, max(0.0, darkWashOpacity) * 0.72 + 0.22)
    }

    // MARK: - Legacy chrome adapters

    /// A chip-shaped control that sits ON editor chrome (the video top rail) or
    /// inside a palette-backed panel: `Canvas`, `Adjust`, the canvas numeric
    /// fields. The old opacity argument is retained at call sites while every
    /// appearance now resolves through the semantic toolbar surface.
    func chromeChipSurface(darkBlackWash _: Double) -> Color { subtleControlFill }

    /// A nested well inside a palette-backed panel (the canvas-size editor
    /// group). Reads as carved-in against the light panel instead of as a hole.
    func chromeWellSurface(darkBlackWash _: Double) -> Color { surfaceRecessed }

    /// The 1pt outline of a `chromeChipSurface` / `chromeWellSurface`. Those
    /// fills sit within a hair of their host surface in white mode, so the
    /// outline is the only thing that identifies the control and the 3:1
    /// graphic bar applies to it. The semantic stroke already clears that bar
    /// on both light and dark surface ramps.
    func chromeControlBorder(darkBorderWash _: Double) -> Color { subtleControlStroke }

    /// Active/selected chips use the full semantic accent in every mode.
    var chromeChipActiveSurface: Color { accentPrimaryStrongFill }

    /// Subtitle/clip boundary arrows are a white body with a black rim. On a
    /// light lane that reads inverted, so white mode swaps the pair and keeps
    /// the exact same weights. `DiamondGuideLineView` already flips this way.
    var boundaryArrowFill: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.56)
            : Color.white.opacity(0.56)
    }

    var boundaryArrowStroke: Color {
        isWhiteModeEnabled
            ? Color.white.opacity(0.92)
            : Color.black.opacity(0.92)
    }

    // MARK: - Speaker slot chrome

    /// Chrome hex for a stored `SpeakerSlot.colorHex`. Views must route the
    /// speaker badge through this instead of the stored hex, which stays the
    /// persisted SRT/subtitle-style identity.
    func speakerSlotChromeHex(for storedHex: String) -> String {
        SpeakerSlotChromePalette.chromeHex(for: storedHex, isWhiteModeEnabled: isWhiteModeEnabled)
    }

    var speakerSlotUnassignedChrome: Color {
        SpeakerSlotChromePalette.unassignedChrome(isWhiteModeEnabled: isWhiteModeEnabled)
    }

    var speakerSlotUnassignedGlyph: Color {
        SpeakerSlotChromePalette.unassignedGlyph(isWhiteModeEnabled: isWhiteModeEnabled)
    }

    var speakerSlotUnmappedChrome: Color {
        SpeakerSlotChromePalette.unmappedSpeakerChrome(isWhiteModeEnabled: isWhiteModeEnabled)
    }
}
