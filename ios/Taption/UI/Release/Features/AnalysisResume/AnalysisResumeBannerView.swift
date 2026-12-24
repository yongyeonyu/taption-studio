import SwiftUI
import TaptionThemeKit

/// Shown only after a cold relaunch when an interrupted analysis checkpoint is
/// found on disk (`BGRESM1224`, `A1`). In-process background interruptions
/// auto-resume on foreground return without requiring a tap.
struct AnalysisResumeBannerView: View {
    @ObservedObject var coordinator: AnalysisResumeCoordinator
    let onResume: (AnalysisResumeCheckpoint) -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        if let checkpoint = coordinator.pendingRecoveryCheckpoint {
            let palette = editorInterfaceSettings.palette
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                Image(systemName: "arrow.counterclockwise.circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentPrimaryStroke)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(appUILocalization.text(AppUIStrings.analysisResumeBannerTitle))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                    Text(appUILocalization.text(AppUIStrings.analysisResumeBannerDetail))
                        .font(.system(size: 11))
                        .foregroundStyle(palette.mutedText)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                Button {
                    onDismiss()
                } label: {
                    Text(appUILocalization.text(AppUIStrings.analysisResumeBannerDismiss))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.mutedText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.analysis_resume.dismiss")

                Button {
                    onResume(checkpoint)
                } label: {
                    Text(appUILocalization.text(AppUIStrings.analysisResumeBannerConfirm))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(palette.accentPrimaryStroke.opacity(0.24))
                        )
                        .overlay(
                            Capsule().stroke(palette.accentPrimaryStroke, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.analysis_resume.confirm")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(palette.panelBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(palette.border, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
            .frame(maxWidth: 560)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("banner.analysis_resume")
        }
    }
}
