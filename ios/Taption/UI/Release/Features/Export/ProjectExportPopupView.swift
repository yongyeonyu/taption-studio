import SwiftUI

/// Project export uses the same palette, row treatment and action styling as
/// the rest of the editor popups. Tapping outside this view dismisses it.
struct ProjectExportPopupView: View {
    @Binding var includeVideo: Bool
    @Binding var targetIsMacbook: Bool
    let onExportTaption: () -> Void
    let onExportLuma: () -> Void
    let onExportFinalCut: () -> Void
    /// IPHNUX1107: dragging the iPhone sheet's grabber down closes it.
    var onDismiss: (() -> Void)? = nil

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var exportOptions: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            HStack(spacing: TaptionPopupMetrics.sectionSpacing) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: TaptionPopupMetrics.iconSlotWidth, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                Text(text(AppUIStrings.projectExportPopupTitle))
                    .taptionPopupTextStyle(
                        .title,
                        palette: editorInterfaceSettings.palette
                    )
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

            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                exportRow(
                    title: AppUIStrings.projectExportFinalCutTitle,
                    accessibilityIdentifier: "button.project_export.final_cut",
                    action: onExportFinalCut
                )

                Toggle(text(AppUIStrings.projectExportIncludeVideo), isOn: $includeVideo)
                    .toggleStyle(.taptionStandard)
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .accessibilityIdentifier("toggle.project_export.include_video")

                CompactPopupSegmentedControl(
                    items: [false, true],
                    selectedItem: targetIsMacbook,
                    title: { isMacBook in
                        text(isMacBook ? AppUIStrings.projectExportTargetMacBook : AppUIStrings.projectExportTargetIPad)
                    },
                    showsPremiumBadge: { _ in false },
                    accessibilityIdentifier: { isMacBook in
                        isMacBook ? "button.project_export.target.macbook" : "button.project_export.target.ipad"
                    },
                    // The FCPXML target has no effect when the video is excluded.
                    // Keep the previous selection for the next video export.
                    isEnabled: { _ in includeVideo },
                    onSelect: { targetIsMacbook = $0 }
                )
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("picker.project_export.target")
            }
            .padding(TaptionPopupMetrics.contentPadding)
            .taptionMainScreenPopupSectionChrome(palette: editorInterfaceSettings.palette)
        }
        .padding(TaptionPopupMetrics.contentPadding)
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            exportOptions.fixedSize(horizontal: false, vertical: true)
            ScrollView(.vertical) { exportOptions }
        }
        // IPHNUX1107: a full-width bottom sheet on iPhone.
        .frame(maxWidth: UIDevice.current.userInterfaceIdiom == .phone ? .infinity : TaptionPopupMetrics.standardCardWidth)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .taptionPhoneSheetPlacement(
            isActive: UIDevice.current.userInterfaceIdiom == .phone,
            palette: editorInterfaceSettings.palette,
            onDismiss: { onDismiss?() }
        )
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { onDismiss?() }
        .accessibilityIdentifier("popup.project_export")
    }

    private func exportRow(
        title: String,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: TaptionPopupMetrics.actionSpacing) {
            Text(text(title))
                .taptionPopupTextStyle(
                    .body,
                    palette: editorInterfaceSettings.palette
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: TaptionPopupMetrics.actionSpacing)
            Button(text(AppUIStrings.projectExportOutputButton), action: action)
                .buttonStyle(.plain)
                .taptionPopupTextStyle(
                    .primaryAction,
                    palette: editorInterfaceSettings.palette
                )
                .taptionButtonFamilyBox(.popupPrimary)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .taptionButtonFamilyHitTarget(.popupPrimary)
                .accessibilityLabel(text(title))
                .accessibilityIdentifier(accessibilityIdentifier)
        }
        .padding(TaptionPopupMetrics.contentPadding)
        .taptionMainScreenPopupSectionChrome(palette: editorInterfaceSettings.palette)
    }

    private func text(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
