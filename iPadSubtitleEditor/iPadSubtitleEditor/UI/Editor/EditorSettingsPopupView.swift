import Foundation
import SwiftUI

struct EditorSettingsPopupView: View {
    let settings: EditorInterfaceSettings
    let onChange: (EditorInterfaceSettings) -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette

        ZStack {
            chromeStyle.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 16) {
                header
                settingToggleRow(
                    title: AppUIStrings.settingsInvertTrackpadDirectionTitle,
                    detail: AppUIStrings.settingsInvertTrackpadDirectionDetail,
                    isOn: settings.invertsTrackpadDirection,
                    accessibilityID: "toggle.settings.invert_trackpad_direction"
                ) {
                    onChange(settings.toggledTrackpadDirection())
                }
                settingToggleRow(
                    title: AppUIStrings.settingsWhiteModeTitle,
                    detail: AppUIStrings.settingsWhiteModeDetail,
                    isOn: settings.whiteModeEnabled,
                    accessibilityID: "toggle.settings.white_mode"
                ) {
                    onChange(settings.toggledWhiteMode())
                }
                textSizeRow
                recordingQualityRow
                recordingFormatRow
                silenceRemovalRow
                footer
            }
            .padding(horizontalSizeClass == .compact ? 16 : 18)
            .frame(maxWidth: horizontalSizeClass == .compact ? 390 : 440)
            .background(chromeStyle.popupBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(chromeStyle.popupBorder, lineWidth: 1))
            .shadow(color: chromeStyle.badgeShadow, radius: 22, x: 0, y: 12)
            .padding(.horizontal, 16)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.settings")
    }

    private var header: some View {
        HStack {
            Text(AppUIStrings.settingsPanelTitle)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer()
        }
    }

    private var textSizeRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(AppUIStrings.settingsTextSizeTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Text(AppUIStrings.settingsTextSizeDetail)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: "button.settings.text_size.decrease",
                    isEnabled: settings.textSizeStep > EditorInterfaceSettings.minimumTextSizeStep
                ) {
                    onChange(settings.steppingTextSize(-1))
                }

                Text(textSizeDisplayValue)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 48, minHeight: 34)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    .accessibilityIdentifier("label.settings.text_size.value")

                sizeStepButton(
                    title: "+",
                    accessibilityID: "button.settings.text_size.increase",
                    isEnabled: settings.textSizeStep < EditorInterfaceSettings.maximumTextSizeStep
                ) {
                    onChange(settings.steppingTextSize(1))
                }

                Spacer(minLength: 6)
            }
        }
        .padding(12)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private func settingToggleRow(
        title: String,
        detail: String,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(detail)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 10)

                ZStack {
                    Capsule()
                        .fill(isOn ? Color.cyan.opacity(0.92) : editorInterfaceSettings.palette.subtleControlFill)
                        .frame(width: 48, height: 28)
                    Circle()
                        .fill(isOn ? Color.black.opacity(0.86) : editorInterfaceSettings.palette.primaryText)
                        .frame(width: 20, height: 20)
                        .offset(x: isOn ? 10 : -10)
                }
            }
            .padding(12)
            .background(editorInterfaceSettings.palette.panelBackgroundAlt)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityValue(isOn ? "on" : "off")
        .accessibilityIdentifier(accessibilityID)
    }

    private func sizeStepButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(width: 36, height: 34)
                .background(
                    isEnabled
                        ? editorInterfaceSettings.palette.subtleControlFill
                        : editorInterfaceSettings.palette.subtleControlFill.opacity(0.65)
                )
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border.opacity(isEnabled ? 1 : 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    private var footer: some View {
        Text(AppUIStrings.settingsFooterNote)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(editorInterfaceSettings.palette.faintText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var textSizeDisplayValue: String {
        if settings.textSizeStep == 0 {
            return "0"
        }
        return settings.textSizeStep > 0 ? "+\(settings.textSizeStep)" : "\(settings.textSizeStep)"
    }

    private var recordingQualityRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(AppUIStrings.settingsRecordingQualityTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Text(AppUIStrings.settingsRecordingQualityDetail)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            Picker(
                AppUIStrings.settingsRecordingQualityTitle,
                selection: Binding(
                    get: { settings.recordingQuality },
                    set: { onChange(settings.updatingRecordingQuality($0)) }
                )
            ) {
                Text(AppUIStrings.settingsRecordingQualityLowTitle)
                    .tag(EditorInterfaceSettings.RecordingQuality.low)
                Text(AppUIStrings.settingsRecordingQualityStandardTitle)
                    .tag(EditorInterfaceSettings.RecordingQuality.standard)
                Text(AppUIStrings.settingsRecordingQualityHighTitle)
                    .tag(EditorInterfaceSettings.RecordingQuality.high)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.recording_quality")
        }
        .padding(12)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var recordingFormatRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(AppUIStrings.settingsRecordingFormatTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Text(AppUIStrings.settingsRecordingFormatDetail)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            Picker(
                AppUIStrings.settingsRecordingFormatTitle,
                selection: Binding(
                    get: { settings.recordingFormat },
                    set: { onChange(settings.updatingRecordingFormat($0)) }
                )
            ) {
                Text(AppUIStrings.settingsRecordingFormatM4ATitle)
                    .tag(EditorInterfaceSettings.RecordingFormat.m4a)
                Text(AppUIStrings.settingsRecordingFormatWAVTitle)
                    .tag(EditorInterfaceSettings.RecordingFormat.wav)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.recording_format")
        }
        .padding(12)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var silenceRemovalRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(AppUIStrings.settingsSilenceRemovalThresholdTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Text(AppUIStrings.settingsSilenceRemovalThresholdDetail)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: "button.settings.silence_threshold.decrease",
                    isEnabled: settings.silenceRemovalThreshold > EditorInterfaceSettings.minimumSilenceRemovalThreshold
                ) {
                    onChange(settings.steppingSilenceRemovalThreshold(-0.1))
                }

                Text(silenceRemovalDisplayValue)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 76, minHeight: 34)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    .accessibilityIdentifier("label.settings.silence_threshold.value")

                sizeStepButton(
                    title: "+",
                    accessibilityID: "button.settings.silence_threshold.increase",
                    isEnabled: settings.silenceRemovalThreshold < EditorInterfaceSettings.maximumSilenceRemovalThreshold
                ) {
                    onChange(settings.steppingSilenceRemovalThreshold(0.1))
                }

                Spacer(minLength: 6)
            }
        }
        .padding(12)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var silenceRemovalDisplayValue: String {
        String(format: "%.1fs", settings.silenceRemovalThreshold)
    }
}
