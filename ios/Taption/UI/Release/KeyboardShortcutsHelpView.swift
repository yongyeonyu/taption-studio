import SwiftUI

/// Owner-approved commercial-NLE UX candidate: keyboard shortcuts help.
/// A discoverable, scrollable cheat sheet listing every hardware-keyboard
/// shortcut the editor handles. Renders `KeyboardShortcutReference` so the
/// list stays a single source of truth. Presented as a modal overlay.
struct KeyboardShortcutsHelpView: View {
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var panelWidth: CGFloat {
        horizontalSizeClass == .compact ? 340 : 460
    }

    var body: some View {
        ZStack {
            palette.overlayScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onDismiss)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                header
                Divider().background(palette.border)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(KeyboardShortcutReference.sections) { section in
                            sectionView(section)
                        }
                        if !editorInterfaceSettings.specialButtonKeyBindings.isEmpty {
                            customShortcutSection
                        }
                    }
                    .padding(16)
                }
                .background(palette.scrollSurface(replacingDark: Color.clear))
            }
            .frame(width: panelWidth)
            .frame(maxHeight: 520)
            .background(palette.panelBackground)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                    style: .continuous
                )
                .stroke(palette.popupBorder, lineWidth: 1)
            )
            .shadow(
                color: palette.badgeShadow,
                radius: TaptionDesignMetrics.popupShadowRadius,
                x: 0,
                y: TaptionDesignMetrics.popupShadowOffsetY
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.keyboard_shortcuts")
        }
    }

    private var customShortcutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc("shortcuts.section.custom", "Custom shortcuts").uppercased())
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .tracking(0.8)
                .foregroundStyle(palette.accentPrimaryStroke)

            ForEach(editorInterfaceSettings.specialButtonKeyBindings) { binding in
                HStack(alignment: .top, spacing: 12) {
                    HStack(spacing: 4) {
                        keyCap(binding.chord.displayString)
                    }
                    .frame(width: 124, alignment: .leading)

                    Text(
                        appUILocalization.text(
                            key: binding.action.localizationKey,
                            source: binding.action.fallbackLabel
                        )
                    )
                    .font(.system(
                        size: TaptionTypographyMetrics.bodyFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(palette.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var header: some View {
        HStack {
            Text("⌨️ \(loc(AppUIStrings.shortcutsHelpTitleKey, AppUIStrings.shortcutsHelpTitle))")
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(palette.primaryText)
            Spacer()
            Button(action: onDismiss) {
                Text(loc("help.close", AppUIStrings.helpCloseTitle))
                    .font(.system(size: TaptionControlMetrics.textButtonFontSize, weight: .semibold))
                    .foregroundStyle(palette.accentPrimaryStroke)
                    .padding(.horizontal, 12)
                    .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(palette.subtleControlFill)
                    .taptionSoftControlChrome(border: palette.border)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.keyboard_shortcuts.done")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func sectionView(_ section: KeyboardShortcutReference.Section) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(loc(section.localizationKey, section.fallbackTitle).uppercased())
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .tracking(0.8)
                .foregroundStyle(palette.accentPrimaryStroke)
            ForEach(section.entries) { entry in
                entryRow(entry)
            }
        }
    }

    private func entryRow(_ entry: KeyboardShortcutReference.Entry) -> some View {
        HStack(alignment: .top, spacing: 12) {
            HStack(spacing: 4) {
                ForEach(Array(entry.keys.enumerated()), id: \.offset) { _, key in
                    keyCap(key)
                }
            }
            .frame(width: 124, alignment: .leading)

            Text(loc(entry.localizationKey, entry.fallbackLabel))
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .regular
                ))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func keyCap(_ key: String) -> some View {
        Text(key)
            .font(.system(
                size: TaptionTypographyMetrics.timecodeFontSize,
                weight: .semibold,
                design: .monospaced
            ))
            .foregroundStyle(palette.primaryText)
            .padding(.horizontal, 7)
            .frame(minWidth: 26, minHeight: 26)
            .background(palette.subtleControlFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
    }

    private func loc(_ key: String, _ fallback: String) -> String {
        appUILocalization.text(key: key, source: fallback)
    }
}
