import SwiftUI

/// User-selectable accent theme for the dark editor chrome (C1).
/// Base surfaces stay a shared neutral graphite; only the primary/selection accent
/// hue changes. Owner-confirmed shades: Set ① (Tokyo Night family).
enum EditorAccentTheme: String, CaseIterable, Codable, Sendable {
    case blue
    case orange
    case green
    case yellow

    /// Dark-mode accent hue that drives the primary/selection chrome.
    var darkAccent: Color {
        switch self {
        case .blue:   return Color(red: 122.0 / 255.0, green: 162.0 / 255.0, blue: 247.0 / 255.0) // #7AA2F7
        case .orange: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0) // #FF9E64
        case .green:  return Color(red: 158.0 / 255.0, green: 206.0 / 255.0, blue: 106.0 / 255.0) // #9ECE6A
        case .yellow: return Color(red: 224.0 / 255.0, green: 175.0 / 255.0, blue: 104.0 / 255.0) // #E0AF68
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
        }
    }

    /// The old "subtitle blue" family: subtitle scissors, unselected clip box.
    /// Must contrast with clipEmphasis inside every theme.
    var subtitleCutTint: Color {
        self == .blue ? Color.blue : darkAccent
    }

    /// The old "silence purple" family: silence lanes, secondary structures.
    var silenceLane: Color {
        switch self {
        case .blue:   return Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0) // #BF5AF2
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0) // #F7768E rose
        case .green:  return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0) // #73DACA aqua
        case .yellow: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0) // #FF9E64 orange
        }
    }

    /// The old "cyan info" family: zoom badge, recognized-voice text.
    var infoAccent: Color {
        switch self {
        case .blue:   return Color(red: 0.000, green: 0.920, blue: 1.000)
        case .orange: return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0) // #73DACA
        case .green:  return Color(red: 125.0 / 255.0, green: 207.0 / 255.0, blue: 255.0 / 255.0) // #7DCFFF
        case .yellow: return Color(red: 42.0 / 255.0, green: 195.0 / 255.0, blue: 222.0 / 255.0) // #2AC3DE
        }
    }

    /// Existing hot-pink menu selection family.
    var menuSelectionAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 10.0 / 255.0, blue: 168.0 / 255.0) // #FF0AA8
        case .orange: return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0)
        case .green:  return Color(red: 187.0 / 255.0, green: 154.0 / 255.0, blue: 247.0 / 255.0)
        case .yellow: return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0)
        }
    }

    /// Error/destructive family. Blue preserves the existing iOS-red tone.
    var destructiveAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.27, blue: 0.23)
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0)
        case .green:  return Color(red: 255.0 / 255.0, green: 122.0 / 255.0, blue: 110.0 / 255.0)
        case .yellow: return Color(red: 214.0 / 255.0, green: 101.0 / 255.0, blue: 120.0 / 255.0)
        }
    }

    /// Attention/boundary-adjustment family.
    var alertAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.12, blue: 0.35)
        case .orange: return Color(red: 247.0 / 255.0, green: 118.0 / 255.0, blue: 142.0 / 255.0)
        case .green:  return Color(red: 255.0 / 255.0, green: 158.0 / 255.0, blue: 100.0 / 255.0)
        case .yellow: return Color(red: 187.0 / 255.0, green: 86.0 / 255.0, blue: 143.0 / 255.0)
        }
    }

    /// Existing fluorescent-yellow message/unsaved-text family.
    var warningAccent: Color {
        switch self {
        case .blue:   return Color(red: 1.0, green: 0.93, blue: 0.0)
        case .orange: return Color(red: 224.0 / 255.0, green: 175.0 / 255.0, blue: 104.0 / 255.0)
        case .green:  return Color(red: 255.0 / 255.0, green: 196.0 / 255.0, blue: 104.0 / 255.0)
        case .yellow: return Color(red: 255.0 / 255.0, green: 202.0 / 255.0, blue: 113.0 / 255.0)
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
        }
    }

    /// Resting/moving playhead colors keep their blue-theme green/purple identity.
    var playheadRestingAccent: Color {
        switch self {
        case .blue:   return Color(red: 68.0 / 255.0, green: 1.0, blue: 136.0 / 255.0)
        case .orange: return Color(red: 125.0 / 255.0, green: 207.0 / 255.0, blue: 255.0 / 255.0)
        case .green:  return Color(red: 115.0 / 255.0, green: 218.0 / 255.0, blue: 202.0 / 255.0)
        case .yellow: return Color(red: 42.0 / 255.0, green: 195.0 / 255.0, blue: 222.0 / 255.0)
        }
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

    /// Shared surface for the floating dark popups (touch-widget menus, marker
    /// memo, playhead knob actions) that render dark chrome regardless of white
    /// mode. Retuned from the legacy near-black #090A0B to the Claude-tone ramp.
    static let darkPopupSurface = Color(red: 58.0 / 255.0, green: 58.0 / 255.0, blue: 58.0 / 255.0) // #3A3A3A

    private var whiteModeTeal: Color {
        Color(red: 0.098, green: 0.616, blue: 0.420)
    }

    private var whiteModeNavy: Color {
        Color(red: 0.153, green: 0.247, blue: 0.529)
    }

    private var whiteModeOrange: Color {
        Color(red: 0.918, green: 0.439, blue: 0.152)
    }

    private var whiteModeAmber: Color {
        Color(red: 0.812, green: 0.644, blue: 0.126)
    }

    // MARK: - Warm graphite dark base ("Claude tone", owner-confirmed C1 Base A)

    private var neutralAppBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 37.0 / 255.0, green: 37.0 / 255.0, blue: 37.0 / 255.0)
        case .orange: return Color(red: 40.0 / 255.0, green: 37.0 / 255.0, blue: 35.0 / 255.0)
        case .green:  return Color(red: 36.0 / 255.0, green: 40.0 / 255.0, blue: 36.0 / 255.0)
        case .yellow: return Color(red: 40.0 / 255.0, green: 39.0 / 255.0, blue: 33.0 / 255.0)
        }
    }

    private var neutralPanelBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 47.0 / 255.0, green: 47.0 / 255.0, blue: 47.0 / 255.0)
        case .orange: return Color(red: 50.0 / 255.0, green: 46.0 / 255.0, blue: 43.0 / 255.0)
        case .green:  return Color(red: 45.0 / 255.0, green: 50.0 / 255.0, blue: 46.0 / 255.0)
        case .yellow: return Color(red: 50.0 / 255.0, green: 48.0 / 255.0, blue: 42.0 / 255.0)
        }
    }

    private var neutralElevatedBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 58.0 / 255.0, green: 58.0 / 255.0, blue: 58.0 / 255.0)
        case .orange: return Color(red: 61.0 / 255.0, green: 55.0 / 255.0, blue: 51.0 / 255.0)
        case .green:  return Color(red: 55.0 / 255.0, green: 61.0 / 255.0, blue: 56.0 / 255.0)
        case .yellow: return Color(red: 61.0 / 255.0, green: 58.0 / 255.0, blue: 49.0 / 255.0)
        }
    }

    private var neutralRecessedBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 30.0 / 255.0, green: 30.0 / 255.0, blue: 30.0 / 255.0)
        case .orange: return Color(red: 32.0 / 255.0, green: 29.0 / 255.0, blue: 27.0 / 255.0)
        case .green:  return Color(red: 28.0 / 255.0, green: 32.0 / 255.0, blue: 29.0 / 255.0)
        case .yellow: return Color(red: 32.0 / 255.0, green: 31.0 / 255.0, blue: 26.0 / 255.0)
        }
    }

    private var neutralToolbarBackground: Color {
        switch accentTheme {
        case .blue:   return Color(red: 42.0 / 255.0, green: 42.0 / 255.0, blue: 42.0 / 255.0)
        case .orange: return Color(red: 45.0 / 255.0, green: 41.0 / 255.0, blue: 38.0 / 255.0)
        case .green:  return Color(red: 41.0 / 255.0, green: 45.0 / 255.0, blue: 41.0 / 255.0)
        case .yellow: return Color(red: 45.0 / 255.0, green: 43.0 / 255.0, blue: 37.0 / 255.0)
        }
    }

    private var neutralPrimaryText: Color {
        Color(red: 232.0 / 255.0, green: 232.0 / 255.0, blue: 232.0 / 255.0) // #E8E8E8
    }

    private var neutralSecondaryText: Color {
        Color(red: 179.0 / 255.0, green: 179.0 / 255.0, blue: 179.0 / 255.0) // #B3B3B3
    }

    private var neutralMutedText: Color {
        Color(red: 133.0 / 255.0, green: 133.0 / 255.0, blue: 133.0 / 255.0) // #858585
    }

    /// Active dark-mode accent hue (drives primary/selection chrome + derived fills).
    private var darkAccent: Color {
        accentTheme.darkAccent
    }

    var appBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.947, green: 0.952, blue: 0.960)
            : neutralAppBackground
    }

    /// Owner: the top menu-bar band is ONE unified slightly-darker gray
    /// across the whole width (no second wash over the video panel).
    var topMenuBarBackground: Color {
        if isWhiteModeEnabled {
            return Color(red: 0.905, green: 0.910, blue: 0.918)
        }
        switch accentTheme {
        case .blue:   return Color(red: 33.0 / 255.0, green: 33.0 / 255.0, blue: 33.0 / 255.0)
        case .orange: return Color(red: 36.0 / 255.0, green: 32.0 / 255.0, blue: 30.0 / 255.0)
        case .green:  return Color(red: 31.0 / 255.0, green: 36.0 / 255.0, blue: 32.0 / 255.0)
        case .yellow: return Color(red: 36.0 / 255.0, green: 35.0 / 255.0, blue: 29.0 / 255.0)
        }
    }

    var panelBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.972, green: 0.976, blue: 0.982)
            : neutralPanelBackground
    }

    /// Recessed working wells (global mini-map, trackpad touch surface) sit a
    /// step darker than the app base so they read as carved-in, never black.
    var surfaceRecessed: Color {
        isWhiteModeEnabled
            ? Color(red: 0.958, green: 0.962, blue: 0.968)
            : neutralRecessedBackground
    }

    /// Floating control strips (transport pill, zoom toolbar, keyboard edit
    /// bar) sit between panel and popup so the chrome keeps tonal variety.
    var toolbarBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.968, green: 0.972, blue: 0.978)
            : neutralToolbarBackground
    }

    var panelBackgroundAlt: Color {
        isWhiteModeEnabled
            ? Color(red: 0.982, green: 0.986, blue: 0.992)
            : Color.white.opacity(0.018)
    }

    var border: Color {
        isWhiteModeEnabled
            ? Color(red: 0.776, green: 0.800, blue: 0.842)
            : Color.white.opacity(0.16)
    }

    var divider: Color {
        isWhiteModeEnabled
            ? Color(red: 0.832, green: 0.850, blue: 0.886)
            : Color.white.opacity(0.14)
    }

    var primaryText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.094, green: 0.106, blue: 0.137)
            : neutralPrimaryText
    }

    var secondaryText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.286, green: 0.322, blue: 0.392)
            : neutralSecondaryText
    }

    var mutedText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.430, green: 0.468, blue: 0.542)
            : neutralMutedText
    }

    var faintText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.520, green: 0.556, blue: 0.620)
            : Color.white.opacity(0.55)
    }

    var overlayScrim: Color {
        isWhiteModeEnabled
            ? Color.black.opacity(0.20)
            : Color.black.opacity(0.58)
    }

    var popupBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.977, green: 0.984, blue: 0.992)
            : neutralElevatedBackground
    }

    var popupBorder: Color {
        accentPrimaryBorder
    }

    var accentPrimary: Color {
        isWhiteModeEnabled ? whiteModeTeal : darkAccent
    }

    var accentSecondary: Color {
        isWhiteModeEnabled
            ? whiteModeNavy
            : accentTheme.silenceLane
    }

    var accentWarning: Color {
        isWhiteModeEnabled ? whiteModeAmber : accentTheme.warningAccent
    }

    var recognizedVoiceInputTextAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.000, green: 0.450, blue: 1.000)
            : accentTheme.infoAccent
    }

    /// Theme-following info hue for chrome badges (zoom readout etc.).
    var infoAccentColor: Color {
        isWhiteModeEnabled ? whiteModeTeal : accentTheme.infoAccent
    }

    /// Theme-following old-yellow family for env-capable call sites.
    var clipEmphasisAccent: Color {
        isWhiteModeEnabled ? whiteModeAmber : accentTheme.clipEmphasis
    }

    var accentAlert: Color {
        isWhiteModeEnabled ? whiteModeOrange : accentTheme.alertAccent
    }

    var destructiveAccent: Color {
        isWhiteModeEnabled ? whiteModeOrange : accentTheme.destructiveAccent
    }

    var menuSelectionAccent: Color {
        isWhiteModeEnabled ? whiteModeTeal : accentTheme.menuSelectionAccent
    }

    var timingEditAccent: Color {
        isWhiteModeEnabled ? accentSecondary : accentTheme.timingEditAccent
    }

    var playheadRestingAccent: Color {
        isWhiteModeEnabled ? accentPrimary : accentTheme.playheadRestingAccent
    }

    var playheadMovingAccent: Color {
        isWhiteModeEnabled ? accentSecondary : accentTheme.playheadMovingAccent
    }

    var waveformAccent: Color {
        accentPrimary
    }

    var accentOnPrimary: Color {
        isWhiteModeEnabled ? Color.white : Color.black
    }

    var accentPrimaryFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.15)
            : darkAccent.opacity(0.10)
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

    var accentPrimaryStrongFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.90)
            : darkAccent.opacity(0.95)
    }

    var accentPrimaryBorder: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.46)
            : darkAccent.opacity(0.74)
    }

    var accentPrimaryStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.86)
            : darkAccent.opacity(0.95)
    }

    var selectedGapStroke: Color {
        let base = accentTheme.selectedGapStrokeBase
        return isWhiteModeEnabled ? base.opacity(0.90) : base.opacity(0.98)
    }

    var accentPrimaryOutline: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.26)
            : darkAccent.opacity(0.18)
    }

    var accentTrackpadTouchFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.16)
            : darkAccent.opacity(0.22)
    }

    var accentTrackpadTouchStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.82)
            : darkAccent.opacity(0.90)
    }

    var touchWidgetBase: Color {
        isWhiteModeEnabled
            ? Color(red: 0.920, green: 0.934, blue: 0.956)
            : Color.white.opacity(0.018)
    }

    var touchWidgetBorder: Color {
        isWhiteModeEnabled
            ? Color(red: 0.736, green: 0.768, blue: 0.824)
            : Color.white.opacity(0.12)
    }

    var trackpadDot: Color {
        isWhiteModeEnabled
            ? Color(white: 0.47, opacity: 0.22)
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
            ? Color(red: 0.120, green: 0.144, blue: 0.196)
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

    var inactiveSegmentStroke: Color {
        isWhiteModeEnabled
            ? Color(red: 0.656, green: 0.692, blue: 0.760)
            : Color.white.opacity(0.18)
    }

    var subtleControlFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.918, green: 0.936, blue: 0.966)
            : Color.white.opacity(0.045)
    }

    var subtleControlPressedFill: Color {
        isWhiteModeEnabled
            ? Color(red: 0.892, green: 0.918, blue: 0.954)
            : Color.white.opacity(0.12)
    }

    var subtleControlStroke: Color {
        isWhiteModeEnabled
            ? Color(red: 0.618, green: 0.660, blue: 0.732)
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
}
