import SwiftUI

/// Project export uses the same palette, row treatment and action styling as
/// the rest of the editor popups. Tapping outside this view dismisses it.
struct ProjectExportPopupView: View {
    @Binding var includeVideo: Bool
    @Binding var targetIsMacbook: Bool
    let onExportTaption: () -> Void
    let onExportLuma: () -> Void
    let onExportFinalCut: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                Text(text(AppUIStrings.projectExportPopupTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.screenTitleFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }

            exportRow(
                title: AppUIStrings.projectExportTaptionTitle,
                accessibilityIdentifier: "button.project_export.taption",
                action: onExportTaption
            )

            exportRow(
                title: AppUIStrings.projectExportLumaTitle,
                accessibilityIdentifier: "button.project_export.luma",
                action: onExportLuma
            )

            VStack(alignment: .leading, spacing: 12) {
                exportRow(
                    title: AppUIStrings.projectExportFinalCutTitle,
                    accessibilityIdentifier: "button.project_export.final_cut",
                    action: onExportFinalCut
                )

                Toggle(text(AppUIStrings.projectExportIncludeVideo), isOn: $includeVideo)
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .accessibilityIdentifier("toggle.project_export.include_video")

                Picker("", selection: $targetIsMacbook) {
                    Text(text(AppUIStrings.projectExportTargetIPad)).tag(false)
                    Text(text(AppUIStrings.projectExportTargetMacBook)).tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("picker.project_export.target")
            }
            .padding(14)
            .background(editorInterfaceSettings.palette.toolbarBackground)
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                    style: .continuous
                )
                .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
            )
        }
        .padding(24)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                style: .continuous
            )
                .fill(editorInterfaceSettings.palette.popupBackground)
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                style: .continuous
            )
                .stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1)
        )
        .shadow(
            color: editorInterfaceSettings.palette.badgeShadow,
            radius: TaptionDesignMetrics.popupShadowRadius,
            x: 0,
            y: TaptionDesignMetrics.popupShadowOffsetY
        )
        .accessibilityIdentifier("popup.project_export")
    }

    private func exportRow(
        title: String,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Text(text(title))
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer(minLength: 12)
            Button(text(AppUIStrings.projectExportOutputButton), action: action)
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .padding(.horizontal, 18)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .accessibilityIdentifier(accessibilityIdentifier)
        }
        .padding(14)
        .background(editorInterfaceSettings.palette.toolbarBackground)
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
            .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
        )
    }

    private func text(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
