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
        horizontalSizeClass == .compact ? 340 : 620
    }

    var body: some View {
        GeometryReader { proxy in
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
                            Text(loc("shortcuts.guide.introduction", ""))
                                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                                .foregroundStyle(palette.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("label.keyboard_shortcuts.introduction")

                            ForEach(KeyboardShortcutReference.sections) { section in
                                sectionView(section)
                            }
                            customShortcutSection
                        }
                        .padding(16)
                    }
                    .background(palette.scrollSurface(replacingDark: Color.clear))
                    .accessibilityIdentifier("scroll.keyboard_shortcuts")
                }
                .frame(width: min(panelWidth, max(0, proxy.size.width - 24)))
                .frame(height: min(680, max(0, proxy.size.height - 24)))
                .taptionMainScreenPopupChrome(palette: palette)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
                .accessibilityIdentifier("popup.keyboard_shortcuts")
                .accessibilityAction(.escape) { onDismiss() }
            }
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
                .accessibilityAddTraits(.isHeader)

            Text(loc("shortcuts.guide.custom", ""))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            if editorInterfaceSettings.specialButtonKeyBindings.isEmpty {
                Text(loc("shortcuts.guide.custom.empty", ""))
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                    .foregroundStyle(palette.secondaryText)
                    .accessibilityIdentifier("label.keyboard_shortcuts.custom.empty")
            }

            ForEach(editorInterfaceSettings.specialButtonKeyBindings) { binding in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        keyCap(binding.chord.displayString)
                    }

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
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.keyboard_shortcuts.custom")
    }

    private var header: some View {
        HStack {
            Text("⌨️ \(loc(AppUIStrings.shortcutsHelpTitleKey, AppUIStrings.shortcutsHelpTitle))")
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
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
                .accessibilityAddTraits(.isHeader)
            ForEach(section.entries) { entry in
                entryRow(entry)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.keyboard_shortcuts.\(section.id)")
    }

    private func entryRow(_ entry: KeyboardShortcutReference.Entry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(Array(entry.keys.enumerated()), id: \.offset) { _, key in
                    keyCap(key)
                }
            }

            Text(loc(entry.localizationKey, entry.fallbackLabel))
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(loc(entry.descriptionLocalizationKey, ""))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TaptionDesignMetrics.standardPadding)
        .background(palette.subtleControlFill)
        .taptionSoftControlChrome(border: palette.border)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("row.keyboard_shortcuts.\(entry.id)")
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
