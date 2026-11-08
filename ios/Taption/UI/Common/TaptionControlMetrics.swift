import CoreGraphics
import SwiftUI
import TaptionThemeKit

/// App bridge for the UI-free design-token package.
///
/// Shipping views consume semantic or component values through this bridge;
/// primitive JSON values never become a second app-side policy.
nonisolated enum TaptionDesignTokens {
    static let catalog = TaptionDesignTokenCatalog.bundled
    static let semantic = catalog.semantic
    static let components = catalog.components
}

/// Shared visible sizing for textual app actions. The visible control stays
/// compact while callers keep a 44-point outer hit region where space allows.
enum TaptionControlMetrics {
    static let popupTitleFontSize: CGFloat = TaptionTypographyMetrics.screenTitleFontSize
    static let textButtonFontSize = CGFloat(TaptionDesignTokens.semantic.typography.buttonFontSize)
    static let textButtonVisibleHeight = CGFloat(
        TaptionDesignTokens.semantic.size.textButtonVisibleHeight
    )
    static let minimumTouchTargetHeight = CGFloat(
        TaptionDesignTokens.semantic.size.minimumTouchTarget
    )
    static let textButtonHorizontalPadding = CGFloat(
        TaptionDesignTokens.semantic.spacing.contentPadding
    )
}

enum TaptionPopupTextRole {
    case title
    case body
    case metadata
    case action
    case primaryAction
    case destructive
    case disabled

    var font: Font {
        switch self {
        case .title:
            return .system(
                size: TaptionTypographyMetrics.screenTitleFontSize,
                weight: .semibold
            )
        case .body:
            return .system(
                size: TaptionTypographyMetrics.bodyFontSize,
                weight: .regular
            )
        case .metadata:
            return .system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .regular
            )
        case .action, .primaryAction, .destructive, .disabled:
            return TaptionButtonFamily.listRowAction.metrics.font()
        }
    }

    func color(palette: EditorChromePalette) -> Color {
        switch self {
        case .title, .body, .action:
            return palette.primaryText
        case .metadata:
            return palette.secondaryText
        case .primaryAction:
            return palette.accentOnPrimary
        case .destructive:
            return palette.destructiveAccent
        case .disabled:
            return palette.mutedText.opacity(0.58)
        }
    }
}

/// One layout contract for app-owned popup menus and their command rows.
/// Content-specific popups may retain their documented viewport policy, but
/// their menu chrome, type hierarchy and ordinary command rows use this table.
nonisolated enum TaptionPopupMetrics {
    private static let tokens = TaptionDesignTokens.components.settings
    static let menuWidth = CGFloat(tokens.popup.menuWidth)
    static let standardCardWidth = CGFloat(tokens.popup.standardCardWidth)
    static let compactCardWidth = CGFloat(tokens.popup.compactCardWidth)
    static let contentPadding = TaptionDesignMetrics.standardPadding
    static let sectionSpacing = TaptionDesignMetrics.standardSpacing
    static let rowSpacing = TaptionDesignMetrics.compactSpacing
    static let actionSpacing = TaptionDesignMetrics.compactSpacing
    static let rowHeight = TaptionButtonFamily.listRowAction.metrics.visibleHeight
    static let iconSlotWidth = TaptionTypographyMetrics.standardIconSize
    static let titleFontSize = TaptionTypographyMetrics.screenTitleFontSize
    static let bodyFontSize = TaptionTypographyMetrics.bodyFontSize
    static let metadataFontSize = TaptionTypographyMetrics.metadataFontSize
    static let actionFontSize = TaptionTypographyMetrics.buttonFontSize

    static func resolvedCardWidth(
        availableWidth: CGFloat,
        compact: Bool
    ) -> CGFloat {
        let preferred = compact ? compactCardWidth : standardCardWidth
        return min(
            preferred,
            max(
                CGFloat(tokens.popup.minimumCardWidth),
                availableWidth - contentPadding * 2
            )
        )
    }
}

nonisolated enum TaptionSettingsDropdownMetrics {
    private static let tokens = TaptionDesignTokens.components.settings.dropdown
    static let compactVisibleHeight = CGFloat(tokens.compactVisibleHeight)
    static let standardVisibleHeight = CGFloat(tokens.standardVisibleHeight)
    static let horizontalPadding = CGFloat(tokens.horizontalPadding)
}

