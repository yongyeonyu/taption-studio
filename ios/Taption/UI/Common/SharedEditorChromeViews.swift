import SwiftUI

struct KeyboardEditBarView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    var body: some View {
        HStack(spacing: 10) {
            Button(action: {}) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.82))
                    .frame(width: 38, height: 38)
                    .background(editorInterfaceSettings.palette.chromeWash(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.keyboardEditSettingsTitle))
            .accessibilityIdentifier("button.keyboard_edit.settings")

            HStack {
                Text(appUILocalization.text(AppUIStrings.keyboardEditPlaceholder))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.44))
                    .lineLimit(1)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(editorInterfaceSettings.palette.chromeWash(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(editorInterfaceSettings.palette.chromeInk(0.12), lineWidth: 1))
            .accessibilityIdentifier("label.keyboard_edit_prompt")

            Button(action: {}) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.86))
                    .frame(width: 38, height: 38)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(appUILocalization.text(AppUIStrings.keyboardEditApplyTitle))
            .accessibilityIdentifier("button.keyboard_edit.apply")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(editorInterfaceSettings.palette.toolbarBackground.opacity(0.98))
        .overlay(alignment: .top) {
            DividerLine()
        }
        .overlay(alignment: .topLeading) {
            KeyboardAccessibilitySentinel(
                label: AppUIStrings.keyboardEditBarTitle,
                identifier: "bar.keyboard_edit"
            )
        }
    }
}

struct BorderPanel<Content: View>: View {
    let title: String
    var showsTitle = true
    var drawsBorder = true
    @ViewBuilder var content: Content
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        VStack(spacing: 0) {
            if showsTitle {
                HStack {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(chromeStyle.primaryText)
                    Spacer()
                }
                .padding(.horizontal, TaptionDesignMetrics.relaxedSpacing)
                .padding(.vertical, TaptionDesignMetrics.snugSpacing)
                .background(chromeStyle.panelBackground)

                DividerLine()
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(chromeStyle.panelBackground)
        }
        .overlay(
            Group {
                if drawsBorder {
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                        style: .continuous
                    )
                    .stroke(chromeStyle.cardBorder, lineWidth: 1)
                }
            }
        )
    }
}

struct OutlineButton: View {
    let title: String
    var isEnabled = true
    var isCompact = false
    // Owner B8 (07-18): when true the outlined box stretches to the height its
    // parent allocates (its width stays intrinsic). The subtitle-row Del column
    // uses this so a multiline row's Del follows the taller row height while its
    // one-line width is unchanged. Default false keeps every other call site
    // content-sized.
    var fillsAvailableHeight = false
    var accessibilityID: String = ""
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        Button(action: action) {
            Text(title)
                .font(.system(size: isCompact ? 12 : 14, weight: .semibold))
                .foregroundStyle(isEnabled ? chromeStyle.primaryText : chromeStyle.mutedText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, isCompact ? 9 : 14)
                .padding(.vertical, isCompact ? 8 : 10)
                .frame(maxHeight: fillsAvailableHeight ? .infinity : nil)
                .background(chromeStyle.subtleControlFill)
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
                    .stroke(
                        chromeStyle.cardBorder.opacity(isEnabled ? 1 : 0.6),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }
}

struct DividerLine: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Rectangle()
            .fill(editorInterfaceSettings.palette.divider)
            .frame(height: 1)
    }
}
