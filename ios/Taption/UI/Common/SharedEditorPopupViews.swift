import SwiftUI

struct ExportAdGatePlaceholderView: View {
    let presentation: ExportAdGatePresentation
    let onSave: () -> Void
    let onSaveAs: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(Color.cyan.opacity(0.95))
                        .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(uiText(AppUIStrings.exportAdGateTitle))
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text(uiText(AppUIStrings.exportAdGateDetail))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)
                }

                VStack(alignment: .leading, spacing: 8) {
                    gateInfoRow(
                        uiText(AppUIStrings.exportAdGateChangedSubtitleCountTitle),
                        value: "\(presentation.changedSubtitleCount)"
                    )
                    gateInfoRow(
                        uiText(AppUIStrings.exportAdGateTextChangeCountTitle),
                        value: "\(presentation.textChangeCount)"
                    )
                    gateInfoRow(
                        uiText(AppUIStrings.exportAdGateTimingChangeCountTitle),
                        value: "\(presentation.timingChangeCount)"
                    )
                    gateInfoRow(uiText(AppUIStrings.exportAdGateCurrentFileTitle), value: presentation.currentFilename)
                    gateInfoRow(uiText(AppUIStrings.exportAdGateSaveAsFileTitle), value: presentation.saveAsFilename)
                }
                .padding(12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

                HStack(spacing: 10) {
                    Spacer(minLength: 0)

                    Button(uiText(AppUIStrings.exportAdGateSaveAsTitle), action: onSaveAs)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .overlay(Rectangle().stroke(Color.cyan.opacity(0.54), lineWidth: 1))
                        .accessibilityIdentifier("button.ad.export_gate.save_as")

                    Button(uiText(AppUIStrings.exportAdGateSaveTitle), action: onSave)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 40)
                        .padding(.horizontal, 24)
                        .background(Color.cyan.opacity(0.95))
                        .accessibilityIdentifier("button.ad.export_gate.save")
                }
            }
            .padding(18)
            .frame(maxWidth: 430)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
            .padding(.horizontal, 22)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.exportAdGateTitle))
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.export_gate")
    }

    private func gateInfoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 104, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct TimedExportAdGateView: View {
    let presentation: ExportAdGatePresentation
    let onContinue: () -> Void
    let onCancel: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(Color.cyan.opacity(0.95))
                        .frame(width: 34, height: 34)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(uiText(AppUIStrings.subtitleVideoExportAdGateTitle))
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(Color.white)
                        Text(uiText(AppUIStrings.subtitleVideoExportAdGateDetail))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.68))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)
                }

                VStack(alignment: .leading, spacing: 8) {
                    gateInfoRow(uiText(AppUIStrings.subtitleVideoExportAdGateFormatTitle), value: presentation.format.rawValue)
                    gateInfoRow(
                        uiText(AppUIStrings.subtitleVideoExportAdGateDurationTitle),
                        value: "\(presentation.requiredWatchSeconds ?? 0)s"
                    )
                    gateInfoRow(uiText(AppUIStrings.subtitleVideoExportAdGateOutputTitle), value: presentation.saveAsFilename)
                }
                .padding(12)
                .background(Color.white.opacity(0.045))
                .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

                HStack(spacing: 10) {
                    Spacer(minLength: 0)

                    Button(uiText(AppUIStrings.subtitleVideoExportAdGateCancelTitle), action: onCancel)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.9))
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .overlay(Rectangle().stroke(Color.cyan.opacity(0.54), lineWidth: 1))
                        .accessibilityIdentifier("button.ad.subtitle_video.cancel")

                    Button(uiText(AppUIStrings.subtitleVideoExportAdGateContinueTitle), action: onContinue)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(height: 40)
                        .padding(.horizontal, 24)
                        .background(Color.cyan.opacity(0.95))
                        .accessibilityIdentifier("button.ad.subtitle_video.continue")
                }
            }
            .padding(18)
            .frame(maxWidth: 430)
            .background(Color(red: 0.035, green: 0.038, blue: 0.042))
            .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
            .padding(.horizontal, 22)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleVideoExportAdGateTitle))
        .accessibilityValue(presentation.accessibilityValue)
        .accessibilityIdentifier("panel.ad.subtitle_video_export_gate")
    }

    private func gateInfoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 104, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(2)
                .minimumScaleFactor(0.78)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct SubtitleImportRepairPopupView: View {
    let prompt: SubtitleImportRepairPromptState
    let onConfirm: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleImportRepairTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(importRepairDetailText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack {
                Spacer(minLength: 0)
                Button(uiText(AppUIStrings.subtitleImportRepairOKTitle), action: onConfirm)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(Color.cyan.opacity(0.95))
                    .accessibilityIdentifier("button.subtitle_import_repair.ok")
            }
        }
        .padding(18)
        .frame(maxWidth: 430)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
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

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(uiText(AppUIStrings.subtitleSpeakerSavePromptDetail))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Text(uiText(AppUIStrings.exportAdGateCurrentFileTitle))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.78))
                    .frame(width: 90, alignment: .leading)

                Text(prompt.targetFilename)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Button(uiText(AppUIStrings.subtitleSpeakerSavePromptCancelTitle), action: onCancel)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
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
            .foregroundStyle(Color.white.opacity(0.54))
        }
        .padding(18)
        .frame(maxWidth: 450)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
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
        let foregroundColor: Color = isSelected ? .black : Color.white.opacity(0.88)
        let backgroundColor: Color = isSelected ? Color.cyan.opacity(0.95) : Color.white.opacity(0.045)
        let borderWidth: CGFloat = isSelected ? 0 : 1

        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(foregroundColor)
            .frame(height: 40)
            .padding(.horizontal, 16)
            .background(backgroundColor)
            .overlay(Rectangle().stroke(Color.white.opacity(0.18), lineWidth: borderWidth))
            .accessibilityIdentifier(accessibilityIdentifier)
    }
}

