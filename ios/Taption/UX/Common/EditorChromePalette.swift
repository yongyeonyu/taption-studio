import Foundation
import SwiftUI
import TaptionCoreEngine
import UIKit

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
    case fluorescentSplit = "fluorescent-split"
    case neonSplit = "neon-split"
    case monoContrast = "mono-contrast"
    case cobaltSplit = "cobalt-split"
    case watercolorSplit = "watercolor-split"
    // Owner (666 follow-up): eye-strain palettes. Every surface, ink and
    // accent in these two is drawn from the warm half of the wheel
    // (0-90 degrees), so the blue channel is always the smallest of the three
    // and never exceeds 90% of red. See `LowBlueChromeContract`.
    case amberShieldLight = "amber-shield-light"
    case amberShieldDark = "amber-shield-dark"

    // Theme-slot references are visual starting points, not persisted names.
    // The three mains are blue/Obsidian Gold, arctic/Ivory Gold and
    // aurora/Gold Split; the rest carry one F1 signature accent each:
    // orange/Papaya, green/Viper Green, yellow/Sky Blue, violet/Silver Teal,
    // amber-dark/Scuderia Red, rose/BWT Pink, sage/Racing Green,
    // sand/Bull Navy, lavender/Enstone Blue, amber-light/Kannapolis Red,
    // mono/Petronas Split and cobalt/Bull Split. Each keeps its own semantic
    // color family; former team slots persisting older raw values keep them.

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
        case .auroraContrast, .fluorescentSplit, .neonSplit,
             .monoContrast, .cobaltSplit, .watercolorSplit:
            return .split
        case .amberShieldLight:
            return .light
        case .amberShieldDark:
            return .dark
        }
    }

    var splitArrangement: SplitArrangement? {
        switch self {
        case .auroraContrast, .fluorescentSplit, .neonSplit:
            return .lightUpperDarkLower
        case .monoContrast, .cobaltSplit, .watercolorSplit:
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

    /// Owner ("화이트 테마에서 화이트 색상을 퓨어 화이트 말고 웜 화이트로, 화이트
    /// 모드 별로 단계별 적용"): all six light-mode choices stay in their
    /// persisted/menu order and form ONE warm-white ramp across that order.
    /// Rank 1 is the near-neutral paper white (never `#FFFFFF`); each step
    /// lowers the blue channel and raises the red-minus-blue warmth of every
    /// surface slot, so rank 6 is the fully warm low-blue paper.
    ///
    /// Do not infer this from raw values: settings persistence relies on those
    /// identifiers staying put, and the ramp is menu order, not enum spelling.
    /// `nil` means the palette is not a light-mode surface at all.
    var warmWhiteSurfaceRank: Int? {
        switch self {
        case .arcticBlue:
            return 1
        case .rosePaper:
            return 2
        case .sageStudio:
            return 3
        case .warmSand:
            return 4
        case .lavenderFog:
            return 5
        case .amberShieldLight:
            return 6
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
                // Obsidian Gold: deep neutral near-black (never 0x000000) with
                // warm white ink so the gold family reads as jewelry, not
                // warning chrome. The raw `.blue` id remains the migration-safe
                // default.
                app: 0x141519, panel: 0x1B1D22, elevated: 0x24272E,
                recessed: 0x0C0D10, toolbar: 0x17191E, topRail: 0x101116,
                scroll: 0x1B1D22, touchWidget: 0x14161B,
                primaryInk: 0xF6F4EE, secondaryInk: 0xD8D4C9, mutedInk: 0xA9A69B
            )
        case .orange:
            return EditorThemeSurfaceDesign(
                // Papaya: warm anthracite so the papaya signal stays the only
                // hot element on the surface.
                app: 0x100D0A, panel: 0x18140F, elevated: 0x231D16,
                recessed: 0x080605, toolbar: 0x130F0B, topRail: 0x0B0907,
                scroll: 0x18140F, touchWidget: 0x100D0A,
                primaryInk: 0xF7F3EE, secondaryInk: 0xDCD2C6, mutedInk: 0xAFA294
            )
        case .green:
            return EditorThemeSurfaceDesign(
                // Viper Green: black-green garage surfaces under a neon green
                // signature.
                app: 0x0A1715, panel: 0x10231F, elevated: 0x1A342D,
                recessed: 0x06100E, toolbar: 0x0B1C18, topRail: 0x07130F,
                scroll: 0x10231F, touchWidget: 0x0A1915,
                primaryInk: 0xF0F7F2, secondaryInk: 0xC9DED0, mutedInk: 0x99B6A3
            )
        case .yellow:
            return EditorThemeSurfaceDesign(
                // Sky Blue: deep blue-slate surfaces that keep the sky accent
                // luminous without turning the chrome navy-on-navy.
                app: 0x0B1218, panel: 0x121C24, elevated: 0x1C2A35,
                recessed: 0x060B0F, toolbar: 0x0E171E, topRail: 0x080F14,
                scroll: 0x121C24, touchWidget: 0x0B141B,
                primaryInk: 0xF2F7FB, secondaryInk: 0xCCDAE4, mutedInk: 0x9BB0BE
            )
        case .violetNoir:
            return EditorThemeSurfaceDesign(
                // Silver Teal: carbon black and titanium under the teal
                // signature.
                app: 0x0B0C0F, panel: 0x15181D, elevated: 0x242930,
                recessed: 0x040506, toolbar: 0x101317, topRail: 0x08090B,
                scroll: 0x15181D, touchWidget: 0x0C0E11,
                primaryInk: 0xF1F3F5, secondaryInk: 0xD4D9DF, mutedInk: 0xAAB3BE
            )
        case .arcticBlue:
            return EditorThemeSurfaceDesign(
                // Ivory Gold under warm-white RANK 1: the coolest, brightest
                // paper of the ramp — the closest the menu gets to pure white
                // while never being it. The gold accent still carries the
                // theme's identity; the surface only holds a 3-step
                // red-over-blue warmth so the ramp has somewhere to climb.
                app: 0xF4F4F1, panel: 0xFBFAF8, elevated: 0xFDFBFA,
                recessed: 0xE9E8E5, toolbar: 0xF0EDEC, topRail: 0xF1F1EE,
                scroll: 0xF9F7F6, touchWidget: 0xF9F7F6,
                primaryInk: 0x211E18, secondaryInk: 0x453F35, mutedInk: 0x615A4C
            )
        case .rosePaper:
            return EditorThemeSurfaceDesign(
                // BWT Pink, warm-white RANK 2: one step warmer than rank 1,
                // with the rose cast kept as red-over-green on the deeper
                // slots. No slot is pure white.
                app: 0xF8F3EF, panel: 0xFCFAF4, elevated: 0xFDFBF6,
                recessed: 0xEEE7E3, toolbar: 0xF4ECEA, topRail: 0xF5F0EC,
                scroll: 0xFAF7F2, touchWidget: 0xFAF7F2,
                primaryInk: 0x231A1E, secondaryInk: 0x4A3D42, mutedInk: 0x655157
            )
        case .sageStudio:
            return EditorThemeSurfaceDesign(
                // Racing Green, warm-white RANK 3: warmer paper that keeps the
                // sage identity as green-over-red while the blue channel keeps
                // dropping. No slot is pure white.
                app: 0xF2F6E3, panel: 0xF9FCEB, elevated: 0xFAFDEE,
                recessed: 0xE8EAD4, toolbar: 0xECF0DB, topRail: 0xEFF3E0,
                scroll: 0xF6F9E9, touchWidget: 0xF6F9E9,
                primaryInk: 0x1B231D, secondaryInk: 0x3E4A41, mutedInk: 0x59665C
            )
        case .warmSand:
            return EditorThemeSurfaceDesign(
                // Bull Navy, warm-white RANK 4: the paper is now clearly warm
                // sand rather than neutral white, which is what makes the navy
                // accent read as ink on paper.
                app: 0xF9F4E2, panel: 0xFDFAE7, elevated: 0xFDFBEB,
                recessed: 0xEDE9D0, toolbar: 0xF3EED9, topRail: 0xF6F1DF,
                scroll: 0xFBF8E7, touchWidget: 0xFBF8E7,
                primaryInk: 0x202327, secondaryInk: 0x464B51, mutedInk: 0x62686F
            )
        case .lavenderFog:
            return EditorThemeSurfaceDesign(
                // Enstone Blue, warm-white RANK 5: cream paper under the azure
                // signature and graphite controls — the last step before the
                // low-blue rank 6.
                app: 0xF8F5D9, panel: 0xFDFBE0, elevated: 0xFDFCE4,
                recessed: 0xEFE9C7, toolbar: 0xF5EED1, topRail: 0xF5F2D6,
                scroll: 0xFCF8E1, touchWidget: 0xFCF8E1,
                primaryInk: 0x202428, secondaryInk: 0x464B50, mutedInk: 0x60666B
            )
        case .auroraContrast:
            return EditorThemeSurfaceDesign(
                // Gold Split: warm cream editor over a near-black gold-tinted
                // touch island.
                app: 0xF6F4ED, panel: 0xFBF8F0, elevated: 0xFCF9F1,
                recessed: 0xE6E7DE, toolbar: 0xEEF1E9, topRail: 0xE8EBE2,
                scroll: 0xF9F7F0, touchWidget: 0x24201A,
                primaryInk: 0x102125, secondaryInk: 0x405B61, mutedInk: 0x526A70
            )
        case .fluorescentSplit:
            return EditorThemeSurfaceDesign(
                // Fluorescent Split: soft chartreuse paper over charcoal.
                app: 0xF2F7E8, panel: 0xF8FBEF, elevated: 0xFBFDF5,
                recessed: 0xE0E7D5, toolbar: 0xEBF0E1, topRail: 0xE5EBDD,
                scroll: 0xF6F9EE, touchWidget: 0x171C16,
                primaryInk: 0x172014, secondaryInk: 0x3F4C39, mutedInk: 0x5E6A58
            )
        case .neonSplit:
            return EditorThemeSurfaceDesign(
                // Neon Split: pale violet editor over deep midnight controls.
                app: 0xF3EFFA, panel: 0xF9F6FD, elevated: 0xFCFAFE,
                recessed: 0xE3DDEC, toolbar: 0xECE6F4, topRail: 0xE7E1F0,
                scroll: 0xF7F3FB, touchWidget: 0x101225,
                primaryInk: 0x21162F, secondaryInk: 0x4D3E5D, mutedInk: 0x6C5E79
            )
        case .monoContrast:
            return EditorThemeSurfaceDesign(
                // Petronas Split: graphite editor over a warm porcelain touch
                // island.
                app: 0x181A1F, panel: 0x23262D, elevated: 0x30343D,
                recessed: 0x101216, toolbar: 0x1E2127, topRail: 0x121419,
                scroll: 0x23262D, touchWidget: 0xF5F4F1,
                primaryInk: 0xF8F7F4, secondaryInk: 0xD0D1D3, mutedInk: 0xA3A6AC
            )
        case .cobaltSplit:
            return EditorThemeSurfaceDesign(
                // Bull Split: navy-dark editor over a warm parchment touch
                // island, with the flash-yellow signal reserved for accents.
                app: 0x1D2130, panel: 0x2A3043, elevated: 0x384056,
                recessed: 0x161923, toolbar: 0x252A3B, topRail: 0x181B28,
                scroll: 0x2A3043, touchWidget: 0xF3EFE5,
                primaryInk: 0xF4F7FF, secondaryInk: 0xCBD6F2, mutedInk: 0x9EAFD6
            )
        case .watercolorSplit:
            return EditorThemeSurfaceDesign(
                // Watercolor Split: washed indigo editor over warm paper.
                app: 0x202A35, panel: 0x2B3743, elevated: 0x394754,
                recessed: 0x17202A, toolbar: 0x25313C, topRail: 0x19232D,
                scroll: 0x2B3743, touchWidget: 0xF4ECE4,
                primaryInk: 0xF4F7F8, secondaryInk: 0xD1DBDF, mutedInk: 0xA6B5BB
            )
        case .amberShieldLight:
            return EditorThemeSurfaceDesign(
                // Kannapolis Red: warm paper white under the racing-red
                // signature. This is the low-blue white option and the top of
                // the ramp — warm-white RANK 6 in the persisted menu. Its
                // surfaces are unchanged; every lighter rank was tuned to
                // approach them monotonically.
                app: 0xF8E9D0, panel: 0xFFF3D9, elevated: 0xFFF5DF,
                recessed: 0xE9D3B5, toolbar: 0xF2DFC4, topRail: 0xF5E5CD,
                scroll: 0xFBEED8, touchWidget: 0xFBEED8,
                primaryInk: 0x2C2118, secondaryInk: 0x4E3B2C, mutedInk: 0x6A5746
            )
        case .amberShieldDark:
            return EditorThemeSurfaceDesign(
                // Scuderia Red: warm charcoal under the racing-red signature.
                // The complete low-blue contract remains intact; the elevated
                // slot sits low enough that the red clears 3:1 on it.
                app: 0x1F1A17, panel: 0x2B231E, elevated: 0x322820,
                recessed: 0x14100D, toolbar: 0x261D18, topRail: 0x18110E,
                scroll: 0x2B231E, touchWidget: 0x1B1511,
                primaryInk: 0xF7E8D0, secondaryInk: 0xDEC6A8, mutedInk: 0xB79D7F
            )
        }
    }

    /// Primary hue that drives selection chrome in either appearance.
    /// This slot is also the swatch's signature dot, so every theme carries
    /// its F1 signature color (or the nearest value its surfaces can hold).
    var darkAccent: Color {
        switch self {
        case .blue: return Color(red: 201.0 / 255.0, green: 162.0 / 255.0, blue: 39.0 / 255.0) // Obsidian gold #C9A227
        case .orange: return Color(red: 255.0 / 255.0, green: 128.0 / 255.0, blue: 0.0) // papaya #FF8000
        case .green: return Color(red: 82.0 / 255.0, green: 226.0 / 255.0, blue: 82.0 / 255.0) // viper green #52E252
        case .yellow: return Color(red: 100.0 / 255.0, green: 196.0 / 255.0, blue: 255.0 / 255.0) // sky blue #64C4FF
        case .violetNoir: return Color(red: 39.0 / 255.0, green: 244.0 / 255.0, blue: 210.0 / 255.0) // silver teal #27F4D2
        // Light-appearance themes are always white mode (`whiteModeEnabled ==
        // prefersLightAppearance`), so their accents are white-mode values and
        // must clear 3:1 against the light panel/recessed surfaces plus 4.5:1
        // under a white label. Hue family preserved; lightness lowered only as
        // far as the bars require.
        case .arcticBlue: return Color(red: 143.0 / 255.0, green: 108.0 / 255.0, blue: 0.0) // ivory gold, darkened for white mode
        case .rosePaper: return Color(red: 214.0 / 255.0, green: 22.0 / 255.0, blue: 158.0 / 255.0) // BWT pink, darkened for white mode
        case .sageStudio: return Color(red: 28.0 / 255.0, green: 126.0 / 255.0, blue: 93.0 / 255.0) // racing green, darkened for white mode
        case .warmSand: return Color(red: 30.0 / 255.0, green: 42.0 / 255.0, blue: 82.0 / 255.0) // bull navy #1E2A52
        case .lavenderFog: return Color(red: 0.0, green: 121.0 / 255.0, blue: 174.0 / 255.0) // enstone blue, darkened for white mode
        case .auroraContrast: return Color(red: 131.0 / 255.0, green: 98.0 / 255.0, blue: 0.0) // split gold, darkened for its light upper
        case .fluorescentSplit: return Color(red: 48.0 / 255.0, green: 112.0 / 255.0, blue: 0.0)
        case .neonSplit: return Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0)
        case .monoContrast: return Color(red: 15.0 / 255.0, green: 122.0 / 255.0, blue: 110.0 / 255.0) // petronas teal, deepened for a white label
        case .cobaltSplit: return Color(red: 43.0 / 255.0, green: 58.0 / 255.0, blue: 107.0 / 255.0) // bull split navy #2B3A6B
        case .watercolorSplit: return Color(red: 104.0 / 255.0, green: 168.0 / 255.0, blue: 190.0 / 255.0)
        case .amberShieldLight: return Color(red: 218.0 / 255.0, green: 41.0 / 255.0, blue: 28.0 / 255.0) // kannapolis red #DA291C, low-blue safe
        case .amberShieldDark: return Color(red: 232.0 / 255.0, green: 48.0 / 255.0, blue: 45.0 / 255.0) // scuderia red, green nudged past blue for the low-blue contract
        }
    }

    // MARK: - Per-theme functional color families (owner: switching themes must
    // move whole color families together, complementary-paired — not just the
    // single accent. The blue slot is the migration-safe Obsidian Gold default.)

    /// The old "clip yellow" family: selected clip box, cut-boundary arrows,
    /// clip-jump transport accents, clip scissors. Complement of the primary.
    var clipEmphasis: Color {
        switch self {
        case .blue: return Color(red: 239.0 / 255.0, green: 215.0 / 255.0, blue: 120.0 / 255.0) // champagne gold
        case .orange: return Color(red: 84.0 / 255.0, green: 199.0 / 255.0, blue: 234.0 / 255.0) // papaya's sky complement
        case .green: return Color(red: 199.0 / 255.0, green: 243.0 / 255.0, blue: 107.0 / 255.0) // viper lime
        case .yellow: return Color(red: 255.0 / 255.0, green: 201.0 / 255.0, blue: 100.0 / 255.0) // sky's amber complement
        case .violetNoir: return Color(red: 200.0 / 255.0, green: 208.0 / 255.0, blue: 214.0 / 255.0) // silver
        case .auroraContrast: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .fluorescentSplit: return Color(red: 180.0 / 255.0, green: 32.0 / 255.0, blue: 126.0 / 255.0)
        case .neonSplit: return Color(red: 0.0, green: 120.0 / 255.0, blue: 128.0 / 255.0)
        // Split/surface themes render global chrome on light panels, so their
        // amber is darkened to clear the 3:1 graphic bar.
        case .arcticBlue: return Color(red: 15.0 / 255.0, green: 110.0 / 255.0, blue: 102.0 / 255.0) // deep teal against the gold
        case .lavenderFog: return Color(red: 153.0 / 255.0, green: 107.0 / 255.0, blue: 0.0) // gold against the azure
        case .rosePaper: return Color(red: 67.0 / 255.0, green: 56.0 / 255.0, blue: 202.0 / 255.0) // BWT indigo #4338CA
        case .sageStudio: return Color(red: 95.0 / 255.0, green: 122.0 / 255.0, blue: 0.0) // racing lime, darkened for white mode
        case .warmSand: return Color(red: 138.0 / 255.0, green: 105.0 / 255.0, blue: 0.0) // flash yellow, darkened for white mode
        case .monoContrast: return Color(red: 213.0 / 255.0, green: 219.0 / 255.0, blue: 222.0 / 255.0) // petronas silver
        case .cobaltSplit: return Color(red: 255.0 / 255.0, green: 201.0 / 255.0, blue: 6.0 / 255.0) // flash yellow #FFC906
        case .watercolorSplit: return Color(red: 236.0 / 255.0, green: 164.0 / 255.0, blue: 138.0 / 255.0)
        case .amberShieldLight: return Color(red: 168.0 / 255.0, green: 111.0 / 255.0, blue: 8.0 / 255.0) // low-blue mustard
        case .amberShieldDark: return Color(red: 241.0 / 255.0, green: 184.0 / 255.0, blue: 75.0 / 255.0) // low-blue mustard
        }
    }

    /// The old "subtitle blue" family: subtitle scissors, unselected clip box.
    /// Must contrast with clipEmphasis inside every theme.
    var subtitleCutTint: Color {
        switch self {
        case .blue: return Color(red: 200.0 / 255.0, green: 207.0 / 255.0, blue: 214.0 / 255.0) // platinum against the gold
        // Drives `inactiveWaveformAccent`, which renders on the recessed
        // (darkest light) surface, so the light themes need >= 3:1 there.
        case .arcticBlue: return Color(red: 106.0 / 255.0, green: 90.0 / 255.0, blue: 54.0 / 255.0) // bronze umber
        case .lavenderFog: return Color(red: 0.0, green: 97.0 / 255.0, blue: 143.0 / 255.0) // deep enstone blue
        case .rosePaper: return Color(red: 142.0 / 255.0, green: 37.0 / 255.0, blue: 100.0 / 255.0) // deep plum pink
        case .sageStudio: return Color(red: 17.0 / 255.0, green: 102.0 / 255.0, blue: 94.0 / 255.0) // deep green-teal
        case .warmSand: return Color(red: 43.0 / 255.0, green: 58.0 / 255.0, blue: 107.0 / 255.0) // lighter navy stroke #2B3A6B
        case .auroraContrast: return Color(red: 107.0 / 255.0, green: 90.0 / 255.0, blue: 46.0 / 255.0) // bronze against the split gold
        case .fluorescentSplit: return Color(red: 65.0 / 255.0, green: 94.0 / 255.0, blue: 20.0 / 255.0)
        case .neonSplit: return Color(red: 80.0 / 255.0, green: 62.0 / 255.0, blue: 130.0 / 255.0)
        case .monoContrast: return Color(red: 147.0 / 255.0, green: 233.0 / 255.0, blue: 220.0 / 255.0) // pale petronas teal
        case .cobaltSplit: return Color(red: 92.0 / 255.0, green: 143.0 / 255.0, blue: 230.0 / 255.0) // bull sky blue
        case .watercolorSplit: return Color(red: 176.0 / 255.0, green: 210.0 / 255.0, blue: 220.0 / 255.0)
        case .amberShieldLight: return Color(red: 122.0 / 255.0, green: 63.0 / 255.0, blue: 34.0 / 255.0) // low-blue terracotta
        case .amberShieldDark: return Color(red: 231.0 / 255.0, green: 166.0 / 255.0, blue: 109.0 / 255.0) // low-blue terracotta
        case .orange: return Color(red: 245.0 / 255.0, green: 180.0 / 255.0, blue: 124.0 / 255.0) // pale papaya
        case .green: return Color(red: 129.0 / 255.0, green: 230.0 / 255.0, blue: 181.0 / 255.0) // viper mint
        case .yellow: return Color(red: 168.0 / 255.0, green: 220.0 / 255.0, blue: 255.0 / 255.0) // pale sky
        case .violetNoir: return Color(red: 165.0 / 255.0, green: 242.0 / 255.0, blue: 228.0 / 255.0) // pale silver teal
        }
    }

    /// The old "silence purple" family: silence lanes, secondary structures.
    var silenceLane: Color {
        switch self {
        case .blue: return Color(red: 204.0 / 255.0, green: 122.0 / 255.0, blue: 59.0 / 255.0) // burnt bronze
        case .orange: return Color(red: 224.0 / 255.0, green: 101.0 / 255.0, blue: 63.0 / 255.0) // papaya ember
        case .green: return Color(red: 240.0 / 255.0, green: 154.0 / 255.0, blue: 114.0 / 255.0) // copper against the green
        case .yellow: return Color(red: 140.0 / 255.0, green: 158.0 / 255.0, blue: 245.0 / 255.0) // periwinkle shift of the sky
        case .violetNoir: return Color(red: 215.0 / 255.0, green: 125.0 / 255.0, blue: 156.0 / 255.0) // rose against the teal
        case .arcticBlue: return Color(red: 156.0 / 255.0, green: 74.0 / 255.0, blue: 33.0 / 255.0) // sienna shift of the gold
        case .lavenderFog: return Color(red: 180.0 / 255.0, green: 59.0 / 255.0, blue: 103.0 / 255.0) // signal rose
        case .rosePaper: return Color(red: 180.0 / 255.0, green: 59.0 / 255.0, blue: 93.0 / 255.0) // pink-red
        case .sageStudio: return Color(red: 180.0 / 255.0, green: 35.0 / 255.0, blue: 120.0 / 255.0) // pink against the green
        case .warmSand: return Color(red: 166.0 / 255.0, green: 28.0 / 255.0, blue: 51.0 / 255.0) // bull signal red
        case .auroraContrast: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .fluorescentSplit: return Color(red: 211.0 / 255.0, green: 72.0 / 255.0, blue: 118.0 / 255.0)
        case .neonSplit: return Color(red: 236.0 / 255.0, green: 72.0 / 255.0, blue: 153.0 / 255.0)
        case .monoContrast: return Color(red: 217.0 / 255.0, green: 91.0 / 255.0, blue: 102.0 / 255.0) // petronas red signal
        case .cobaltSplit: return Color(red: 214.0 / 255.0, green: 26.0 / 255.0, blue: 50.0 / 255.0) // bull red
        case .watercolorSplit: return Color(red: 214.0 / 255.0, green: 132.0 / 255.0, blue: 146.0 / 255.0)
        case .amberShieldLight: return Color(red: 163.0 / 255.0, green: 74.0 / 255.0, blue: 60.0 / 255.0) // low-blue terracotta red
        case .amberShieldDark: return Color(red: 200.0 / 255.0, green: 107.0 / 255.0, blue: 85.0 / 255.0) // low-blue ember
        }
    }

    /// The old "cyan info" family: zoom badge, recognized-voice text.
    var infoAccent: Color {
        switch self {
        case .blue: return Color(red: 234.0 / 255.0, green: 223.0 / 255.0, blue: 180.0 / 255.0) // champagne mist
        case .orange: return Color(red: 127.0 / 255.0, green: 215.0 / 255.0, blue: 239.0 / 255.0) // cool telemetry against papaya
        case .green: return Color(red: 141.0 / 255.0, green: 231.0 / 255.0, blue: 208.0 / 255.0) // viper mint telemetry
        case .yellow: return Color(red: 127.0 / 255.0, green: 227.0 / 255.0, blue: 240.0 / 255.0) // cyan shift of the sky
        case .violetNoir: return Color(red: 111.0 / 255.0, green: 224.0 / 255.0, blue: 234.0 / 255.0) // cyan shift of the teal
        // Also drives `recognizedVoiceInputTextAccent`, which is TEXT, so the
        // light themes are held to 4.5:1 rather than the 3:1 graphic bar.
        case .arcticBlue: return Color(red: 110.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // deep olive gold
        case .rosePaper: return Color(red: 157.0 / 255.0, green: 23.0 / 255.0, blue: 77.0 / 255.0) // deep pink #9D174D
        case .lavenderFog: return Color(red: 15.0 / 255.0, green: 90.0 / 255.0, blue: 128.0 / 255.0) // deep azure
        case .sageStudio: return Color(red: 21.0 / 255.0, green: 99.0 / 255.0, blue: 83.0 / 255.0) // deep racing green
        case .warmSand: return Color(red: 39.0 / 255.0, green: 74.0 / 255.0, blue: 143.0 / 255.0) // lifted navy
        case .auroraContrast: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0)
        case .fluorescentSplit: return Color(red: 52.0 / 255.0, green: 99.0 / 255.0, blue: 16.0 / 255.0)
        case .neonSplit: return Color(red: 71.0 / 255.0, green: 69.0 / 255.0, blue: 153.0 / 255.0)
        case .monoContrast: return Color(red: 98.0 / 255.0, green: 217.0 / 255.0, blue: 238.0 / 255.0) // petronas telemetry cyan
        case .cobaltSplit: return Color(red: 79.0 / 255.0, green: 200.0 / 255.0, blue: 240.0 / 255.0) // bull telemetry cyan
        case .watercolorSplit: return Color(red: 126.0 / 255.0, green: 198.0 / 255.0, blue: 214.0 / 255.0)
        case .amberShieldLight: return Color(red: 122.0 / 255.0, green: 91.0 / 255.0, blue: 12.0 / 255.0) // low-blue olive
        case .amberShieldDark: return Color(red: 217.0 / 255.0, green: 180.0 / 255.0, blue: 91.0 / 255.0) // low-blue brass
        }
    }

    /// Existing hot-pink menu selection family.
    var menuSelectionAccent: Color {
        switch self {
        case .blue: return Color(red: 224.0 / 255.0, green: 181.0 / 255.0, blue: 75.0 / 255.0) // bright gold selection
        case .orange: return Color(red: 255.0 / 255.0, green: 166.0 / 255.0, blue: 64.0 / 255.0) // light papaya selection
        case .green: return Color(red: 213.0 / 255.0, green: 247.0 / 255.0, blue: 106.0 / 255.0) // viper lime selection
        case .yellow: return Color(red: 65.0 / 255.0, green: 167.0 / 255.0, blue: 224.0 / 255.0) // deep sky selection
        case .violetNoir: return Color(red: 127.0 / 255.0, green: 247.0 / 255.0, blue: 224.0 / 255.0) // bright teal selection
        case .arcticBlue: return Color(red: 140.0 / 255.0, green: 59.0 / 255.0, blue: 29.0 / 255.0) // russet shift of the gold
        case .lavenderFog: return Color(red: 0.0, green: 107.0 / 255.0, blue: 166.0 / 255.0) // deep azure selection
        case .rosePaper: return Color(red: 198.0 / 255.0, green: 40.0 / 255.0, blue: 120.0 / 255.0) // bright plum selection
        case .sageStudio: return Color(red: 180.0 / 255.0, green: 35.0 / 255.0, blue: 106.0 / 255.0) // pink selection against the green
        case .warmSand: return Color(red: 176.0 / 255.0, green: 33.0 / 255.0, blue: 47.0 / 255.0) // bull crimson selection
        case .auroraContrast: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0)
        case .fluorescentSplit: return Color(red: 128.0 / 255.0, green: 56.0 / 255.0, blue: 0.0)
        case .neonSplit: return Color(red: 145.0 / 255.0, green: 45.0 / 255.0, blue: 226.0 / 255.0)
        case .monoContrast: return Color(red: 84.0 / 255.0, green: 240.0 / 255.0, blue: 212.0 / 255.0) // bright petronas selection
        case .cobaltSplit: return Color(red: 224.0 / 255.0, green: 48.0 / 255.0, blue: 74.0 / 255.0) // bull red selection
        case .watercolorSplit: return Color(red: 231.0 / 255.0, green: 154.0 / 255.0, blue: 145.0 / 255.0)
        case .amberShieldLight: return Color(red: 155.0 / 255.0, green: 77.0 / 255.0, blue: 30.0 / 255.0) // low-blue terracotta
        case .amberShieldDark: return Color(red: 233.0 / 255.0, green: 144.0 / 255.0, blue: 85.0 / 255.0) // low-blue orange
        }
    }

    /// Error/destructive family. Each palette keeps the red error semantic
    /// while tuning its warmth and brightness to its surrounding chrome.
    var destructiveAccent: Color {
        switch self {
        case .blue: return Color(red: 1.0, green: 90.0 / 255.0, blue: 95.0 / 255.0) // error red against the gold
        case .orange, .green, .yellow, .violetNoir: return Color(red: 1.0, green: 107.0 / 255.0, blue: 107.0 / 255.0) // dark-theme error red
        case .arcticBlue, .rosePaper, .sageStudio, .warmSand, .lavenderFog: return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0) // white-mode error red
        case .auroraContrast, .fluorescentSplit, .neonSplit,
             .monoContrast, .watercolorSplit:
            return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0)
        case .cobaltSplit: return Color(red: 220.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0)
        // The two racing-red accents keep destructive as a separate darker
        // red, split by lightness the same way the low-blue #B91C18 pair is.
        case .amberShieldLight: return Color(red: 180.0 / 255.0, green: 35.0 / 255.0, blue: 24.0 / 255.0)
        case .amberShieldDark: return Color(red: 226.0 / 255.0, green: 100.0 / 255.0, blue: 79.0 / 255.0)
        }
    }

    /// Attention/boundary-adjustment family.
    var alertAccent: Color {
        switch self {
        case .blue: return Color(red: 1.0, green: 183.0 / 255.0, blue: 3.0 / 255.0) // hot gold
        case .orange: return Color(red: 228.0 / 255.0, green: 184.0 / 255.0, blue: 74.0 / 255.0) // gold beside the papaya
        case .green: return Color(red: 240.0 / 255.0, green: 181.0 / 255.0, blue: 90.0 / 255.0) // gold beside the green
        case .yellow: return Color(red: 1.0, green: 180.0 / 255.0, blue: 94.0 / 255.0) // amber beside the sky
        case .violetNoir: return Color(red: 240.0 / 255.0, green: 179.0 / 255.0, blue: 90.0 / 255.0) // amber beside the teal
        // Drives the transport stop/pause glyph, so the light themes need the
        // 3:1 graphic bar on both panel and app surfaces.
        case .arcticBlue: return Color(red: 163.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .lavenderFog: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .rosePaper: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .sageStudio: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .warmSand: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .auroraContrast, .fluorescentSplit, .neonSplit,
             .monoContrast, .cobaltSplit, .watercolorSplit:
            return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .amberShieldLight: return Color(red: 166.0 / 255.0, green: 95.0 / 255.0, blue: 12.0 / 255.0) // low-blue amber
        case .amberShieldDark: return Color(red: 232.0 / 255.0, green: 183.0 / 255.0, blue: 91.0 / 255.0) // low-blue amber
        }
    }

    /// Message/unsaved-text family. The hue follows each palette's signal color.
    var warningAccent: Color {
        switch self {
        case .blue: return Color(red: 1.0, green: 227.0 / 255.0, blue: 71.0 / 255.0) // pale gold
        case .orange: return Color(red: 241.0 / 255.0, green: 210.0 / 255.0, blue: 124.0 / 255.0) // pale gold
        case .green: return Color(red: 233.0 / 255.0, green: 243.0 / 255.0, blue: 149.0 / 255.0) // pale lime
        case .yellow: return Color(red: 1.0, green: 213.0 / 255.0, blue: 138.0 / 255.0) // pale amber
        case .violetNoir: return Color(red: 1.0, green: 210.0 / 255.0, blue: 140.0 / 255.0) // pale amber
        case .arcticBlue: return Color(red: 163.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .lavenderFog: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .rosePaper: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .sageStudio: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .warmSand: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // white-mode amber
        case .auroraContrast: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0)
        case .fluorescentSplit: return Color(red: 103.0 / 255.0, green: 86.0 / 255.0, blue: 0.0)
        case .neonSplit: return Color(red: 111.0 / 255.0, green: 75.0 / 255.0, blue: 151.0 / 255.0)
        case .monoContrast: return Color(red: 146.0 / 255.0, green: 64.0 / 255.0, blue: 14.0 / 255.0)
        case .cobaltSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .watercolorSplit: return Color(red: 229.0 / 255.0, green: 188.0 / 255.0, blue: 128.0 / 255.0)
        case .amberShieldLight: return Color(red: 138.0 / 255.0, green: 90.0 / 255.0, blue: 0.0) // low-blue gold
        case .amberShieldDark: return Color(red: 240.0 / 255.0, green: 207.0 / 255.0, blue: 120.0 / 255.0) // low-blue pale gold
        }
    }

    /// Obsidian Gold's subtitle-preview yellow is slightly brighter than the
    /// generic warning family, keeping the preview legible without changing
    /// its role.
    var subtitlePreviewAccent: Color {
        self == .blue
            ? Color(red: 1.0, green: 227.0 / 255.0, blue: 71.0 / 255.0)
            : warningAccent
    }

    /// Obsidian Gold's selected-clip playhead keeps a warm gold edge against
    /// the near-black editor chrome.
    var clipPlayheadAccent: Color {
        self == .blue
            ? Color(red: 1.0, green: 216.0 / 255.0, blue: 74.0 / 255.0)
            : clipEmphasis
    }

    /// Existing magenta dirty-timing family.
    var timingEditAccent: Color {
        switch self {
        case .blue: return Color(red: 1.0, green: 107.0 / 255.0, blue: 138.0 / 255.0) // timing pink
        case .orange: return Color(red: 231.0 / 255.0, green: 123.0 / 255.0, blue: 145.0 / 255.0) // red-pink
        case .green: return Color(red: 241.0 / 255.0, green: 141.0 / 255.0, blue: 177.0 / 255.0) // pink
        case .yellow: return Color(red: 242.0 / 255.0, green: 154.0 / 255.0, blue: 172.0 / 255.0) // pink
        case .violetNoir: return Color(red: 235.0 / 255.0, green: 148.0 / 255.0, blue: 175.0 / 255.0) // pink
        case .arcticBlue: return Color(red: 180.0 / 255.0, green: 35.0 / 255.0, blue: 93.0 / 255.0) // white-mode pink
        case .lavenderFog: return Color(red: 157.0 / 255.0, green: 23.0 / 255.0, blue: 73.0 / 255.0) // white-mode red-pink
        case .rosePaper: return Color(red: 190.0 / 255.0, green: 35.0 / 255.0, blue: 83.0 / 255.0) // white-mode pink
        case .sageStudio: return Color(red: 157.0 / 255.0, green: 23.0 / 255.0, blue: 77.0 / 255.0) // white-mode pink
        case .warmSand: return Color(red: 137.0 / 255.0, green: 35.0 / 255.0, blue: 43.0 / 255.0) // white-mode red
        case .auroraContrast: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .fluorescentSplit: return Color(red: 170.0 / 255.0, green: 48.0 / 255.0, blue: 118.0 / 255.0)
        case .neonSplit: return Color(red: 119.0 / 255.0, green: 58.0 / 255.0, blue: 210.0 / 255.0)
        case .monoContrast: return Color(red: 91.0 / 255.0, green: 33.0 / 255.0, blue: 182.0 / 255.0)
        case .cobaltSplit: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0) // #BE185D
        case .watercolorSplit: return Color(red: 214.0 / 255.0, green: 126.0 / 255.0, blue: 154.0 / 255.0)
        case .amberShieldLight: return Color(red: 160.0 / 255.0, green: 75.0 / 255.0, blue: 59.0 / 255.0) // low-blue timing
        case .amberShieldDark: return Color(red: 217.0 / 255.0, green: 135.0 / 255.0, blue: 99.0 / 255.0) // low-blue timing
        }
    }

    /// Resting/moving playhead colors keep their blue-theme green/purple identity.
    var playheadRestingAccent: Color {
        switch self {
        case .blue: return Color(red: 66.0 / 255.0, green: 245.0 / 255.0, blue: 123.0 / 255.0) // green signal
        case .orange: return Color(red: 71.0 / 255.0, green: 215.0 / 255.0, blue: 160.0 / 255.0) // green signal
        case .green: return Color(red: 87.0 / 255.0, green: 227.0 / 255.0, blue: 137.0 / 255.0) // green signal
        case .yellow: return Color(red: 102.0 / 255.0, green: 224.0 / 255.0, blue: 160.0 / 255.0) // green signal
        case .violetNoir: return Color(red: 96.0 / 255.0, green: 217.0 / 255.0, blue: 139.0 / 255.0) // green signal
        case .arcticBlue: return Color(red: 38.0 / 255.0, green: 122.0 / 255.0, blue: 66.0 / 255.0) // white-mode green
        case .lavenderFog: return Color(red: 38.0 / 255.0, green: 122.0 / 255.0, blue: 66.0 / 255.0) // white-mode green
        case .rosePaper: return Color(red: 38.0 / 255.0, green: 122.0 / 255.0, blue: 74.0 / 255.0) // white-mode green
        case .sageStudio: return Color(red: 38.0 / 255.0, green: 122.0 / 255.0, blue: 66.0 / 255.0) // white-mode green
        case .warmSand: return Color(red: 38.0 / 255.0, green: 122.0 / 255.0, blue: 66.0 / 255.0) // white-mode green
        case .auroraContrast, .fluorescentSplit, .neonSplit,
             .monoContrast, .cobaltSplit, .watercolorSplit:
            return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0)
        case .amberShieldLight: return Color(red: 92.0 / 255.0, green: 127.0 / 255.0, blue: 39.0 / 255.0) // low-blue olive
        case .amberShieldDark: return Color(red: 167.0 / 255.0, green: 200.0 / 255.0, blue: 92.0 / 255.0) // low-blue olive
        }
    }

    /// Owner (build 35 device pass): "자막 세그먼트 하이라이트가 반반 마지막
    /// 테마의 경우 구분이 잘 안됨." — superseded on the color itself by the
    /// 2026-08-05 instruction below ("빨강색은 에러 색과 겹치니 교체"), which
    /// keeps the requirement (a distinguishable highlight) and drops the red.
    ///
    /// A split palette carries ONE accent across two polarities. Bull Split's
    /// `darkAccent` is the deep navy #2B3A6B because it has to hold a white
    /// label on the theme's LIGHT lower island — and on the DARK upper editor
    /// that same navy left the selected subtitle block at 1.20:1 against the
    /// timeline panel and 1.30:1 against its unselected neighbours. There was
    /// nothing to see.
    ///
    /// This slot lets a theme repaint the subtitle-segment highlight without
    /// moving `accentPrimary`, which every other surface (including that light
    /// island) still depends on. `nil` keeps the shipped accent.
    ///
    /// Gold Split is NOT overridden: it draws its timeline on a light editor
    /// and its accent measures 5.33:1 there
    /// (`EditorSubtitleSegmentHighlightTests` measures all three rather than
    /// asserting it).
    ///
    /// Owner (2026-08-05): the bar for an overridden highlight is 3.5:1 — not
    /// the bare 3:1 graphic minimum — on all three surfaces a selected block is
    /// seen against (lane, unselected neighbour, gap), because "구분이 잘 안됨"
    /// was about telling shapes apart, not about passing an audit.
    var subtitleSegmentHighlightOverride: Color? {
        switch self {
        case .cobaltSplit:
            // Owner (2026-08-05): the previous #FF3754 was this theme's own
            // bull red lit for the dark lane — and that is exactly why it had
            // to go: at 351deg it sat on top of the error/destructive family
            // (#DC2626 destructive, #E0304A selection, #D61A32 silence, and
            // the red `markerUnannotatedAccent` flag), so a selected subtitle
            // block read as an error state.
            //
            // The replacement is MEASURED, not picked: every other color this
            // theme draws in or over the timeline lane occupies
            // 0/17/35/44/47deg (error, alert, warning, memo flag, clip +
            // selected-gap amber), 143/163deg (chapter+memo flag, resting
            // playhead) and 195-226deg (telemetry cyan, waveform steel,
            // chapter flag, sky, navy accent). The widest unoccupied arc is
            // 47->143deg, whose center is 95deg. This green sits at 94.4deg —
            // 47deg from the nearest lane color in either direction, the
            // maximum any hue can hold here — and measures 8.01:1 on the lane,
            // 8.72:1 on an unselected neighbour and 8.41:1 on a gap.
            //
            // Rejected with numbers: the flash amber #FFC906 (8.49:1) IS
            // `selectedGapStroke`, so a selected gap and a selected subtitle
            // block would be one color; the telemetry cyan #4FC8F0 (6.77:1) IS
            // `markerInformationAccent` and sits 9deg from the waveform steel,
            // i.e. blue chrome on a navy theme.
            return Color(red: 138.0 / 255.0, green: 224.0 / 255.0, blue: 74.0 / 255.0) // #8AE04A
        case .monoContrast:
            // Owner (2026-08-05), resolving the gap the build-35 pass reported
            // and left open: Petronas Split's teal `accentPrimary` (#0F7A6E)
            // measured 2.91:1 on its graphite lane — below even the 3:1
            // graphic bar. The teal identity is kept exactly (hue 173.2deg,
            // saturation 0.877, both within 0.3deg / 0.002 of the accent); only
            // the value is lifted 122 -> 160, which puts the outline at 4.66:1
            // on the lane, 4.96:1 on an unselected neighbour and 4.83:1 on a
            // gap. `accentPrimary` itself does not move, so the light lower
            // island keeps the deep teal that carries its white label.
            return Color(red: 20.0 / 255.0, green: 160.0 / 255.0, blue: 144.0 / 255.0) // #14A090
        default:
            return nil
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
        self == .blue ? Color(red: 1.0, green: 210.0 / 255.0, blue: 0.0) : clipEmphasis
    }

    var selectedGapStrokeBase: Color {
        self == .blue ? Color(red: 1.0, green: 230.0 / 255.0, blue: 109.0 / 255.0) : clipEmphasis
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

    /// The global canvas bridges a split theme's upper editor and lower
    /// direct-control surface. The neutral middle stop prevents a hard
    /// light/dark seam while preserving both theme endpoints.
    var globalCanvasBackgroundStops: [Color] {
        guard hasSplitControlAppearance else { return [surfaceRecessed] }
        return [surfaceDesign.recessed, Color(white: 0.5), surfaceDesign.touchWidget]
    }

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
        switch accentTheme {
        case .amberShieldLight:
            return Color(red: 92.0 / 255.0, green: 127.0 / 255.0, blue: 39.0 / 255.0)
        case .amberShieldDark:
            return Color(red: 167.0 / 255.0, green: 200.0 / 255.0, blue: 92.0 / 255.0)
        default:
            // Owner batch 2026-08-04 #9b (accent restraint): the waveform
            // steps back to a desaturated steel tone — same blue hue family
            // (~204°/214°), saturation lowered ~40% (0.81→0.46 dark,
            // 1.00→0.60 light) — so subtitle content leads. The light value
            // stays ≥3:1 on every light recessed/app surface
            // (EditorChromePaletteWhiteModeContrastTests).
            return isWhiteModeEnabled
                ? Color(red: 0.25, green: 0.41, blue: 0.62)
                : Color(red: 0.43, green: 0.65, blue: 0.80)
        }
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
        // One theme repaints this highlight red; the wash opacities are
        // unchanged so the established segment layering keeps its weights.
        let base = accentTheme.subtitleSegmentHighlightOverride
        if let base {
            return base.opacity(isWhiteModeEnabled ? 0.24 : 0.22)
        }
        return isWhiteModeEnabled
            ? accentPrimary.opacity(0.24)
            : darkAccent.opacity(0.22)
    }

    /// The outline that identifies a SELECTED subtitle block. Its fill sits
    /// within a wash of the lane, so this stroke is what the 3:1 graphic bar
    /// actually applies to — the same argument `inactiveSegmentStroke` carries
    /// for unselected blocks. Every surface that draws a selected segment (the
    /// interactive block, the resolver-driven chrome overlay and the retained
    /// vector layer) must read this one token.
    var selectedSubtitleSegmentStroke: Color {
        accentTheme.subtitleSegmentHighlightOverride ?? accentPrimaryStroke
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
    /// Owner batch 2026-08-04 #9a: panel separation reads as brightness steps,
    /// not lines — the hairline alpha is stepped down (0.10 → 0.08/0.06) so
    /// the surface ramp does the separating. Decorative token; exempt from
    /// WCAG 1.4.11 (see EditorChromePaletteWhiteModeContrastTests).
    var cardBorder: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.08)
            : Color.white.opacity(0.06)
    }

    /// Decorative separator for cards and control islands. Timeline boundaries
    /// deliberately continue to use `border`, `divider` and segment strokes.
    /// Owner batch 2026-08-04 #9a: stepped down with `cardBorder` above so
    /// nested groups also separate by brightness step.
    var decorativeDivider: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.07)
            : Color.white.opacity(0.06)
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
    func chromeChipSurface(darkBlackWash _: Double) -> Color {
        isWhiteModeEnabled ? popupBackground : subtleControlFill
    }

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

    // MARK: - Transport pencil ink
    //
    // These two are DERIVED from the roles above, never roles themselves —
    // `EditorPencilInkPolicy.roleColors(of:)` must not list them or the usage
    // frequency it measures would count its own output.

    /// Pencil glyph while the editor is in NORMAL mode. See
    /// `EditorPencilInkPolicy`.
    var pencilNormalInk: Color {
        EditorPencilInkPolicy.selection(for: accentTheme).normalInk
    }

    /// Pencil glyph while the editor is in EDIT mode. The icon's own color is
    /// the mode indicator, so this must stay measurably apart from
    /// `pencilNormalInk`.
    var pencilEditInk: Color {
        EditorPencilInkPolicy.selection(for: accentTheme).editInk
    }
}

