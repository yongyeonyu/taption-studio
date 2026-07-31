import SwiftUI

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
    case arcticBlue = "arctic-blue"
    case rosePaper = "rose-paper"
    case sageStudio = "sage-studio"
    case warmSand = "warm-sand"
    case auroraContrast = "aurora-contrast"
    case monoContrast = "mono-contrast"
    case roseSplit = "rose-split"
    case sageSplit = "sage-split"
    case sandSplit = "sand-split"
    // Owner (666 follow-up): eye-strain palettes. Every surface, ink and
    // accent in these two is drawn from the warm half of the wheel
    // (0-90 degrees), so the blue channel is always the smallest of the three
    // and never exceeds 90% of red. See `LowBlueChromeContract`.
    case amberShieldLight = "amber-shield-light"
    case amberShieldDark = "amber-shield-dark"

    enum AppearanceFamily: String, Sendable {
        case dark
        case light
        case contrast
    }

    /// Presentation family shown on the settings swatch. Contrast palettes are
    /// intentionally called out separately instead of being visually mistaken
    /// for another dark/light color dot.
    var appearanceFamily: AppearanceFamily {
        switch self {
        case .blue, .orange, .green, .yellow:
            return .dark
        case .arcticBlue, .rosePaper, .sageStudio, .warmSand:
            return .light
        case .auroraContrast, .monoContrast, .roseSplit, .sageSplit, .sandSplit:
            return .contrast
        case .amberShieldLight:
            return .light
        case .amberShieldDark:
            return .dark
        }
    }

    /// Four fixed dark palettes, four fixed light palettes, plus one
    /// high-contrast palette in each appearance.
    var prefersLightAppearance: Bool {
        switch self {
        case .arcticBlue, .rosePaper, .sageStudio, .warmSand,
             .auroraContrast, .monoContrast, .roseSplit, .sageSplit, .sandSplit,
             .amberShieldLight:
            return true
        case .blue, .orange, .green, .yellow, .amberShieldDark:
            return false
        }
    }

    static let darkThemes: [Self] = [
        .blue, .orange, .green, .yellow, .amberShieldDark
    ]

    static let lightThemes: [Self] = [
        .arcticBlue, .rosePaper, .sageStudio, .warmSand, .amberShieldLight
    ]

    static let splitThemes: [Self] = [
        .auroraContrast, .monoContrast, .roseSplit, .sageSplit, .sandSplit
    ]

    var usesDarkTouchWidgetAppearance: Bool {
        appearanceFamily == .contrast
    }

    /// Primary hue that drives selection chrome in either appearance.
    var darkAccent: Color {
        switch self {
        case .blue:   return Color(red: 122.0 / 255.0, green: 162.0 / 255.0, blue: 247.0 / 255.0) // #7AA2F7
        case .orange: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0) // #FF9E64
        case .green:  return Color(red: 158.0 / 255.0, green: 206.0 / 255.0, blue: 106.0 / 255.0) // #9ECE6A
        case .yellow: return Color(red: 224.0 / 255.0, green: 175.0 / 255.0, blue: 104.0 / 255.0) // #E0AF68
        // Light-appearance themes are always white mode (`whiteModeEnabled ==
        // prefersLightAppearance`), so their accents are white-mode values and
        // must clear 3:1 against the light panel/recessed surfaces. Hue family
        // preserved; lightness lowered only as far as the bar requires.
        case .arcticBlue: return Color(red: 62.0 / 255.0, green: 99.0 / 255.0, blue: 221.0 / 255.0) // #3E63DD
        case .rosePaper: return Color(red: 212.0 / 255.0, green: 38.0 / 255.0, blue: 103.0 / 255.0) // #D42667
        case .roseSplit: return Color(red: 159.0 / 255.0, green: 18.0 / 255.0, blue: 87.0 / 255.0) // #9F1257
        case .sageStudio: return Color(red: 23.0 / 255.0, green: 127.0 / 255.0, blue: 83.0 / 255.0) // #177F53
        case .sageSplit: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0) // #047857
        case .warmSand: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .sandSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .auroraContrast: return Color(red: 14.0 / 255.0, green: 116.0 / 255.0, blue: 144.0 / 255.0) // #0E7490
        case .monoContrast: return Color(red: 29.0 / 255.0, green: 78.0 / 255.0, blue: 216.0 / 255.0) // #1D4ED8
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
        case .auroraContrast: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        // Split/surface themes render global chrome on light panels, so their
        // amber is darkened to clear the 3:1 graphic bar.
        case .arcticBlue: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
        case .rosePaper, .roseSplit: return Color(red: 37.0 / 255.0, green: 99.0 / 255.0, blue: 235.0 / 255.0) // #2563EB
        case .sageStudio, .sageSplit: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0) // #7C3AED
        case .warmSand, .sandSplit: return Color(red: 79.0 / 255.0, green: 70.0 / 255.0, blue: 229.0 / 255.0) // #4F46E5
        case .monoContrast: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0) // #B45309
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
        case .rosePaper: return Color(red: 147.0 / 255.0, green: 51.0 / 255.0, blue: 234.0 / 255.0)
        case .roseSplit: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .sageStudio: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0)
        case .sageSplit: return Color(red: 14.0 / 255.0, green: 116.0 / 255.0, blue: 144.0 / 255.0)
        case .warmSand: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0) // #0369A1
        case .sandSplit: return Color(red: 67.0 / 255.0, green: 56.0 / 255.0, blue: 202.0 / 255.0) // #4338CA
        case .auroraContrast: return Color(red: 29.0 / 255.0, green: 78.0 / 255.0, blue: 216.0 / 255.0)
        case .monoContrast: return Color(red: 55.0 / 255.0, green: 65.0 / 255.0, blue: 81.0 / 255.0)
        case .amberShieldLight: return Color(red: 77.0 / 255.0, green: 124.0 / 255.0, blue: 15.0 / 255.0) // #4D7C0F
        case .amberShieldDark: return Color(red: 168.0 / 255.0, green: 195.0 / 255.0, blue: 106.0 / 255.0) // #A8C36A
        case .orange, .green, .yellow: return darkAccent
        }
    }

    /// The old "silence purple" family: silence lanes, secondary structures.
    var silenceLane: Color {
        switch self {
        case .blue:   return Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0) // #BF5AF2
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0) // #F7768E rose
        case .green:  return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0) // #73DACA aqua
        case .yellow: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0) // #FF9E64 orange
        case .arcticBlue: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 2.0 / 255.0, green: 132.0 / 255.0, blue: 199.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 147.0 / 255.0, green: 51.0 / 255.0, blue: 234.0 / 255.0)
        case .auroraContrast: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .monoContrast: return Color(red: 107.0 / 255.0, green: 33.0 / 255.0, blue: 168.0 / 255.0)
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
        // Also drives `recognizedVoiceInputTextAccent`, which is TEXT, so the
        // light themes are held to 4.5:1 rather than the 3:1 graphic bar.
        case .arcticBlue, .rosePaper, .roseSplit: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0) // #0369A1
        case .sageStudio, .sageSplit: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 12.0 / 255.0, green: 107.0 / 255.0, blue: 130.0 / 255.0) // #0C6B82
        case .auroraContrast: return Color(red: 15.0 / 255.0, green: 118.0 / 255.0, blue: 110.0 / 255.0)
        case .monoContrast: return Color(red: 3.0 / 255.0, green: 105.0 / 255.0, blue: 161.0 / 255.0)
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
        case .arcticBlue: return Color(red: 219.0 / 255.0, green: 39.0 / 255.0, blue: 119.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 190.0 / 255.0, green: 18.0 / 255.0, blue: 60.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 192.0 / 255.0, green: 38.0 / 255.0, blue: 211.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 219.0 / 255.0, green: 39.0 / 255.0, blue: 119.0 / 255.0)
        case .auroraContrast: return Color(red: 190.0 / 255.0, green: 24.0 / 255.0, blue: 93.0 / 255.0)
        case .monoContrast: return Color(red: 190.0 / 255.0, green: 18.0 / 255.0, blue: 60.0 / 255.0)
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
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit: return Color(red: 220.0 / 255.0, green: 38.0 / 255.0, blue: 38.0 / 255.0)
        case .auroraContrast: return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0)
        case .monoContrast: return Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0)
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
        // Drives the transport stop/pause glyph, so the light themes need the
        // 3:1 graphic bar on both panel and app surfaces.
        case .arcticBlue: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .rosePaper, .roseSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .sageStudio, .sageSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0) // #C2410C
        case .warmSand, .sandSplit: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .auroraContrast: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
        case .monoContrast: return Color(red: 194.0 / 255.0, green: 65.0 / 255.0, blue: 12.0 / 255.0)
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
        case .arcticBlue: return Color(red: 180.0 / 255.0, green: 83.0 / 255.0, blue: 9.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0) // #A16207
        case .sageStudio, .sageSplit: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 146.0 / 255.0, green: 64.0 / 255.0, blue: 14.0 / 255.0)
        case .auroraContrast: return Color(red: 161.0 / 255.0, green: 98.0 / 255.0, blue: 7.0 / 255.0)
        case .monoContrast: return Color(red: 146.0 / 255.0, green: 64.0 / 255.0, blue: 14.0 / 255.0)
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
        case .arcticBlue: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 147.0 / 255.0, green: 51.0 / 255.0, blue: 234.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 109.0 / 255.0, green: 40.0 / 255.0, blue: 217.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 124.0 / 255.0, green: 58.0 / 255.0, blue: 237.0 / 255.0)
        case .auroraContrast: return Color(red: 126.0 / 255.0, green: 34.0 / 255.0, blue: 206.0 / 255.0)
        case .monoContrast: return Color(red: 91.0 / 255.0, green: 33.0 / 255.0, blue: 182.0 / 255.0)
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
        case .arcticBlue: return Color(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 13.0 / 255.0, green: 148.0 / 255.0, blue: 136.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 8.0 / 255.0, green: 145.0 / 255.0, blue: 178.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 5.0 / 255.0, green: 150.0 / 255.0, blue: 105.0 / 255.0)
        case .auroraContrast: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0)
        case .monoContrast: return Color(red: 4.0 / 255.0, green: 120.0 / 255.0, blue: 87.0 / 255.0)
        case .amberShieldLight: return Color(red: 63.0 / 255.0, green: 98.0 / 255.0, blue: 18.0 / 255.0) // #3F6212
        case .amberShieldDark: return Color(red: 168.0 / 255.0, green: 206.0 / 255.0, blue: 122.0 / 255.0) // #A8CE7A
        }
    }

    /// Three-token preview used by the settings swatch.
    var previewColors: [Color] {
        [darkAccent, clipEmphasis, silenceLane]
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

    /// Dark-appearance surface for the floating popups (touch-widget menus,
    /// marker memo, playhead knob actions, subtitle style panel, voice panel,
    /// chapter list, share sheets). Retuned from the legacy near-black #090A0B
    /// to the Claude-tone ramp.
    ///
    /// Read it through `floatingPopupSurface`, never directly: the owner
    /// removed the "popups stay dark in white mode" exception, so a bare
    /// reference to this constant is now a white-mode defect by construction.
    static let darkPopupSurface = Color(red: 58.0 / 255.0, green: 58.0 / 255.0, blue: 58.0 / 255.0) // #3A3A3A

    // MARK: - Warm graphite dark base ("Claude tone", owner-confirmed C1 Base A)

    private var neutralAppBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 37.0 / 255.0, green: 37.0 / 255.0, blue: 37.0 / 255.0)
        case .orange: return Color(red: 40.0 / 255.0, green: 37.0 / 255.0, blue: 35.0 / 255.0)
        case .green:  return Color(red: 36.0 / 255.0, green: 40.0 / 255.0, blue: 36.0 / 255.0)
        case .yellow: return Color(red: 40.0 / 255.0, green: 39.0 / 255.0, blue: 33.0 / 255.0)
        case .auroraContrast: return Color(red: 17.0 / 255.0, green: 24.0 / 255.0, blue: 39.0 / 255.0)
        case .amberShieldDark: return Color(red: 42.0 / 255.0, green: 38.0 / 255.0, blue: 34.0 / 255.0) // #2A2622
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .monoContrast, .amberShieldLight:
            return Color(red: 37.0 / 255.0, green: 37.0 / 255.0, blue: 37.0 / 255.0)
        }
    }

    private var neutralPanelBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 47.0 / 255.0, green: 47.0 / 255.0, blue: 47.0 / 255.0)
        case .orange: return Color(red: 50.0 / 255.0, green: 46.0 / 255.0, blue: 43.0 / 255.0)
        case .green:  return Color(red: 45.0 / 255.0, green: 50.0 / 255.0, blue: 46.0 / 255.0)
        case .yellow: return Color(red: 50.0 / 255.0, green: 48.0 / 255.0, blue: 42.0 / 255.0)
        case .auroraContrast: return Color(red: 23.0 / 255.0, green: 32.0 / 255.0, blue: 51.0 / 255.0)
        case .amberShieldDark: return Color(red: 55.0 / 255.0, green: 50.0 / 255.0, blue: 44.0 / 255.0) // #37322C
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .monoContrast, .amberShieldLight:
            return Color(red: 47.0 / 255.0, green: 47.0 / 255.0, blue: 47.0 / 255.0)
        }
    }

    private var neutralElevatedBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 58.0 / 255.0, green: 58.0 / 255.0, blue: 58.0 / 255.0)
        case .orange: return Color(red: 61.0 / 255.0, green: 55.0 / 255.0, blue: 51.0 / 255.0)
        case .green:  return Color(red: 55.0 / 255.0, green: 61.0 / 255.0, blue: 56.0 / 255.0)
        case .yellow: return Color(red: 61.0 / 255.0, green: 58.0 / 255.0, blue: 49.0 / 255.0)
        case .auroraContrast: return Color(red: 32.0 / 255.0, green: 43.0 / 255.0, blue: 63.0 / 255.0)
        case .amberShieldDark: return Color(red: 66.0 / 255.0, green: 60.0 / 255.0, blue: 52.0 / 255.0) // #423C34
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .monoContrast, .amberShieldLight:
            return Color(red: 58.0 / 255.0, green: 58.0 / 255.0, blue: 58.0 / 255.0)
        }
    }

    private var neutralRecessedBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 30.0 / 255.0, green: 30.0 / 255.0, blue: 30.0 / 255.0)
        case .orange: return Color(red: 32.0 / 255.0, green: 29.0 / 255.0, blue: 27.0 / 255.0)
        case .green:  return Color(red: 28.0 / 255.0, green: 32.0 / 255.0, blue: 29.0 / 255.0)
        case .yellow: return Color(red: 32.0 / 255.0, green: 31.0 / 255.0, blue: 26.0 / 255.0)
        case .auroraContrast: return Color(red: 11.0 / 255.0, green: 18.0 / 255.0, blue: 32.0 / 255.0)
        case .amberShieldDark: return Color(red: 34.0 / 255.0, green: 31.0 / 255.0, blue: 27.0 / 255.0) // #221F1B
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .monoContrast, .amberShieldLight:
            return Color(red: 30.0 / 255.0, green: 30.0 / 255.0, blue: 30.0 / 255.0)
        }
    }

    private var neutralToolbarBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 42.0 / 255.0, green: 42.0 / 255.0, blue: 42.0 / 255.0)
        case .orange: return Color(red: 45.0 / 255.0, green: 41.0 / 255.0, blue: 38.0 / 255.0)
        case .green:  return Color(red: 41.0 / 255.0, green: 45.0 / 255.0, blue: 41.0 / 255.0)
        case .yellow: return Color(red: 45.0 / 255.0, green: 43.0 / 255.0, blue: 37.0 / 255.0)
        case .auroraContrast: return Color(red: 20.0 / 255.0, green: 29.0 / 255.0, blue: 45.0 / 255.0)
        case .amberShieldDark: return Color(red: 49.0 / 255.0, green: 43.0 / 255.0, blue: 37.0 / 255.0) // #312B25
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .monoContrast, .amberShieldLight:
            return Color(red: 42.0 / 255.0, green: 42.0 / 255.0, blue: 42.0 / 255.0)
        }
    }

    private var lightAppBackground: Color {
        switch accentTheme {
        case .arcticBlue: return Color(red: 229.0 / 255.0, green: 234.0 / 255.0, blue: 242.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 239.0 / 255.0, green: 229.0 / 255.0, blue: 233.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 229.0 / 255.0, green: 237.0 / 255.0, blue: 232.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 241.0 / 255.0, green: 233.0 / 255.0, blue: 219.0 / 255.0)
        case .monoContrast: return Color(red: 236.0 / 255.0, green: 228.0 / 255.0, blue: 210.0 / 255.0) // #ECE4D2
        case .amberShieldLight: return Color(red: 240.0 / 255.0, green: 230.0 / 255.0, blue: 212.0 / 255.0) // #F0E6D4
        case .blue, .orange, .green, .yellow, .auroraContrast, .amberShieldDark:
            return Color(red: 229.0 / 255.0, green: 234.0 / 255.0, blue: 242.0 / 255.0)
        }
    }

    private var lightPanelBackground: Color {
        switch accentTheme {
        case .arcticBlue: return Color(red: 239.0 / 255.0, green: 243.0 / 255.0, blue: 249.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 247.0 / 255.0, green: 238.0 / 255.0, blue: 241.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 238.0 / 255.0, green: 245.0 / 255.0, blue: 240.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 248.0 / 255.0, green: 241.0 / 255.0, blue: 229.0 / 255.0)
        case .monoContrast: return Color(red: 246.0 / 255.0, green: 238.0 / 255.0, blue: 220.0 / 255.0) // #F6EEDC
        case .amberShieldLight: return Color(red: 248.0 / 255.0, green: 238.0 / 255.0, blue: 220.0 / 255.0) // #F8EEDC
        case .blue, .orange, .green, .yellow, .auroraContrast, .amberShieldDark:
            return Color(red: 239.0 / 255.0, green: 243.0 / 255.0, blue: 249.0 / 255.0)
        }
    }

    private var lightElevatedBackground: Color {
        switch accentTheme {
        case .arcticBlue: return Color(red: 218.0 / 255.0, green: 226.0 / 255.0, blue: 238.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 235.0 / 255.0, green: 219.0 / 255.0, blue: 225.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 216.0 / 255.0, green: 230.0 / 255.0, blue: 220.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 238.0 / 255.0, green: 224.0 / 255.0, blue: 202.0 / 255.0)
        case .monoContrast: return Color(red: 222.0 / 255.0, green: 212.0 / 255.0, blue: 190.0 / 255.0) // #DED4BE
        case .amberShieldLight: return Color(red: 233.0 / 255.0, green: 221.0 / 255.0, blue: 198.0 / 255.0) // #E9DDC6
        case .blue, .orange, .green, .yellow, .auroraContrast, .amberShieldDark:
            return Color(red: 218.0 / 255.0, green: 226.0 / 255.0, blue: 238.0 / 255.0)
        }
    }

    private var lightRecessedBackground: Color {
        switch accentTheme {
        case .arcticBlue: return Color(red: 211.0 / 255.0, green: 220.0 / 255.0, blue: 234.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 229.0 / 255.0, green: 213.0 / 255.0, blue: 220.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 209.0 / 255.0, green: 225.0 / 255.0, blue: 214.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 232.0 / 255.0, green: 218.0 / 255.0, blue: 195.0 / 255.0)
        case .monoContrast: return Color(red: 216.0 / 255.0, green: 205.0 / 255.0, blue: 180.0 / 255.0) // #D8CDB4
        case .amberShieldLight: return Color(red: 226.0 / 255.0, green: 213.0 / 255.0, blue: 188.0 / 255.0) // #E2D5BC
        case .blue, .orange, .green, .yellow, .auroraContrast, .amberShieldDark:
            return Color(red: 211.0 / 255.0, green: 220.0 / 255.0, blue: 234.0 / 255.0)
        }
    }

    private var lightToolbarBackground: Color {
        switch accentTheme {
        case .arcticBlue: return Color(red: 224.0 / 255.0, green: 231.0 / 255.0, blue: 241.0 / 255.0)
        case .rosePaper, .roseSplit: return Color(red: 240.0 / 255.0, green: 226.0 / 255.0, blue: 231.0 / 255.0)
        case .sageStudio, .sageSplit: return Color(red: 222.0 / 255.0, green: 234.0 / 255.0, blue: 226.0 / 255.0)
        case .warmSand, .sandSplit: return Color(red: 242.0 / 255.0, green: 229.0 / 255.0, blue: 209.0 / 255.0)
        case .monoContrast: return Color(red: 232.0 / 255.0, green: 224.0 / 255.0, blue: 206.0 / 255.0) // #E8E0CE
        case .amberShieldLight: return Color(red: 242.0 / 255.0, green: 233.0 / 255.0, blue: 214.0 / 255.0) // #F2E9D6
        case .blue, .orange, .green, .yellow, .auroraContrast, .amberShieldDark:
            return Color(red: 224.0 / 255.0, green: 231.0 / 255.0, blue: 241.0 / 255.0)
        }
    }

    /// Dark-appearance ink. Every pre-existing dark theme keeps the exact
    /// neutral gray it shipped; only the low-blue theme substitutes a warm ink,
    /// because a neutral gray has `B == R` and would break its own contract.
    private var neutralPrimaryText: Color {
        accentTheme == .amberShieldDark
            ? Color(red: 234.0 / 255.0, green: 224.0 / 255.0, blue: 204.0 / 255.0) // #EAE0CC
            : Color(red: 232.0 / 255.0, green: 232.0 / 255.0, blue: 232.0 / 255.0) // #E8E8E8
    }

    private var neutralSecondaryText: Color {
        accentTheme == .amberShieldDark
            ? Color(red: 181.0 / 255.0, green: 172.0 / 255.0, blue: 156.0 / 255.0) // #B5AC9C
            : Color(red: 179.0 / 255.0, green: 179.0 / 255.0, blue: 179.0 / 255.0) // #B3B3B3
    }

    private var neutralMutedText: Color {
        accentTheme == .amberShieldDark
            ? Color(red: 154.0 / 255.0, green: 148.0 / 255.0, blue: 136.0 / 255.0) // #9A9488
            : Color(red: 133.0 / 255.0, green: 133.0 / 255.0, blue: 133.0 / 255.0) // #858585
    }

    /// Active dark-mode accent hue (drives primary/selection chrome + derived fills).
    private var darkAccent: Color {
        accentTheme.darkAccent
    }

    var appBackground: Color {
        isWhiteModeEnabled
            ? lightAppBackground
            : neutralAppBackground
    }

    /// Owner: the top menu-bar band is ONE unified slightly-darker gray
    /// across the whole width (no second wash over the video panel).
    var topMenuBarBackground: Color {
        if isWhiteModeEnabled {
            return lightElevatedBackground
        }
        switch accentTheme {
        case .blue:   return Color(red: 33.0 / 255.0, green: 33.0 / 255.0, blue: 33.0 / 255.0)
        case .orange: return Color(red: 36.0 / 255.0, green: 32.0 / 255.0, blue: 30.0 / 255.0)
        case .green:  return Color(red: 31.0 / 255.0, green: 36.0 / 255.0, blue: 32.0 / 255.0)
        case .yellow: return Color(red: 36.0 / 255.0, green: 35.0 / 255.0, blue: 29.0 / 255.0)
        case .auroraContrast: return Color(red: 10.0 / 255.0, green: 16.0 / 255.0, blue: 28.0 / 255.0)
        case .amberShieldDark: return Color(red: 36.0 / 255.0, green: 32.0 / 255.0, blue: 25.0 / 255.0) // #242019
        case .arcticBlue, .rosePaper, .roseSplit, .sageStudio, .sageSplit, .warmSand, .sandSplit, .monoContrast, .amberShieldLight:
            return Color(red: 33.0 / 255.0, green: 33.0 / 255.0, blue: 33.0 / 255.0)
        }
    }

    var panelBackground: Color {
        isWhiteModeEnabled
            ? lightPanelBackground
            : neutralPanelBackground
    }

    /// Recessed working wells (global mini-map, trackpad touch surface) sit a
    /// step darker than the app base so they read as carved-in, never black.
    var surfaceRecessed: Color {
        isWhiteModeEnabled
            ? lightRecessedBackground
            : neutralRecessedBackground
    }

    /// Floating control strips (transport pill, zoom toolbar, keyboard edit
    /// bar) sit between panel and popup so the chrome keeps tonal variety.
    var toolbarBackground: Color {
        isWhiteModeEnabled
            ? lightToolbarBackground
            : neutralToolbarBackground
    }

    var panelBackgroundAlt: Color {
        isWhiteModeEnabled
            ? Color(red: 0.982, green: 0.986, blue: 0.992)
            : Color.white.opacity(0.018)
    }

    var border: Color {
        isWhiteModeEnabled
            ? Color(red: 0.463, green: 0.494, blue: 0.549) // #767E8C, >= 3:1 on every light surface
            : Color.white.opacity(0.16)
    }

    var divider: Color {
        isWhiteModeEnabled
            ? Color(red: 0.620, green: 0.655, blue: 0.722) // #9EA7B8
            : Color.white.opacity(0.14)
    }

    var primaryText: Color {
        isWhiteModeEnabled
            ? Color.black
            : neutralPrimaryText
    }

    var secondaryText: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.72)
            : neutralSecondaryText
    }

    var mutedText: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.62) // 4.47:1 -> 5.56:1 on the light panel
            : neutralMutedText
    }

    /// Placeholder / hint text. Still the faintest text step, but now above the
    /// 4.5:1 text bar instead of 2.7:1.
    var faintText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.369, green: 0.400, blue: 0.459) // #5E6675
            : Color.white.opacity(0.55)
    }

    var overlayScrim: Color {
        Color.black.opacity(TaptionDesignMetrics.modalScrimOpacity)
    }

    var popupBackground: Color {
        isWhiteModeEnabled
            ? lightElevatedBackground
            : neutralElevatedBackground
    }

    var popupBorder: Color {
        accentPrimaryBorder
    }

    /// Surface for the floating popups that used to render dark chrome in both
    /// appearances (`darkPopupSurface`). Owner, 666 follow-up: that exception
    /// is removed — a popup that stays dark while the rest of the chrome went
    /// light is exactly the "one surface that is far too dark" the report was
    /// about, just one layer up.
    ///
    /// Pre-existing dark themes keep the shipped #3A3A3A, so this is not
    /// `popupBackground`: that token resolves to `neutralElevatedBackground`,
    /// which is #3A3A3A only for the blue theme and drifts for
    /// orange/green/yellow/aurora. The later low-blue dark theme must use its
    /// own warm elevated surface; neutral #3A3A3A has equal RGB channels and
    /// violates the theme's explicit blue-smallest contract. White mode lands
    /// on the same light elevated surface every other popup already uses.
    var floatingPopupSurface: Color {
        if isWhiteModeEnabled {
            return lightElevatedBackground
        }
        return accentTheme == .amberShieldDark
            ? neutralElevatedBackground
            : Self.darkPopupSurface
    }

    /// Same rule for the handful of one-off popups that never adopted
    /// `darkPopupSurface` and carry their own hardcoded dark literal (the
    /// style-panel save confirmation, the frame-jump sheet). The caller hands
    /// back its own literal so dark stays byte-identical per call site.
    func floatingPopupSurface(replacingDark darkSurface: Color) -> Color {
        if isWhiteModeEnabled {
            return lightElevatedBackground
        }
        return accentTheme == .amberShieldDark
            ? neutralElevatedBackground
            : darkSurface
    }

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

    var waveformAccent: Color {
        accentPrimary
    }

    /// Waveform columns outside the selected/playhead clip. Kept separate from
    /// the selected accent so every palette can provide a readable two-family
    /// waveform instead of falling back to the legacy fixed blue/gray pair.
    var inactiveWaveformAccent: Color {
        accentTheme.subtitleCutTint
    }

    var inactiveClipWaveformSurface: Color {
        accentTheme.subtitleCutTint.opacity(isWhiteModeEnabled ? 0.10 : 0.055)
    }

    var accentOnPrimary: Color {
        isWhiteModeEnabled ? Color.white : Color.black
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
        isWhiteModeEnabled
            ? accentPrimary
            : darkAccent.opacity(0.95)
    }

    var accentPrimaryBorder: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.62)
            : darkAccent.opacity(0.74)
    }

    var accentPrimaryStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary
            : darkAccent.opacity(0.95)
    }

    var selectedGapStroke: Color {
        let base = accentTheme.selectedGapStrokeBase
        return isWhiteModeEnabled ? base : base.opacity(0.98)
    }

    var accentPrimaryOutline: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.38)
            : darkAccent.opacity(0.18)
    }

    var accentTrackpadTouchFill: Color {
        if accentTheme.usesDarkTouchWidgetAppearance {
            return accentPrimary.opacity(0.34)
        }
        return isWhiteModeEnabled
            ? accentPrimary.opacity(0.16)
            : darkAccent.opacity(0.22)
    }

    var accentTrackpadTouchStroke: Color {
        if accentTheme.usesDarkTouchWidgetAppearance {
            return accentPrimary.opacity(0.98)
        }
        return isWhiteModeEnabled
            ? accentPrimary
            : darkAccent.opacity(0.90)
    }

    /// The timeline trackpad's working surface, and — since the owner's 667
    /// pass — the surface every scrollable working area shares with it (read
    /// it through `scrollSurface(replacingDark:)` from a scroll view).
    ///
    /// White mode used to be one hardcoded cool gray for all six light themes.
    /// That was invisible while the trackpad was the only consumer; once the
    /// scroll surfaces adopt it, a cool gray would repaint most of the editor
    /// and break `warm-sand`, `mono-contrast` and the low-blue
    /// `amber-shield-light` in their own largest surface. So it is now one
    /// step off each theme's own `appBackground`, in that theme's own hue
    /// family, keeping `arctic-blue` at exactly the shipped #EBEEF4.
    ///
    /// Always at or above `appBackground` in luminance, which is what lets
    /// every existing "clears the bar on appBackground" audit carry over to it
    /// unchanged (`whiteModeScrollSurfaceIsNeverDarkerThanTheAppBackground`).
    var touchWidgetBase: Color {
        if accentTheme.usesDarkTouchWidgetAppearance {
            return Color(red: 30.0 / 255.0, green: 30.0 / 255.0, blue: 32.0 / 255.0)
        }
        return isWhiteModeEnabled ? lightTouchSurface : Color.white.opacity(0.018)
    }

    private var lightTouchSurface: Color {
        switch accentTheme {
        case .arcticBlue: return Color(red: 235.0 / 255.0, green: 238.0 / 255.0, blue: 244.0 / 255.0) // #EBEEF4
        case .rosePaper, .roseSplit: return Color(red: 245.0 / 255.0, green: 233.0 / 255.0, blue: 235.0 / 255.0) // #F5E9EB
        case .sageStudio, .sageSplit: return Color(red: 235.0 / 255.0, green: 241.0 / 255.0, blue: 234.0 / 255.0) // #EBF1EA
        case .warmSand, .sandSplit: return Color(red: 247.0 / 255.0, green: 237.0 / 255.0, blue: 221.0 / 255.0) // #F7EDDD
        case .monoContrast: return Color(red: 242.0 / 255.0, green: 232.0 / 255.0, blue: 212.0 / 255.0) // #F2E8D4
        case .amberShieldLight: return Color(red: 246.0 / 255.0, green: 234.0 / 255.0, blue: 214.0 / 255.0) // #F6EAD6
        case .blue, .orange, .green, .yellow, .auroraContrast, .amberShieldDark:
            return Color(red: 235.0 / 255.0, green: 238.0 / 255.0, blue: 244.0 / 255.0) // #EBEEF4
        }
    }

    /// Owner (667): "스크롤 배경은 터치패드 배경으로 전부 변경" — every
    /// scrollable working surface reads as the same material as the timeline
    /// trackpad instead of picking up whatever panel/popup/wash it happened to
    /// sit on.
    ///
    /// White mode unifies onto `touchWidgetBase`. Dark hands back the call
    /// site's own shipped surface, because the dark trackpad base is a 1.8%
    /// white wash designed to sit ON a panel — it is not a standalone surface
    /// and a scroll view painted with it would simply go transparent. Same
    /// shape as `floatingPopupSurface(replacingDark:)`, so dark stays
    /// byte-identical per call site. Pass `.clear` where the site inherits its
    /// background today.
    func scrollSurface(replacingDark darkSurface: Color) -> Color {
        guard isWhiteModeEnabled else { return darkSurface }
        return accentTheme.usesDarkTouchWidgetAppearance ? lightTouchSurface : touchWidgetBase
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
        if accentTheme.usesDarkTouchWidgetAppearance {
            return Color.white.opacity(0.16)
        }
        return isWhiteModeEnabled
            ? Color(red: 0.620, green: 0.655, blue: 0.722) // #9EA7B8
            : Color.white.opacity(0.12)
    }

    var trackpadDot: Color {
        if accentTheme.usesDarkTouchWidgetAppearance {
            return Color(white: 0.82, opacity: 0.20)
        }
        return isWhiteModeEnabled
            ? Color(white: 0.34, opacity: 0.36)
            : Color(white: 0.76, opacity: 0.18)
    }

    var rowAlternateFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.960, green: 0.970, blue: 0.986)
            : Color.white.opacity(0.03)
    }

    var rowSelectionFill: Color {
        selectedSubtitleSegmentFill
    }

    var rowBaseText: Color {
        isWhiteModeEnabled
            ? Color.black
            : Color.white.opacity(0.9)
    }

    var gapStroke: Color {
        Color.black
    }

    var inactiveSegmentFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.914, green: 0.932, blue: 0.962)
            : Color.white.opacity(0.015)
    }

    /// High-contrast subtitle fill used at low zoom (whole timeline visible) where
    /// per-block strokes and boundary arrows are suppressed. The normal dark-mode
    /// inactive fill (~1.5% white) is invisible there, so subtitle regions get an
    /// opaque-enough bar to read as aggregated blocks against the dim gaps.
    /// On-device tuning value. White mode already uses a visible opaque fill.
    var lowZoomAggregatedSubtitleFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.914, green: 0.932, blue: 0.962)
            : Color.white.opacity(0.14)
    }

    /// The inactive subtitle-segment fill is almost the background, so this
    /// stroke is the only thing that delimits a subtitle block: 3:1 applies.
    var inactiveSegmentStroke: Color {
        isWhiteModeEnabled
            ? Color(red: 0.443, green: 0.475, blue: 0.533) // #717988
            : Color.white.opacity(0.18)
    }

    var subtleControlFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.918, green: 0.936, blue: 0.966)
            : Color.white.opacity(0.045)
    }

    /// Same argument as `inactiveSegmentStroke`: the subtle control's fill is
    /// within a hair of the panel, so the outline identifies the control.
    var subtleControlStroke: Color {
        isWhiteModeEnabled
            ? Color(red: 107.0 / 255.0, green: 115.0 / 255.0, blue: 128.0 / 255.0) // #6B7380
            : Color.white.opacity(0.22)
    }

    var badgeBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.905, green: 0.928, blue: 0.964)
            : Color.white.opacity(0.035)
    }

    var badgeShadow: Color {
        .clear
    }

    // MARK: - Taption Studio Soft decorative surfaces

    /// Raised card material for Home, settings groups and non-modal editor
    /// chrome. It stays inside the selected theme family; accents and semantic
    /// warning colors remain unchanged.
    var cardBackground: Color {
        isWhiteModeEnabled
            ? lightPanelBackground
            : neutralElevatedBackground.opacity(0.96)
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

    // MARK: - Legacy black-on-dark chrome surfaces
    //
    // Owner report (666, white theme): the video top rail's `Canvas` chip was
    // "the only thing that is far too dark". Its background was written before
    // the palette existed as a literal `Color.black.opacity(0.50)`, which is
    // correct on the dark rail and an isolated near-black box on the light one.
    // `chromeWash` cannot serve these: it maps a WHITE wash onto black ink, so
    // feeding it a black literal would keep the surface dark. The static
    // `subtleControlFill` / `surfaceRecessed` tokens already carry exactly the
    // right white-mode value, but their DARK values (`Color.white.opacity(...)`
    // / #1E1E1E) are not what these call sites ship today — adopting them
    // outright would move dark pixels, the one thing this pass must not do.
    // So the white side reuses the existing tokens and the dark side returns
    // the shipped literal unchanged, byte for byte.

    /// A chip-shaped control that sits ON editor chrome (the video top rail) or
    /// inside a palette-backed panel: `Canvas`, `Adjust`, the canvas numeric
    /// fields. White mode renders it as a raised light chip; the 1pt
    /// `border` stroke is what delimits it in both appearances.
    func chromeChipSurface(darkBlackWash: Double) -> Color {
        isWhiteModeEnabled
            ? subtleControlFill
            : Color.black.opacity(darkBlackWash)
    }

    /// A nested well inside a palette-backed panel (the canvas-size editor
    /// group). Reads as carved-in against the light panel instead of as a hole.
    func chromeWellSurface(darkBlackWash: Double) -> Color {
        isWhiteModeEnabled
            ? surfaceRecessed
            : Color.black.opacity(darkBlackWash)
    }

    /// The 1pt outline of a `chromeChipSurface` / `chromeWellSurface`. Those
    /// fills sit within a hair of their host surface in white mode, so the
    /// outline is the only thing that identifies the control and the 3:1
    /// graphic bar applies to it. Dark returns the shipped `border` wash
    /// unchanged; white mode drops the extra alpha (dark-mode tuning that
    /// pushed `border` down to 2.4-2.6:1 on the light surfaces) and uses the
    /// control stroke, which clears 3:1 on rail, panel, chip and well alike.
    func chromeControlBorder(darkBorderWash: Double) -> Color {
        isWhiteModeEnabled
            ? subtleControlStroke
            : border.opacity(darkBorderWash)
    }

    /// Active/selected state of a chrome chip. Dark keeps the shipped 0.72
    /// accent wash; white mode needs the full-strength fill for the same reason
    /// `accentPrimaryStrongFill` documents — a wash toward a light rail drops
    /// the white label on top of it under 4.5:1.
    var chromeChipActiveSurface: Color {
        isWhiteModeEnabled
            ? accentPrimaryStrongFill
            : accentPrimary.opacity(0.72)
    }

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