extension View {
    func taptionPopupTextStyle(
        _ role: TaptionPopupTextRole,
        palette: EditorChromePalette
    ) -> some View {
        font(role.font)
            .foregroundStyle(role.color(palette: palette))
    }
}

struct TaptionPopupCommandRow: View {
    let title: String
    var systemImage: String?
    var isEnabled = true
    var showsDisabledAppearance = false
    var isDestructive = false
    var iconTint: Color?
    /// UXD015H C10/C11: a row that opens another screen or popup carries the
    /// trailing navigation chevron and an "Opens ..." hint; an immediate action
    /// keeps only its own icon.
    var opensDestinationHint: String?
    /// A row inside a phone sheet list drops its own wash and border; the
    /// sheet separates groups instead (IPHN019A1). Every other caller keeps
    /// the bordered command row.
    var showsRowChrome = true
    let action: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        title: String,
        systemImage: String? = nil,
        isEnabled: Bool = true,
        showsDisabledAppearance: Bool = false,
        isDestructive: Bool = false,
        iconTint: Color? = nil,
        opensDestinationHint: String? = nil,
        showsRowChrome: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.isEnabled = isEnabled
        self.showsDisabledAppearance = showsDisabledAppearance
        self.isDestructive = isDestructive
        self.iconTint = iconTint
        self.opensDestinationHint = opensDestinationHint
        self.showsRowChrome = showsRowChrome
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                if let systemImage {
                    if showsRowChrome {
                        Image(systemName: systemImage)
                            .font(.system(
                                size: TaptionPopupMetrics.iconSlotWidth,
                                weight: .semibold
                            ))
                            .foregroundStyle(iconTint ?? foregroundColor)
                            .frame(width: TaptionPopupMetrics.iconSlotWidth)
                    } else {
                        // A phone sheet row matches the thin tab bar glyphs and
                        // fits wide symbols into the same square slot.
                        Image(systemName: systemImage)
                            .resizable()
                            .scaledToFit()
                            .fontWeight(.thin)
                            .foregroundStyle(iconTint ?? foregroundColor)
                            .frame(
                                width: TaptionPopupMetrics.iconSlotWidth,
                                height: TaptionPopupMetrics.iconSlotWidth
                            )
                    }
                }

                Text(title)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if opensDestinationHint != nil {
                    Image(systemName: "chevron.right")
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityHidden(true)
                } else {
                    Spacer(minLength: 0)
                }
            }
            .font(TaptionPopupTextRole.action.font)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, TaptionButtonFamily.listRowAction.metrics.horizontalPadding)
            .frame(
                maxWidth: .infinity,
                minHeight: TaptionPopupMetrics.rowHeight,
                alignment: .leading
            )
            .modifier(TaptionPopupCommandRowChrome(
                isVisible: showsRowChrome,
                wash: editorInterfaceSettings.palette.chromeWash(isEnabled ? 0.06 : 0.025),
                border: borderColor
            ))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(title)
        .accessibilityHint(opensDestinationHint ?? "")
    }

    private var foregroundColor: Color {
        guard isEnabled && !showsDisabledAppearance else {
            return TaptionPopupTextRole.disabled.color(
                palette: editorInterfaceSettings.palette
            )
        }
        return isDestructive
            ? TaptionPopupTextRole.destructive.color(
                palette: editorInterfaceSettings.palette
            )
            : TaptionPopupTextRole.action.color(
                palette: editorInterfaceSettings.palette
            )
    }

    private var borderColor: Color {
        guard isEnabled && !showsDisabledAppearance else {
            return editorInterfaceSettings.palette.popupBorder.opacity(0.28)
        }
        return isDestructive
            ? editorInterfaceSettings.palette.destructiveAccent.opacity(0.55)
            : editorInterfaceSettings.palette.popupBorder.opacity(0.65)
    }
}

private struct TaptionPopupCommandRowChrome: ViewModifier {
    let isVisible: Bool
    let wash: Color
    let border: Color

    func body(content: Content) -> some View {
        if isVisible {
            content
                .background(wash)
                .taptionSoftControlChrome(border: border)
        } else {
            content
        }
    }
}