// MARK: - Pencil ink policy

/// Owner (2026-08-04): "연필 아이콘은 화이트, 다크, 반반 테마에서 각각의 테마에서
/// 사용 빈도가 가장 낮은 두가지 색으로 적용. 일반, 편집 모드를 두가지 색으로 구분."
///
/// Owner (2026-08-05, build-36 device pass) — SUPERSEDES the color choice
/// above: "연필 아이콘 색 — 되는데 색상을 전체가 파랑 톤이면 파랑색 들어 갔는데
/// 보색으로 넣어."
///
/// The frequency rule shipped and worked, and that is precisely how it failed:
/// the two least-used colors of a blue-toned theme are still blue, so the
/// pencil sank into the tone it was supposed to stand out from. Rarity is not
/// separation. The new rule keeps everything the owner asked for on 08-04 (one
/// pair per theme, out of that theme's own world, two modes told apart by
/// color) and replaces only WHICH two: the ink is now chosen against the
/// theme's overall tone rather than against a usage histogram.
///
/// The transport pencil (`button.video.editSubtitle`) is the one control whose
/// OWN color carries the mode: normal mode paints `pencilNormalInk`, edit mode
/// paints `pencilEditInk`.
///
/// The policy is stated as numbers so it can be pinned rather than eyeballed:
///
/// 1. USAGE FREQUENCY — every zero-argument `Color` role of
///    `EditorChromePalette` (surfaces, borders, text, accents; `roleColors(of:)`
///    is the whole list, in declaration order) is resolved to 8-bit sRGB plus
///    per-mille alpha. Roles that resolve to the same quantized value ARE the
///    same color, and that color's usage count is how many roles land on it.
///    Quantizing is what makes "the same color" a measurement instead of a
///    `Color` identity comparison, which would treat `Color(red: 0.25, …)` and
///    the identical `Color(red: 64 / 255, …)` as two different colors. The
///    histogram no longer picks the ink, but it still reports it.
///
/// 2. DOMINANT TONE — "전체" is what the eye reads as the app's color, which is
///    the large painted areas, not the semantic accents: `toneSurfaceRoleNames`
///    names those roles, resolved out of the SAME role table so there is one
///    place a palette role can go missing. Each is weighted by its chroma
///    (`max-min`), and because a color that several roles land on is visited
///    once per role, the sum is usage-weighted by construction. Summing them as
///    unit vectors on the hue circle and dividing by the role count gives a
///    single `strength`: high only when the surfaces are both tinted AND agree
///    on a hue. Below `minimumDominantToneStrength` the theme has no tone to
///    complement — a genuinely neutral palette — and rule 5 stands unchanged.
///
/// 3. COMPLEMENT — `dominant + 180`, then, for the two `LowBlueChromeContract`
///    themes only, clamped into the warm arc. Their whole point is that no
///    chrome may cross into blue, and the complement of amber is exactly blue,
///    so the target is pulled back to the nearer arc end (90 degrees for an
///    amber dominant — as far from the tone as the eye-strain contract allows)
///    and every resulting ink is re-checked with `satisfies(...)`. A clamped
///    theme that cannot produce a contract-safe ink falls to rule 5 rather than
///    shipping blue.
///
/// 4. SELECT — candidates are the opaque colors of rule 1 that carry a hue at
///    all (`minimumInkChroma`; a near-grey has no hue and cannot be anyone's
///    complement), restricted to `complementaryToleranceDegrees` of the target
///    and ranked by hue distance to it, ties on declaration index. Walk that
///    ranking and take the first two that both clear WCAG 2.1 1.4.11's 3:1
///    graphic bar against the surface the pencil sits on —
///    `controlIslandBackground`, the transport pill's own fill — and that are
///    at least `minimumInkChannelDistance` (64 of 255, a quarter of one
///    channel's range) apart from each other on their strongest channel. The
///    max-channel distance is deliberately the crude measure rather than ΔE:
///    it is exactly reproducible from the reported hex pair.
///
///    If the palette simply has nothing near its own complement — which is
///    common, since a palette is usually built AROUND its tone — the pair is
///    SYNTHESIZED at the target hue instead, at the theme's own mean chromatic
///    saturation, with the two values taken off one descending ladder so the
///    two modes are one hue at two brightnesses. Synthesis is what makes the
///    owner's instruction achievable at all; without it "보색" would silently
///    degrade to "whatever was least used", which is the bug being fixed.
///
/// 5. FALLBACK — a theme with no dominant tone, or one where neither a picked
///    nor a synthesized complementary pair clears the two gates, keeps the
///    08-04 behavior: the frequency ranking, and below that its accent pair
///    (`accentPrimary` / `accentSecondary`) with `usedFallback`. Every step is
///    reported in `Selection.source` so the fifteen-theme table records which
///    rule actually answered.
///
/// The whole table is computed once per process, for all fifteen themes, on
/// first read — not per frame and not per palette value.
nonisolated enum EditorPencilInkPolicy {
    /// WCAG 2.1 1.4.11: an icon is a graphic, not text.
    static let graphicContrastMinimum = 3.0

    /// 8-bit sRGB max-channel distance floor between the two inks.
    static let minimumInkChannelDistance = 64

    /// How far off the exact complement an ink may still sit and count as one.
    /// 45 degrees each way is the split-complementary band: wide enough that a
    /// palette which already carries an opposing family gets to use its own
    /// color, narrow enough that nothing adjacent to the tone can qualify.
    static let complementaryToleranceDegrees = 45.0

    /// A candidate below this chroma is a grey. Greys have no hue, so they can
    /// neither be nor fail to be a complement — they are simply not candidates.
    static let minimumInkChroma = 0.10

    /// Chroma-weighted hue agreement below which a palette has no tone at all.
    ///
    /// Deliberately far below every shipped theme (the lowest measures 0.0124,
    /// the highest 0.1573). An earlier 0.03 sat inside a dense cluster —
    /// 0.0284, 0.0288, 0.0291, 0.0333 — where five thousandths of chroma
    /// decided whether a theme got a completely different pencil. A threshold
    /// that lands in the middle of the data is a coin toss, not a measurement.
    /// This one only answers "is this palette literally colorless", which is
    /// the single case the owner's "전체가 파랑 톤이면" cannot speak to.
    static let minimumDominantToneStrength = 0.005

    /// Saturation band for a synthesized ink, so a pastel theme does not get a
    /// fluorescent pencil and a vivid one does not get a muddy one.
    static let syntheticSaturationRange = 0.45...0.95

    /// What a synthesized ink aims for before it settles for
    /// `graphicContrastMinimum`. Not a new contract — the 3:1 bar is still the
    /// only thing enforced — just a preference so the pencil is not parked on
    /// the legal minimum when the same hue had a more legible value available.
    static let syntheticPreferredContrast = 4.5

    /// Value ladder for a synthesized ink, walked brightest-first. Coarse on
    /// purpose: the pair has to be reproducible from the reported hex, and a
    /// finer step would only move the result by less than one 8-bit level.
    static let syntheticValueLadder: [Double] = stride(from: 1.0, through: 0.15, by: -0.05).map { $0 }

    /// The roles that paint the app's large areas — what "전체" means when the
    /// owner calls a theme blue-toned. Semantic accents (error, warning,
    /// marker, waveform, selection) are deliberately absent: they are spread
    /// around the wheel on purpose and would cancel each other out, and they
    /// are not what gives a theme its cast.
    static let toneSurfaceRoleNames: [String] = [
        "appBackground",
        "topMenuBarBackground",
        "panelBackground",
        "surfaceRecessed",
        "toolbarBackground",
        "panelBackgroundAlt",
        "popupBackground",
        "floatingPopupSurface",
        "bottomMenuBackground",
        "controlIslandBackground",
        "cardBackground",
        "rowAlternateFill"
    ]

    /// Colors that already MEAN something on a timeline surface. The pencil may
    /// not borrow them: an icon that is exactly the chapter-marker blue, the
    /// waveform, the destructive red or the playhead is a false signal, however
    /// well it contrasts.
    ///
    /// The 08-04 frequency rule never reached these — they are not the rarest
    /// colors in any theme. The 08-05 complementary rule aims straight at them,
    /// because on a warm-toned palette the marker and waveform blues are often
    /// the ONLY colors on the opposite side of the wheel. Measured before this
    /// list existed: `sageStudio`, `warmSand` and `lavenderFog` all resolved to
    /// the identical pair `#004ABD` + `#40699E` — one theme's chapter marker
    /// and waveform, issued as three themes' pencils.
    static let reservedSignalRoleNames: Set<String> = [
        "markerInformationAccent",
        "markerUnannotatedAccent",
        "markerChapterAccent",
        "markerMemoAccent",
        "markerChapterAndMemoAccent",
        "waveformBlueAccent",
        "waveformAccent",
        "inactiveWaveformAccent",
        "inactiveClipWaveformSurface",
        "destructiveAccent",
        "accentAlert",
        "playheadRestingAccent",
        "playheadMovingAccent",
        "playbackPlayAccent",
        "playbackStopAccent",
        "selectedGapFill",
        "selectedGapStroke",
        "selectedSubtitleSegmentFill",
        "selectedSubtitleSegmentStroke"
    ]

    /// Which rule actually produced a pair. Recorded rather than inferred, so
    /// the pinned table shows when a theme stopped being able to answer the
    /// owner's 08-05 instruction.
    enum SelectionSource: String, Sendable {
        /// Rule 4, from the theme's own palette.
        case complementaryPalette
        /// Rule 4, synthesized at the target hue.
        case complementarySynthetic
        /// Rule 5, the superseded 08-04 frequency ranking.
        case frequency
    }

    struct RoleColor {
        let role: String
        let color: Color
    }

    /// Quantized sRGB. `red`/`green`/`blue` are 0...255, `alpha` is 0...1000.
    /// Owned by `TaptionCoreEngine.PencilInkColorMath`, together with every
    /// arithmetic step below that is a number rather than a palette lookup.
    typealias Components = PencilInkColorMath.QuantizedColor

    struct Candidate: Equatable {
        let role: String
        let color: Color
        let components: Components
        let usageCount: Int
        let declarationIndex: Int
    }

    struct Selection {
        let normalInk: Color
        let editInk: Color
        let normalRole: String
        let editRole: String
        let normalHex: String
        let editHex: String
        let normalUsageCount: Int
        let editUsageCount: Int
        let normalContrast: Double
        let editContrast: Double
        let inkChannelDistance: Int
        let usedFallback: Bool
        var source: SelectionSource = .frequency
    }

    // MARK: Role table

    /// Every zero-argument `Color` role of `EditorChromePalette`, in
    /// declaration order. Parameterized roles (`chromeInk(_:)`,
    /// `scrollSurface(replacingDark:)`, `markerFlagAccent(for:)` …) are not
    /// listed: they have no single value for a theme. `pencilNormalInk` and
    /// `pencilEditInk` are deliberately absent — they are this table's output.
    ///
    /// `EditorPencilInkPolicyTests` re-derives this list from the source file,
    /// so a new role that is not added here fails the suite instead of silently
    /// skewing the frequency count.
    static func roleColors(of palette: EditorChromePalette) -> [RoleColor] {
        [
            RoleColor(role: "appBackground", color: palette.appBackground),
            RoleColor(role: "topMenuBarBackground", color: palette.topMenuBarBackground),
            RoleColor(role: "panelBackground", color: palette.panelBackground),
            RoleColor(role: "surfaceRecessed", color: palette.surfaceRecessed),
            RoleColor(role: "toolbarBackground", color: palette.toolbarBackground),
            RoleColor(role: "panelBackgroundAlt", color: palette.panelBackgroundAlt),
            RoleColor(role: "border", color: palette.border),
            RoleColor(role: "divider", color: palette.divider),
            RoleColor(role: "primaryText", color: palette.primaryText),
            RoleColor(role: "secondaryText", color: palette.secondaryText),
            RoleColor(role: "mutedText", color: palette.mutedText),
            RoleColor(role: "faintText", color: palette.faintText),
            RoleColor(role: "overlayScrim", color: palette.overlayScrim),
            RoleColor(role: "popupBackground", color: palette.popupBackground),
            RoleColor(role: "popupBorder", color: palette.popupBorder),
            RoleColor(role: "floatingPopupSurface", color: palette.floatingPopupSurface),
            RoleColor(role: "accentPrimary", color: palette.accentPrimary),
            RoleColor(role: "accentSecondary", color: palette.accentSecondary),
            RoleColor(role: "accentWarning", color: palette.accentWarning),
            RoleColor(
                role: "recognizedVoiceInputTextAccent",
                color: palette.recognizedVoiceInputTextAccent
            ),
            RoleColor(role: "infoAccentColor", color: palette.infoAccentColor),
            RoleColor(role: "clipEmphasisAccent", color: palette.clipEmphasisAccent),
            RoleColor(role: "accentAlert", color: palette.accentAlert),
            RoleColor(role: "destructiveAccent", color: palette.destructiveAccent),
            RoleColor(role: "menuSelectionAccent", color: palette.menuSelectionAccent),
            RoleColor(role: "timingEditAccent", color: palette.timingEditAccent),
            RoleColor(role: "playheadRestingAccent", color: palette.playheadRestingAccent),
            RoleColor(role: "playheadMovingAccent", color: palette.playheadMovingAccent),
            RoleColor(role: "playbackPlayAccent", color: palette.playbackPlayAccent),
            RoleColor(role: "playbackStopAccent", color: palette.playbackStopAccent),
            RoleColor(role: "waveformBlueAccent", color: palette.waveformBlueAccent),
            RoleColor(role: "waveformAccent", color: palette.waveformAccent),
            RoleColor(role: "inactiveWaveformAccent", color: palette.inactiveWaveformAccent),
            RoleColor(
                role: "inactiveClipWaveformSurface",
                color: palette.inactiveClipWaveformSurface
            ),
            RoleColor(role: "accentOnPrimary", color: palette.accentOnPrimary),
            RoleColor(role: "accentPrimarySoftFill", color: palette.accentPrimarySoftFill),
            RoleColor(
                role: "selectedSubtitleSegmentFill",
                color: palette.selectedSubtitleSegmentFill
            ),
            RoleColor(
                role: "selectedSubtitleSegmentStroke",
                color: palette.selectedSubtitleSegmentStroke
            ),
            RoleColor(role: "selectedGapFill", color: palette.selectedGapFill),
            RoleColor(role: "accentPrimaryStrongFill", color: palette.accentPrimaryStrongFill),
            RoleColor(role: "accentPrimaryBorder", color: palette.accentPrimaryBorder),
            RoleColor(role: "accentPrimaryStroke", color: palette.accentPrimaryStroke),
            RoleColor(role: "selectedGapStroke", color: palette.selectedGapStroke),
            RoleColor(role: "accentPrimaryOutline", color: palette.accentPrimaryOutline),
            RoleColor(role: "accentTrackpadTouchFill", color: palette.accentTrackpadTouchFill),
            RoleColor(role: "accentTrackpadTouchStroke", color: palette.accentTrackpadTouchStroke),
            RoleColor(role: "touchWidgetBase", color: palette.touchWidgetBase),
            RoleColor(role: "bottomMenuBackground", color: palette.bottomMenuBackground),
            RoleColor(role: "controlIslandBackground", color: palette.controlIslandBackground),
            RoleColor(role: "controlIslandPrimaryText", color: palette.controlIslandPrimaryText),
            RoleColor(role: "controlIslandMutedText", color: palette.controlIslandMutedText),
            RoleColor(role: "controlIslandDivider", color: palette.controlIslandDivider),
            RoleColor(role: "controlIslandSubtleFill", color: palette.controlIslandSubtleFill),
            RoleColor(role: "controlIslandSubtleStroke", color: palette.controlIslandSubtleStroke),
            RoleColor(role: "controlIslandSelectedFill", color: palette.controlIslandSelectedFill),
            RoleColor(role: "layoutCornerHandleStroke", color: palette.layoutCornerHandleStroke),
            RoleColor(role: "touchWidgetBorder", color: palette.touchWidgetBorder),
            RoleColor(role: "trackpadDot", color: palette.trackpadDot),
            RoleColor(role: "rowAlternateFill", color: palette.rowAlternateFill),
            RoleColor(role: "rowSelectionFill", color: palette.rowSelectionFill),
            RoleColor(role: "rowBaseText", color: palette.rowBaseText),
            RoleColor(role: "gapStroke", color: palette.gapStroke),
            RoleColor(role: "inactiveSegmentFill", color: palette.inactiveSegmentFill),
            RoleColor(
                role: "lowZoomAggregatedSubtitleFill",
                color: palette.lowZoomAggregatedSubtitleFill
            ),
            RoleColor(role: "inactiveSegmentStroke", color: palette.inactiveSegmentStroke),
            RoleColor(role: "subtleControlFill", color: palette.subtleControlFill),
            RoleColor(role: "subtleControlStroke", color: palette.subtleControlStroke),
            RoleColor(role: "badgeBackground", color: palette.badgeBackground),
            RoleColor(role: "badgeShadow", color: palette.badgeShadow),
            RoleColor(role: "cardBackground", color: palette.cardBackground),
            RoleColor(role: "cardBorder", color: palette.cardBorder),
            RoleColor(role: "decorativeDivider", color: palette.decorativeDivider),
            RoleColor(role: "selectedControlFill", color: palette.selectedControlFill),
            RoleColor(role: "markerInformationAccent", color: palette.markerInformationAccent),
            RoleColor(role: "markerUnannotatedAccent", color: palette.markerUnannotatedAccent),
            RoleColor(role: "markerChapterAccent", color: palette.markerChapterAccent),
            RoleColor(role: "markerMemoAccent", color: palette.markerMemoAccent),
            RoleColor(
                role: "markerChapterAndMemoAccent",
                color: palette.markerChapterAndMemoAccent
            ),
            RoleColor(
                role: "warningPreviewDimmedBackground",
                color: palette.warningPreviewDimmedBackground
            ),
            RoleColor(role: "floatingCardShadow", color: palette.floatingCardShadow),
            RoleColor(role: "chromeChipActiveSurface", color: palette.chromeChipActiveSurface),
            RoleColor(role: "boundaryArrowFill", color: palette.boundaryArrowFill),
            RoleColor(role: "boundaryArrowStroke", color: palette.boundaryArrowStroke),
            RoleColor(
                role: "speakerSlotUnassignedChrome",
                color: palette.speakerSlotUnassignedChrome
            ),
            RoleColor(
                role: "speakerSlotUnassignedGlyph",
                color: palette.speakerSlotUnassignedGlyph
            ),
            RoleColor(role: "speakerSlotUnmappedChrome", color: palette.speakerSlotUnmappedChrome)
        ]
    }

    // MARK: Frequency and ranking

    /// Distinct opaque colors of `palette`, ranked ascending by how many roles
    /// use them, ties broken by first declaration index. Pure function of the
    /// role table.
    static func rankedCandidates(of palette: EditorChromePalette) -> [Candidate] {
        let roles = roleColors(of: palette)
        var usage: [Components: Int] = [:]
        var firstAppearance: [Components: (role: String, color: Color, index: Int)] = [:]

        for (index, role) in roles.enumerated() {
            let key = components(role.color)
            usage[key, default: 0] += 1
            if firstAppearance[key] == nil {
                firstAppearance[key] = (role.role, role.color, index)
            }
        }

        return firstAppearance
            .compactMap { key, first -> Candidate? in
                guard key.isOpaque else { return nil }
                return Candidate(
                    role: first.role,
                    color: first.color,
                    components: key,
                    usageCount: usage[key] ?? 0,
                    declarationIndex: first.index
                )
            }
            .sorted { lhs, rhs in
                lhs.usageCount == rhs.usageCount
                    ? lhs.declarationIndex < rhs.declarationIndex
                    : lhs.usageCount < rhs.usageCount
            }
    }

    /// Walks a ranking and returns the first qualifying pair, or the supplied
    /// accent pair. Pure function of its arguments — the fallback branch is
    /// reachable in tests without inventing a broken theme.
    static func select(
        from ranked: [Candidate],
        on surface: Color,
        fallback: (normal: Color, edit: Color),
        source: SelectionSource = .frequency
    ) -> Selection {
        let surfaceComponents = components(surface)
        var chosen: [(candidate: Candidate, contrast: Double)] = []

        for candidate in ranked {
            let contrast = contrastRatio(of: candidate.components, on: surfaceComponents)
            guard contrast >= graphicContrastMinimum else { continue }
            if let first = chosen.first {
                let distance = channelDistance(first.candidate.components, candidate.components)
                guard distance >= minimumInkChannelDistance else { continue }
            }
            chosen.append((candidate, contrast))
            if chosen.count == 2 { break }
        }

        guard chosen.count == 2 else {
            let normal = components(fallback.normal)
            let edit = components(fallback.edit)
            return Selection(
                normalInk: fallback.normal,
                editInk: fallback.edit,
                normalRole: "accentPrimary",
                editRole: "accentSecondary",
                normalHex: normal.hexString,
                editHex: edit.hexString,
                normalUsageCount: 0,
                editUsageCount: 0,
                normalContrast: contrastRatio(of: normal, on: surfaceComponents),
                editContrast: contrastRatio(of: edit, on: surfaceComponents),
                inkChannelDistance: channelDistance(normal, edit),
                usedFallback: true,
                source: source
            )
        }

        return Selection(
            normalInk: chosen[0].candidate.color,
            editInk: chosen[1].candidate.color,
            normalRole: chosen[0].candidate.role,
            editRole: chosen[1].candidate.role,
            normalHex: chosen[0].candidate.components.hexString,
            editHex: chosen[1].candidate.components.hexString,
            normalUsageCount: chosen[0].candidate.usageCount,
            editUsageCount: chosen[1].candidate.usageCount,
            normalContrast: chosen[0].contrast,
            editContrast: chosen[1].contrast,
            inkChannelDistance: channelDistance(
                chosen[0].candidate.components,
                chosen[1].candidate.components
            ),
            usedFallback: false,
            source: source
        )
    }

    // MARK: Dominant tone and its complement

    /// Rule 2. `nil` when the surfaces carry no agreed tint, which is the
    /// owner's own precondition — "전체가 파랑 톤이면" — not a failure.
    static func dominantToneHue(of palette: EditorChromePalette) -> Double? {
        var byName: [String: Color] = [:]
        for role in roleColors(of: palette) where byName[role.role] == nil {
            byName[role.role] = role.color
        }

        var x = 0.0
        var y = 0.0
        var roleCount = 0
        for name in toneSurfaceRoleNames {
            guard let color = byName[name] else { continue }
            let quantized = components(color)
            guard quantized.isOpaque else { continue }
            roleCount += 1
            let weight = chroma(quantized)
            guard weight > 0, let hue = hueDegrees(quantized) else { continue }
            let radians = hue * .pi / 180
            x += weight * cos(radians)
            y += weight * sin(radians)
        }

        guard roleCount > 0 else { return nil }
        let strength = (x * x + y * y).squareRoot() / Double(roleCount)
        guard strength >= minimumDominantToneStrength else { return nil }

        var hue = atan2(y, x) * 180 / .pi
        if hue < 0 { hue += 360 }
        return hue
    }

    /// Rule 3. The complement, pulled back into the warm arc for the two
    /// eye-strain themes whose contract forbids the blue half outright.
    static func complementTargetHue(
        forDominant dominant: Double,
        theme: EditorAccentTheme
    ) -> Double {
        let opposite = (dominant + 180).truncatingRemainder(dividingBy: 360)
        guard LowBlueChromeContract.themes.contains(theme) else { return opposite }
        // The arc is 0...90. Anything outside it snaps to the nearer end, which
        // for an amber-toned theme is 90 — the greenest tone the contract still
        // allows, and therefore the most complementary one available.
        if opposite <= 90 { return opposite }
        return hueDistanceDegrees(opposite, 90) <= hueDistanceDegrees(opposite, 0) ? 90 : 0
    }

    /// Rule 4's synthesis half: one hue, the theme's own saturation, two values
    /// off a fixed ladder. `nil` when the ladder cannot satisfy both gates, or
    /// when a low-blue theme would be handed a color its contract rejects.
    static func synthesizeComplementaryPair(
        hueDegrees targetHue: Double,
        palette: EditorChromePalette,
        theme: EditorAccentTheme,
        on surface: Color
    ) -> Selection? {
        let surfaceComponents = components(surface)
        let isLowBlue = LowBlueChromeContract.themes.contains(theme)

        // Saturation descends only as far as the gates require. A fully
        // saturated blue cannot clear 3:1 on a dark pill at any brightness —
        // blue carries 7% of luminance — which is why `auroraContrast` produced
        // no pair at all at its own saturation. Desaturating toward the pastel
        // of the SAME hue buys luminance without changing the hue the owner
        // asked for, so the most chromatic ink that clears the bar wins.
        // Two stages, most demanding first. Maximizing chroma alone parks the
        // resting ink on the 3:1 floor (measured 3.00, 3.20, 3.27, 3.28); the
        // floor is what the contract forbids going below, not what the pencil
        // should aim at. So a comfortable target is tried across the whole
        // saturation ladder first, and the contract minimum is only accepted
        // when no saturation of this hue can do better.
        for contrastTarget in [syntheticPreferredContrast, graphicContrastMinimum] {
            var saturation = meanChromaticSaturation(of: palette)
            while saturation >= minimumInkChroma {
                var qualifying: [Components] = []
                for value in syntheticValueLadder {
                    let candidate = components(
                        hue: targetHue,
                        saturation: saturation,
                        value: value
                    )
                    guard chroma(candidate) >= minimumInkChroma,
                          contrastRatio(of: candidate, on: surfaceComponents) >= contrastTarget
                    else { continue }
                    if isLowBlue {
                        guard LowBlueChromeContract.satisfies(
                            red: Double(candidate.red) / 255,
                            green: Double(candidate.green) / 255,
                            blue: Double(candidate.blue) / 255
                        ) else { continue }
                    }
                    qualifying.append(candidate)
                }

                // Most COLORFUL first, among those already past the bar.
                // Ordering by contrast instead drove every light theme to a
                // near-black navy (#071B33, #120B33, #141A33 …): technically
                // the complement, visually just dark. Past the bar, the owner
                // asked for a color.
                qualifying.sort {
                    let lhs = chroma($0)
                    let rhs = chroma($1)
                    if lhs != rhs { return lhs > rhs }
                    return contrastRatio(of: $0, on: surfaceComponents)
                        > contrastRatio(of: $1, on: surfaceComponents)
                }

                if let first = qualifying.first,
                   let second = qualifying.first(where: {
                       channelDistance(first, $0) >= minimumInkChannelDistance
                   }) {
                    // The resting pencil is on screen far more than the editing
                    // one, so the more legible of the two takes normal mode.
                    let firstContrast = contrastRatio(of: first, on: surfaceComponents)
                    let secondContrast = contrastRatio(of: second, on: surfaceComponents)
                    return synthesizedSelection(
                        normal: firstContrast >= secondContrast ? first : second,
                        edit: firstContrast >= secondContrast ? second : first,
                        on: surfaceComponents
                    )
                }
                saturation -= 0.05
            }
        }
        return nil
    }

    private static func synthesizedSelection(
        normal: Components,
        edit: Components,
        on surfaceComponents: Components
    ) -> Selection {
        Selection(
            normalInk: color(of: normal),
            editInk: color(of: edit),
            normalRole: "complementarySynthetic",
            editRole: "complementarySynthetic",
            normalHex: normal.hexString,
            editHex: edit.hexString,
            normalUsageCount: 0,
            editUsageCount: 0,
            normalContrast: contrastRatio(of: normal, on: surfaceComponents),
            editContrast: contrastRatio(of: edit, on: surfaceComponents),
            inkChannelDistance: channelDistance(normal, edit),
            usedFallback: false,
            source: .complementarySynthetic
        )
    }

    static func computeSelection(for theme: EditorAccentTheme) -> Selection {
        // `whiteModeEnabled == prefersLightAppearance` (EditorInterfaceSettings),
        // so a theme resolves to exactly one palette and therefore one pair.
        let palette = EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
        // The pencil sits inside the transport pill, whose fill is this token
        // (`FooterVideoTransportControlsView`'s rounded background).
        let surface = palette.controlIslandBackground
        let fallback = (normal: palette.accentPrimary, edit: palette.accentSecondary)
        let ranked = rankedCandidates(of: palette)

        // Rule 5 outright: nothing to complement.
        guard let dominant = dominantToneHue(of: palette) else {
            return select(from: ranked, on: surface, fallback: fallback, source: .frequency)
        }
        let target = complementTargetHue(forDominant: dominant, theme: theme)

        // A color is reserved if ANY role that lands on it is reserved — the
        // candidate only remembers the first role that did.
        var reservedColors: Set<Components> = []
        for role in roleColors(of: palette) where reservedSignalRoleNames.contains(role.role) {
            reservedColors.insert(components(role.color))
        }

        // Rule 4, palette half: re-rank the SAME candidates by how close they
        // sit to the complement instead of by how rarely they are used.
        let nearComplement = ranked
            .compactMap { candidate -> (candidate: Candidate, gap: Double)? in
                guard !reservedColors.contains(candidate.components),
                      chroma(candidate.components) >= minimumInkChroma,
                      let hue = hueDegrees(candidate.components) else { return nil }
                let gap = hueDistanceDegrees(hue, target)
                guard gap <= complementaryToleranceDegrees else { return nil }
                if LowBlueChromeContract.themes.contains(theme) {
                    guard LowBlueChromeContract.satisfies(
                        red: Double(candidate.components.red) / 255,
                        green: Double(candidate.components.green) / 255,
                        blue: Double(candidate.components.blue) / 255
                    ) else { return nil }
                }
                return (candidate, gap)
            }
            // The 08-05 instruction narrows the BAND; the 08-04 instruction
            // still orders what is inside it. Ranking by hue distance alone
            // measurably picked `waveformBlueAccent` and `popupBorder` (nine
            // roles) — a pencil that reads as the waveform or as a popup edge
            // is the same failure in a new hue. Rarity first, then closeness to
            // the complement, then declaration order.
            .sorted { lhs, rhs in
                if lhs.candidate.usageCount != rhs.candidate.usageCount {
                    return lhs.candidate.usageCount < rhs.candidate.usageCount
                }
                if lhs.gap != rhs.gap { return lhs.gap < rhs.gap }
                return lhs.candidate.declarationIndex < rhs.candidate.declarationIndex
            }
            .map(\.candidate)

        let picked = select(
            from: nearComplement,
            on: surface,
            fallback: fallback,
            source: .complementaryPalette
        )
        if !picked.usedFallback { return picked }

        // Rule 4, synthesis half.
        if let synthesized = synthesizeComplementaryPair(
            hueDegrees: target,
            palette: palette,
            theme: theme,
            on: surface
        ) {
            return synthesized
        }

        // Rule 5.
        return select(from: ranked, on: surface, fallback: fallback, source: .frequency)
    }

    /// Built once for every theme on first read; `static let` gives the
    /// one-time, thread-safe initialization this needs.
    static let selectionByTheme: [EditorAccentTheme: Selection] = {
        var table: [EditorAccentTheme: Selection] = [:]
        for theme in EditorAccentTheme.allCases {
            table[theme] = computeSelection(for: theme)
        }
        return table
    }()

    static func selection(for theme: EditorAccentTheme) -> Selection {
        selectionByTheme[theme] ?? computeSelection(for: theme)
    }

    // MARK: Color math

    static func components(_ color: Color) -> Components {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return Components(
            red: quantize(Double(red), scale: 255),
            green: quantize(Double(green), scale: 255),
            blue: quantize(Double(blue), scale: 255),
            alpha: quantize(Double(alpha), scale: 1000)
        )
    }

    static func channelDistance(_ lhs: Components, _ rhs: Components) -> Int {
        PencilInkColorMath.channelDistance(lhs, rhs)
    }

    static func color(of components: Components) -> Color {
        Color(
            red: Double(components.red) / 255,
            green: Double(components.green) / 255,
            blue: Double(components.blue) / 255
        )
    }

    /// `max - min`, normalized. Zero for any grey.
    static func chroma(_ components: Components) -> Double {
        PencilInkColorMath.chroma(components)
    }

    /// HSV saturation. Zero for black as well as for grey.
    static func saturation(_ components: Components) -> Double {
        PencilInkColorMath.saturation(components)
    }

    /// Hue in degrees, or `nil` for a grey — which genuinely has none.
    static func hueDegrees(_ components: Components) -> Double? {
        PencilInkColorMath.hueDegrees(components)
    }

    /// Shortest arc between two hues, 0...180.
    static func hueDistanceDegrees(_ lhs: Double, _ rhs: Double) -> Double {
        PencilInkColorMath.hueDistanceDegrees(lhs, rhs)
    }

    /// How saturated this theme's genuinely colored roles are, so a synthesized
    /// complement matches the palette's own vividness instead of a constant.
    static func meanChromaticSaturation(of palette: EditorChromePalette) -> Double {
        var total = 0.0
        var count = 0
        for role in roleColors(of: palette) {
            let quantized = components(role.color)
            guard quantized.isOpaque, chroma(quantized) >= minimumInkChroma else { continue }
            total += saturation(quantized)
            count += 1
        }
        guard count > 0 else { return syntheticSaturationRange.lowerBound }
        let mean = total / Double(count)
        return min(max(mean, syntheticSaturationRange.lowerBound), syntheticSaturationRange.upperBound)
    }

    /// HSV -> quantized sRGB, the inverse of `hueDegrees`/`saturation`.
    static func components(hue: Double, saturation: Double, value: Double) -> Components {
        PencilInkColorMath.color(hue: hue, saturation: saturation, value: value)
    }

    /// WCAG 2.1 contrast, rounded to two decimals so the pinned table is exact.
    static func contrastRatio(of foreground: Components, on background: Components) -> Double {
        PencilInkColorMath.contrastRatio(of: foreground, on: background)
    }

    static func composite(_ foreground: Components, over background: Components) -> Components {
        PencilInkColorMath.composite(foreground, over: background)
    }

    static func relativeLuminance(_ components: Components) -> Double {
        PencilInkColorMath.relativeLuminance(components)
    }

    private static func quantize(_ value: Double, scale: Double) -> Int {
        PencilInkColorMath.quantize(value, scale: scale)
    }
}

