import SwiftUI

/// "프로젝트 내보내기" popup (owner 2026-07-21): both third-party exports in one
/// sheet. Luma and Final Cut each have their own "출력" button; Final Cut adds
/// 영상 제외 (default ON) + 맥북/아이패드 (default 아이패드).
struct ProjectExportPopupView: View {
    @Binding var excludeVideo: Bool
    @Binding var targetIsMacbook: Bool
    let onExportLuma: () -> Void
    let onExportFinalCut: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(AppUIStrings.projectExportPopupTitle)
                .font(.system(size: 18, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .center)

            // LumaFusion
            HStack {
                Text(AppUIStrings.projectExportLumaTitle)
                    .font(.system(size: 15))
                Spacer(minLength: 12)
                Button(AppUIStrings.projectExportOutputButton, action: onExportLuma)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("button.project_export.luma")
            }

            Divider()

            // Final Cut Pro (+ options)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(AppUIStrings.projectExportFinalCutTitle)
                        .font(.system(size: 15))
                    Spacer(minLength: 12)
                    Button(AppUIStrings.projectExportOutputButton, action: onExportFinalCut)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("button.project_export.final_cut")
                }

                Toggle(AppUIStrings.projectExportExcludeVideo, isOn: $excludeVideo)
                    .accessibilityIdentifier("toggle.project_export.exclude_video")

                if !excludeVideo {
                    Picker("", selection: $targetIsMacbook) {
                        Text(AppUIStrings.projectExportTargetIPad).tag(false)
                        Text(AppUIStrings.projectExportTargetMacBook).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("picker.project_export.target")
                }
            }

            Button(AppUIStrings.projectMenuCancel, action: onCancel)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 4)
                .accessibilityIdentifier("button.project_export.cancel")
        }
        .padding(24)
        .frame(maxWidth: 440)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(.secondarySystemBackground))
        )
        .accessibilityIdentifier("popup.project_export")
    }
}