/// One visual contract for every boolean switch in the app.
///
/// `TGL8S4M2Q7`: the settings switch is the product standard. Keep these
/// values independent from row layout so a popup can retain its existing
/// spacing while every switch keeps the same track and thumb geometry.
nonisolated enum TaptionToggleMetrics {
    private static let tokens = TaptionDesignTokens.components.toggle

    static let trackWidth = CGFloat(tokens.trackWidth)
    static let trackHeight = CGFloat(tokens.trackHeight)
    static let thumbDiameter = CGFloat(tokens.thumbDiameter)
    static let thumbTravel = CGFloat(tokens.thumbTravel)
    static let disabledOpacity = tokens.disabledOpacity
    static let animationDuration = tokens.animationDuration
    static let selectedThumbOpacity = tokens.selectedThumbOpacity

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
                        ? editorInterfaceSettings.palette.accentOnPrimary.opacity(
                            TaptionToggleMetrics.selectedThumbOpacity
                        )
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
    private static let tokens = TaptionDesignTokens.semantic.typography

    static let screenTitleFontSize = CGFloat(tokens.screenTitleFontSize)
    static let panelTitleFontSize = CGFloat(tokens.panelTitleFontSize)
    static let bodyFontSize = CGFloat(tokens.bodyFontSize)
    /// UXD015H S4 body line spacing; reading surfaces share one value.
    static let bodyLineSpacing = CGFloat(tokens.bodyLineSpacing)
    /// UXD015H S2 section step: 16 pt semibold, one step above 14 pt labels.
    static let sectionTitleFontSize = CGFloat(tokens.sectionTitleFontSize)
    static let buttonFontSize = CGFloat(tokens.buttonFontSize)
    static let metadataFontSize = CGFloat(tokens.metadataFontSize)
    static let timecodeFontSize = CGFloat(tokens.timecodeFontSize)
    static let standardIconSize = CGFloat(TaptionDesignTokens.semantic.size.standardIcon)

    /// Compact marker/warning preview family (owner 07-29 1-E: the playhead
    /// subtitle-preview widget's visual language). Shared by the subtitle
    /// editor marker preview popup and the playhead-knob move-marker cards so
    /// the compact preview line size cannot drift per view.
    static let compactPreviewFontSize = CGFloat(tokens.compactPreviewFontSize)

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
    private static let semantic = TaptionDesignTokens.semantic
    private static let popup = TaptionDesignTokens.components.popup

    static let microCornerRadius = CGFloat(semantic.radius.micro)
    static let controlCornerRadius = CGFloat(semantic.radius.control)
    static let cardCornerRadius = CGFloat(popup.cardCornerRadius)
    static let popupSectionCornerRadius = CGFloat(popup.sectionCornerRadius)
    static let sheetCornerRadius = CGFloat(semantic.radius.sheet)

    // Q13 = A (2026-10-24): the spacing scale was incomplete. Padding literals
    // of 2/6/10/14/18/24 were written directly at ~84 call sites because no
    // token existed, so the scale stopped at 4/8/12/16 and every value in
    // between was ad hoc. These are the missing steps of the same 2 pt ramp —
    // named by role, not by number, so a later change to the scale is a catalog
    // edit rather than a search-and-replace.
    //
    //   hairline(2) → micro(4) → tight(6) → compact(8) → snug(10) →
    //   standard(12) → relaxed(14) → contentPadding(16) → roomy(18) → large(24)
    //
    // Values 3, 5 and 9 are deliberately NOT given tokens: they are off the
    // 2 pt ramp (each is one point off a real step) and exist at 26 call sites
    // that are documented exceptions, not scale steps. Adding tokens for them
    // would legitimise drift instead of recording it.
    static let hairlineSpacing = CGFloat(semantic.spacing.hairline)
    static let microSpacing = CGFloat(semantic.spacing.micro)
    static let tightSpacing = CGFloat(semantic.spacing.tight)
    static let compactSpacing = CGFloat(semantic.spacing.compact)
    static let snugSpacing = CGFloat(semantic.spacing.snug)
    static let standardSpacing = CGFloat(semantic.spacing.standard)
    static let relaxedSpacing = CGFloat(semantic.spacing.relaxed)
    static let standardPadding = CGFloat(semantic.spacing.contentPadding)
    static let roomySpacing = CGFloat(semantic.spacing.roomy)
    static let largeSpacing = CGFloat(semantic.spacing.large)

    static let cardShadowRadius = CGFloat(popup.shadowRadius)
    static let cardShadowOffsetY = CGFloat(popup.shadowOffsetY)
    static let standardBorderWidth = CGFloat(semantic.border.standardWidth)
    static let popupBorderWidth = CGFloat(popup.borderWidth)

    /// True modal work is separated from the editor by a restrained scrim.
    /// Contextual controls such as subtitle split deliberately render without
    /// this layer so the surrounding editor stays interactive.
    static let modalScrimOpacity = semantic.opacity.modalScrim

    /// Marker creation/editing is deliberately more modal than lightweight
    /// contextual controls so its focused card remains legible over video.
    static let markerPopupScrimOpacity = semantic.opacity.markerPopupScrim
}

