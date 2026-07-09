import SwiftUI

struct EditorChromePalette {
    let isWhiteModeEnabled: Bool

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

    var appBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.947, green: 0.952, blue: 0.960)
            : Color.black
    }

    var panelBackground: Color {
        isWhiteModeEnabled
            ? Color(red: 0.972, green: 0.976, blue: 0.982)
            : Color.black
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
            : Color.white
    }

    var secondaryText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.286, green: 0.322, blue: 0.392)
            : Color.white.opacity(0.82)
    }

    var mutedText: Color {
        isWhiteModeEnabled
            ? Color(red: 0.430, green: 0.468, blue: 0.542)
            : Color.white.opacity(0.62)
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
            : Color(red: 0.035, green: 0.038, blue: 0.042)
    }

    var popupBorder: Color {
        accentPrimaryBorder
    }

    var accentPrimary: Color {
        isWhiteModeEnabled ? whiteModeTeal : Color.cyan
    }

    var accentSecondary: Color {
        isWhiteModeEnabled
            ? whiteModeNavy
            : Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0)
    }

    var accentWarning: Color {
        isWhiteModeEnabled
            ? whiteModeAmber
            : Color(red: 1.0, green: 0.93, blue: 0.0)
    }

    var recognizedVoiceInputTextAccent: Color {
        isWhiteModeEnabled
            ? Color(red: 0.000, green: 0.450, blue: 1.000)
            : Color(red: 0.000, green: 0.920, blue: 1.000)
    }

    var accentAlert: Color {
        isWhiteModeEnabled
            ? whiteModeOrange
            : Color(red: 1.0, green: 0.12, blue: 0.35)
    }

    var accentOnPrimary: Color {
        isWhiteModeEnabled ? Color.white : Color.black
    }

    var accentPrimaryFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.15)
            : Color.cyan.opacity(0.10)
    }

    var accentPrimarySoftFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.08)
            : Color.cyan.opacity(0.08)
    }

    var selectedSubtitleSegmentFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.24)
            : Color.cyan.opacity(0.22)
    }

    var selectedGapFill: Color {
        let base = Color(red: 1.0, green: 0.93, blue: 0.0)
        return isWhiteModeEnabled ? base.opacity(0.26) : base.opacity(0.24)
    }

    var accentPrimaryStrongFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.90)
            : Color.cyan.opacity(0.95)
    }

    var accentPrimaryBorder: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.46)
            : Color.cyan.opacity(0.74)
    }

    var accentPrimaryStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.86)
            : Color.cyan.opacity(0.95)
    }

    var selectedGapStroke: Color {
        let base = Color(red: 1.0, green: 0.95, blue: 0.0)
        return isWhiteModeEnabled ? base.opacity(0.90) : base.opacity(0.98)
    }

    var accentPrimaryOutline: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.26)
            : Color.cyan.opacity(0.18)
    }

    var accentTrackpadTouchFill: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.16)
            : Color.cyan.opacity(0.22)
    }

    var accentTrackpadTouchStroke: Color {
        isWhiteModeEnabled
            ? accentPrimary.opacity(0.82)
            : Color.cyan.opacity(0.90)
    }

    var keyboardOverlayEnabledFill: Color {
        Color.black
    }

    var keyboardOverlayEnabledStroke: Color {
        Color.white.opacity(0.28)
    }

    var keyboardOverlayEnabledIcon: Color {
        Color.white
    }

    var keyboardOverlayDisabledFill: Color {
        Color.black.opacity(0.50)
    }

    var keyboardOverlayDisabledStroke: Color {
        Color.white.opacity(0.14)
    }

    var keyboardOverlayDisabledIcon: Color {
        Color.white.opacity(0.40)
    }

    var keyboardOverlayCenterFill: Color {
        Color.black
    }

    var keyboardOverlayCenterStroke: Color {
        Color.white.opacity(0.28)
    }

    var keyboardOverlayCenterIcon: Color {
        Color.white
    }

    var keyboardOverlayMoveArmedCenterIcon: Color {
        Color(red: 0.12, green: 0.53, blue: 1.0)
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
