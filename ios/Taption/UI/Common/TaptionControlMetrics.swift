import CoreGraphics
import SwiftUI

/// Shared visible sizing for textual app actions. The visible control stays
/// compact while callers keep a 44-point outer hit region where space allows.
enum TaptionControlMetrics {
    static let popupTitleFontSize: CGFloat = TaptionTypographyMetrics.screenTitleFontSize
    static let textButtonFontSize: CGFloat = 14
    static let textButtonVisibleHeight: CGFloat = 36
    static let minimumTouchTargetHeight: CGFloat = 44
    static let textButtonHorizontalPadding: CGFloat = 16
}

/// One visual contract for every boolean switch in the app.
///
/// `TGL8S4M2Q7`: the settings switch is the product standard. Keep these
/// values independent from row layout so a popup can retain its existing
/// spacing while every switch keeps the same track and thumb geometry.
nonisolated enum TaptionToggleMetrics {
    static let trackWidth: CGFloat = 44
    static let trackHeight: CGFloat = 24
    static let thumbDiameter: CGFloat = 18
    static let thumbTravel: CGFloat = 9
    static let disabledOpacity: Double = 0.40
    static let animationDuration: Double = 0.16

    static func thumbOffset(isOn: Bool) -> CGFloat {
        isOn ? thumbTravel : -thumbTravel
    }
}

/// The visual portion is shared by app-owned Button toggles and SwiftUI
/// `Toggle` controls so neither path can drift from the settings reference.
struct TaptionStandardToggleSwitch: View {
    let isOn: Bool

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(
                    isOn
                        ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                        : editorInterfaceSettings.palette.subtleControlFill
                )
                .frame(
                    width: TaptionToggleMetrics.trackWidth,
                    height: TaptionToggleMetrics.trackHeight
                )

            Circle()
                .fill(
                    isOn
                        ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                        : editorInterfaceSettings.palette.primaryText
                )
                .frame(
                    width: TaptionToggleMetrics.thumbDiameter,
                    height: TaptionToggleMetrics.thumbDiameter
                )
                .offset(x: TaptionToggleMetrics.thumbOffset(isOn: isOn))
        }
        .opacity(isEnabled ? 1 : TaptionToggleMetrics.disabledOpacity)
        .animation(
            .easeInOut(duration: TaptionToggleMetrics.animationDuration),
            value: isOn
        )
        .accessibilityHidden(true)
    }
}

struct TaptionStandardToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                configuration.label
                    .frame(maxWidth: .infinity, alignment: .leading)
                TaptionStandardToggleSwitch(isOn: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension ToggleStyle where Self == TaptionStandardToggleStyle {
    static var taptionStandard: TaptionStandardToggleStyle { .init() }
}

/// Shared modal scrim for the four primary editor popups.
///
/// The popup still dims the complete editor, but the bottom menu band remains
/// interactive so Chapters, Subtitle, Auto Caption and Settings can replace
/// one another with one tap instead of requiring an explicit close first.
struct PrimaryEditorPopupScrim: View {
    let color: Color
    let onDismiss: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        GeometryReader { proxy in
            let bottomMenuPassThroughHeight = max(
                0,
                (horizontalSizeClass == .compact
                    ? EditorBottomMenuLayoutMetrics.minimumPhoneHeight
                    : EditorBottomMenuLayoutMetrics.minimumPadHeight)
                    + proxy.safeAreaInsets.bottom
            )

            ZStack {
                color
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                VStack(spacing: 0) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onDismiss)

                    Color.clear
                        .frame(height: bottomMenuPassThroughHeight)
                        .allowsHitTesting(false)
                }
                .ignoresSafeArea()
            }
        }
        .accessibilityHidden(true)
    }
}

/// Shared visual hierarchy for the editor chrome.
///
/// General Korean/UI copy uses the system face. Call sites opt into a
/// monospaced design only for timecodes, frames and other numeric readouts.
/// These are visual tokens only; they do not alter hit targets or layout
/// ownership.
nonisolated enum TaptionTypographyMetrics {
    static let screenTitleFontSize: CGFloat = 18
    static let panelTitleFontSize: CGFloat = 14
    static let bodyFontSize: CGFloat = 14
    static let buttonFontSize: CGFloat = 14
    static let metadataFontSize: CGFloat = 11
    static let timecodeFontSize: CGFloat = 12
    static let standardIconSize: CGFloat = 18

    /// Compact marker/warning preview family (owner 07-29 1-E: the playhead
    /// subtitle-preview widget's visual language). Shared by the subtitle
    /// editor marker preview popup and the playhead-knob move-marker cards so
    /// the compact preview line size cannot drift per view.
    static let compactPreviewFontSize: CGFloat = 10

    /// One monospaced-digit face for timecode, frame and duration readouts
    /// (owner batch 2026-08-04 #9c). Chrome call sites route through this
    /// shared metric instead of per-view `.system(design: .monospaced)`
    /// literals, so numeric readouts cannot drift onto mixed faces.
    static func timecodeFont(size: CGFloat, weight: Font.Weight) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

/// Taption Studio Soft surface geometry, adapted from the Taption Plan visual
/// hierarchy while preserving the editor's exact timeline geometry.
nonisolated enum TaptionDesignMetrics {
    static let microCornerRadius: CGFloat = 6
    static let controlCornerRadius: CGFloat = 10
    static let cardCornerRadius: CGFloat = 14
    static let sheetCornerRadius: CGFloat = 22

    static let compactSpacing: CGFloat = 8
    static let standardSpacing: CGFloat = 12
    static let standardPadding: CGFloat = 16

    static let cardShadowRadius: CGFloat = 4
    static let cardShadowOffsetY: CGFloat = 1

    /// True modal work is separated from the editor by a restrained scrim.
    /// Contextual controls such as subtitle split deliberately render without
    /// this layer so the surrounding editor stays interactive.
    static let modalScrimOpacity: Double = 0.26

    /// Marker creation/editing is deliberately more modal than lightweight
    /// contextual controls so its focused card remains legible over video.
    static let markerPopupScrimOpacity: Double = 0.50
}

extension View {
    func taptionSoftControlChrome(border: Color) -> some View {
        clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
            .stroke(border, lineWidth: 1)
        )
    }

    func taptionSoftCardChrome(border: Color) -> some View {
        clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
            .stroke(border, lineWidth: 1)
        )
    }

    /// One restrained surface for every app-owned popup and popup menu.
    ///
    /// Popup content may keep its functional selection, warning and destructive
    /// colors, but the container itself deliberately matches the Home cards:
    /// one raised surface, one low-emphasis hairline and one shallow shadow.
    /// This prevents settings, subtitle tools and timeline actions from each
    /// inventing a separate modal visual language.
    func taptionMainScreenPopupChrome(palette: EditorChromePalette) -> some View {
        background(palette.cardBackground)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                .stroke(palette.cardBorder, lineWidth: 1)
            )
            .shadow(
                color: palette.floatingCardShadow,
                radius: TaptionDesignMetrics.cardShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.cardShadowOffsetY
            )
    }

    /// A nested popup group uses the same recessed material as the main editor
    /// work areas. It has no independent shadow, so the hierarchy stays quiet.
    func taptionMainScreenPopupSectionChrome(palette: EditorChromePalette) -> some View {
        background(palette.surfaceRecessed)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                .stroke(palette.decorativeDivider, lineWidth: 1)
            )
    }
}