/// Owner 10-step items 7+8: "테마 바꿨는데 연필 색이 왜 저래" was previously
/// unanswerable from the log — `editor_settings_updated` records the requested
/// theme, but not what the pencil-ink rules actually RESOLVED for it. This is
/// the resolution, emitted once at apply time.
///
/// Bounded by dedupe: the writer keeps the last reported `(theme, white mode)`
/// pair and drops every repeat, so the `editorInterfaceSettings` publisher —
/// which fires for every unrelated setting too — cannot produce a second row.
/// `EditorPencilInkPolicy.selection(for:)` is a cached table read; only the
/// dominant-hue measurement runs, and only on an actual change.
nonisolated final class EditorThemeInkDiagnostics: @unchecked Sendable {
    static let shared = EditorThemeInkDiagnostics()
    static let eventName = "editor_theme_ink_resolved"
    /// Fail-safe cap: even if the dedupe regressed, a settings publisher could
    /// not turn this into per-frame logging.
    static let sessionRecordCap = 500

    private let lock = NSLock()
    private var lastReportedKey: String?
    private var emittedCount = 0

    init() {}

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, Self.sessionRecordCap)
    }

    static func fields(
        theme: EditorAccentTheme,
        whiteModeEnabled: Bool
    ) -> [String: AutomationLogValue] {
        let selection = EditorPencilInkPolicy.selection(for: theme)
        let palette = EditorChromePalette(
            isWhiteModeEnabled: theme.prefersLightAppearance,
            accentTheme: theme
        )
        let dominantHue = EditorPencilInkPolicy.dominantToneHue(of: palette)
        return [
            "accent_theme": .string(theme.rawValue),
            "white_mode_enabled": .bool(whiteModeEnabled),
            "prefers_light_appearance": .bool(theme.prefersLightAppearance),
            "dominant_hue_present": .bool(dominantHue != nil),
            "dominant_hue_degrees": .double(
                dominantHue.map { ($0 * 100).rounded() / 100 } ?? -1
            ),
            "ink_selection_source": .string(selection.source.rawValue),
            "normal_ink_hex": .string(selection.normalHex),
            "normal_ink_role": .string(selection.normalRole),
            "edit_ink_hex": .string(selection.editHex),
            "edit_ink_role": .string(selection.editRole),
            "ink_channel_distance": .int(selection.inkChannelDistance),
            "normal_ink_contrast": .double(selection.normalContrast),
            "edit_ink_contrast": .double(selection.editContrast),
            "ink_used_fallback": .bool(selection.usedFallback)
        ]
    }

    func recordThemeApplied(theme: EditorAccentTheme, whiteModeEnabled: Bool) {
        let key = "\(theme.rawValue)|\(whiteModeEnabled)"
        lock.lock()
        guard lastReportedKey != key else {
            lock.unlock()
            return
        }
        lastReportedKey = key
        emittedCount += 1
        let isWithinCap = emittedCount <= Self.sessionRecordCap
        lock.unlock()
        guard isWithinCap else { return }
        AutomationLogger.shared.log(
            Self.eventName,
            fields: Self.fields(theme: theme, whiteModeEnabled: whiteModeEnabled)
        )
    }
}
