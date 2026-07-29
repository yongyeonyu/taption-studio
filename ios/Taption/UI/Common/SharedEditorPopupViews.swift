import SwiftUI


struct SubtitleImportRepairPopupView: View {
    let prompt: SubtitleImportRepairPromptState
    let onConfirm: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleImportRepairTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(importRepairDetailText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer(minLength: 0)
                Button(uiText(AppUIStrings.subtitleImportRepairOKTitle), action: onConfirm)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .accessibilityIdentifier("button.subtitle_import_repair.ok")
            }
        }
        .padding(18)
        .frame(maxWidth: 430)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleImportRepairTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_import_repair")
    }

    private var importRepairDetailText: String {
        appUILocalization.text(
            AppUIStrings.subtitleImportRepairDetailTemplate,
            replacements: ["{count}": "\(prompt.overlappingSegmentCount)"]
        )
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct SubtitleSpeakerSavePopupView: View {
    let prompt: SubtitleSpeakerSavePromptState
    let onSavePlain: () -> Void
    let onSaveSpeakerColors: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptDetail))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Text(uiText(AppUIStrings.subtitleSaveCurrentFileTitle))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                    .frame(width: 90, alignment: .leading)

                Text(prompt.targetFilename)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(12)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Button(uiText(AppUIStrings.subtitleSpeakerSavePromptCancelTitle), action: onCancel)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.22), lineWidth: 1))
                    .accessibilityIdentifier("button.subtitle_speaker_save.cancel")

                Spacer(minLength: 0)

                speakerSaveOptionButton(
                    title: uiText(AppUIStrings.subtitleSpeakerSavePromptPlainTitle),
                    isSelected: prompt.suggestedMode == .plain,
                    accessibilityIdentifier: "button.subtitle_speaker_save.plain",
                    action: onSavePlain
                )

                speakerSaveOptionButton(
                    title: uiText(AppUIStrings.subtitleSpeakerSavePromptSpeakerColorsTitle),
                    isSelected: prompt.suggestedMode == .speakerColorTags,
                    accessibilityIdentifier: "button.subtitle_speaker_save.speaker_colors",
                    action: onSaveSpeakerColors
                )
            }

            Text(
                appUILocalization.text(
                    AppUIStrings.subtitleSpeakerSavePromptRecommendedTitle
                ) + ": " + uiText(
                    prompt.suggestedMode == .speakerColorTags
                        ? AppUIStrings.subtitleSpeakerSavePromptSpeakerColorsTitle
                        : AppUIStrings.subtitleSpeakerSavePromptPlainTitle
                )
            )
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.54))
        }
        .padding(18)
        .frame(maxWidth: 450)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleSpeakerSavePromptTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_speaker_save")
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    @ViewBuilder
    private func speakerSaveOptionButton(
        title: String,
        isSelected: Bool,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) -> some View {
        let foregroundColor: Color = isSelected
            ? editorInterfaceSettings.palette.accentOnPrimary
            : editorInterfaceSettings.palette.chromeInk(0.88)
        let backgroundColor: Color = isSelected
            ? editorInterfaceSettings.palette.accentPrimaryStrongFill
            : editorInterfaceSettings.palette.chromeWash(0.045)
        let borderWidth: CGFloat = isSelected ? 0 : 1

        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(foregroundColor)
            .frame(height: 40)
            .padding(.horizontal, 16)
            .background(backgroundColor)
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.18), lineWidth: borderWidth))
            .accessibilityIdentifier(accessibilityIdentifier)
    }
}

struct KeyboardAccessibilitySentinel: View {
    let label: String
    let identifier: String

    var body: some View {
        Text(label)
            .font(.system(size: 1, weight: .regular))
            .foregroundStyle(Color.white.opacity(0.01))
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier)
    }
}

struct AV1TranscodingPromptPopupView: View {
    let codecName: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "video.badge.plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(appUILocalization.text("\(codecName) Video Detected"))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(appUILocalization.text("This video is encoded in \(codecName). To open it in Taption, it will be transcoded to H.265 (HEVC) while preserving its resolution, duration, and audio."))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Spacer(minLength: 0)

                Button(appUILocalization.text("Cancel"), action: onCancel)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.22), lineWidth: 1))
                    .accessibilityIdentifier("button.av1_transcode.cancel")

                Button(appUILocalization.text("Transcode"), action: onConfirm)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .accessibilityIdentifier("button.av1_transcode.confirm")
            }
        }
        .padding(18)
        .frame(maxWidth: 450)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(appUILocalization.text("AV1 Video Transcode Prompt"))
        .accessibilityIdentifier("popup.av1_transcode")
    }
}