extension TaptionDesignMetrics {
    /// One disabled-control opacity (`taption-opacity-disabled`). Call sites
    /// route through `taptionDisabledAppearance(_:)` instead of a literal.
    static let disabledOpacity = TaptionDesignTokens.semantic.opacity.disabled
}

extension View {
    /// C1: the shared dimming for a disabled control. It reads the semantic
    /// disabled-opacity token so no call site invents its own 0.35-0.62 value.
    func taptionDisabledAppearance(_ isDisabled: Bool) -> some View {
        opacity(isDisabled ? TaptionDesignMetrics.disabledOpacity : 1)
    }

    /// C2: the shared single-line text-field chrome. The caller keeps its own
    /// font, keyboard and accessibility identifier; this owns only the padding,
    /// minimum height, soft fill and control-radius outline.
    func taptionTextFieldChrome(
        palette: EditorChromePalette,
        minHeight: CGFloat = TaptionControlMetrics.minimumTouchTargetHeight
    ) -> some View {
        padding(.horizontal, TaptionDesignMetrics.standardSpacing)
            .frame(minHeight: minHeight)
            .background(palette.chromeWash(0.05))
            .taptionSoftControlChrome(border: palette.chromeOutline(0.16))
    }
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
            .stroke(border, lineWidth: TaptionDesignMetrics.standardBorderWidth)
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
            .stroke(border, lineWidth: TaptionDesignMetrics.standardBorderWidth)
        )
    }

    /// One restrained surface for every app-owned popup and popup menu.
    ///
    /// Popup content may keep its functional selection, warning and destructive
    /// colors, but the container itself deliberately matches the Home cards:
    /// one raised surface, one low-emphasis hairline and one shallow shadow.
    /// This prevents settings, subtitle tools and timeline actions from each
    /// inventing a separate modal visual language.
    /// IPHNUX1107: on iPhone a primary popup sits on the bottom edge as a
    /// sheet, with a grabber that drags it down to dismiss. Elsewhere it stays
    /// the centred card.
    func taptionPhoneSheetPlacement(
        isActive: Bool,
        palette: EditorChromePalette,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(TaptionPhoneSheetPlacement(isActive: isActive, palette: palette, onDismiss: onDismiss))
    }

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
                .stroke(
                    palette.cardBorder,
                    lineWidth: TaptionDesignMetrics.popupBorderWidth
                )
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
                    cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupSectionCornerRadius,
                    style: .continuous
                )
                .stroke(
                    palette.decorativeDivider,
                    lineWidth: TaptionDesignMetrics.popupBorderWidth
                )
            )
    }
}


/// IPHNUX1107: bottom-edge placement and drag-to-dismiss for the primary
/// popups on iPhone (Settings, Subtitle Style, Auto Caption, Chapters).
struct TaptionPhoneSheetPlacement: ViewModifier {
    let isActive: Bool
    let palette: EditorChromePalette
    let onDismiss: () -> Void

    // `GestureState` also resets when the system cancels the drag.
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.18)))
    private var dragOffset: CGFloat = 0

    func body(content: Content) -> some View {
        if isActive {
            content
                .overlay(alignment: .top) {
                    Capsule(style: .continuous)
                        .fill(palette.mutedText.opacity(0.55))
                        .frame(width: 36, height: 5)
                        .padding(.top, 5)
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .top)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 4)
                                .updating($dragOffset) { value, state, _ in
                                    state = max(0, value.translation.height)
                                }
                                .onEnded { value in
                                    if value.translation.height > TaptionPhoneSheet<EmptyView, EmptyView, EmptyView>.dismissDragDistance {
                                        onDismiss()
                                    }
                                }
                        )
                        .accessibilityHidden(true)
                }
                .offset(y: dragOffset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        } else {
            content
        }
    }
}