struct SubtitleAutosaveRecoveryPopupView: View {
    let prompt: SubtitleAutosaveRecoveryPromptState
    let onRestore: () -> Void
    let onLater: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(uiText(AppUIStrings.subtitleAutosaveRecoveryTitle))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text(autosaveDetailText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoverySourceTitle),
                    value: prompt.sourceDisplayName
                )
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoverySavedTitle),
                    value: prompt.savedAtDisplayText
                )
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoverySubtitleCountTitle),
                    value: "\(prompt.subtitleCount)"
                )
                autosaveInfoRow(
                    uiText(AppUIStrings.subtitleAutosaveRecoveryChangedCountTitle),
                    value: "\(prompt.changedSegmentCount)"
                )
            }
            .padding(12)
            .background(Color.white.opacity(0.045))
            .overlay(Rectangle().stroke(Color.white.opacity(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Spacer(minLength: 0)

                Button(uiText(AppUIStrings.subtitleAutosaveRecoveryLaterTitle), action: onLater)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .accessibilityIdentifier("button.subtitle_autosave_recovery.later")

                Button(uiText(AppUIStrings.subtitleAutosaveRecoveryRestoreTitle), action: onRestore)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(Color.cyan.opacity(0.95))
                    .accessibilityIdentifier("button.subtitle_autosave_recovery.restore")
            }
        }
        .padding(18)
        .frame(maxWidth: 430)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.subtitleAutosaveRecoveryTitle))
        .accessibilityValue(prompt.accessibilityValue)
        .accessibilityIdentifier("popup.subtitle_autosave_recovery")
    }

    private var autosaveDetailText: String {
        appUILocalization.text(
            AppUIStrings.subtitleAutosaveRecoveryDetailTemplate,
            replacements: [
                "{sourceDisplayName}": prompt.sourceDisplayName,
                "{savedAt}": prompt.savedAtDisplayText
            ]
        )
    }

    private func autosaveInfoRow(_ title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color.cyan.opacity(0.78))
                .frame(width: 74, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(Color.white.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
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
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "video.badge.plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.cyan.opacity(0.95))
                    .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text("AV1 Video Detected")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Color.white)
                    Text("This video is encoded in AV1. To open it in Taption, it will be transcoded to H.265 (HEVC) with the same resolution and frame rate, using the highest available HEVC quality preset.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Spacer(minLength: 0)

                Button("Cancel", action: onCancel)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.88))
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .overlay(Rectangle().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .accessibilityIdentifier("button.av1_transcode.cancel")

                Button("Transcode", action: onConfirm)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.black)
                    .frame(height: 40)
                    .padding(.horizontal, 24)
                    .background(Color.cyan.opacity(0.95))
                    .accessibilityIdentifier("button.av1_transcode.confirm")
            }
        }
        .padding(18)
        .frame(maxWidth: 450)
        .background(Color(red: 0.035, green: 0.038, blue: 0.042))
        .overlay(Rectangle().stroke(Color.cyan.opacity(0.74), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 30, x: 0, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("AV1 Video Transcode Prompt")
        .accessibilityIdentifier("popup.av1_transcode")
    }
}
