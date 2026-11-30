import SwiftUI

extension EditorSettingsPopupView {
    /// Owner 2026-11-30 20:02: 자동 / Whisper / Deepgram, each with one line of
    /// explanation. The existing Speech rows above and below are untouched; this
    /// card is only inserted between them.
    @ViewBuilder
    var sttEngineSettingsRow: some View {
        let deepgramAvailable = STTEngineRelayConfiguration.isDeepgramAvailable
        settingCard {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                settingHeader(
                    title: uiText(AppUIStrings.sttEngineSettingsTitle),
                    detail: uiText(AppUIStrings.sttEngineSettingsDetail)
                )
                ForEach(
                    [
                        STTEngineOption(
                            value: .auto,
                            title: uiText(AppUIStrings.sttEngineOptionAutoTitle),
                            detail: uiText(AppUIStrings.sttEngineOptionAutoDetail),
                        ),
                        STTEngineOption(
                            value: .whisper,
                            title: uiText(AppUIStrings.sttEngineOptionWhisperTitle),
                            detail: uiText(AppUIStrings.sttEngineOptionWhisperDetail),
                        ),
                        STTEngineOption(
                            value: .deepgram,
                            title: uiText(AppUIStrings.sttEngineOptionDeepgramTitle),
                            detail: uiText(
                                deepgramAvailable
                                    ? AppUIStrings.sttEngineOptionDeepgramDetail
                                    : AppUIStrings.sttEngineOptionDeepgramUnavailableDetail
                            ),
                            // A pin to an engine this build cannot run is still
                            // selectable: starting it announces the route and
                            // runs the on-device engine instead of failing.
                        )
                    ]
                ) { option in
                    sttEngineOptionButton(
                        option,
                        isSelected: settings.speechRecognitionEngine == option.value
                    )
                }
            }
        }
    }

    private func sttEngineOptionButton(
        _ option: STTEngineOption,
        isSelected: Bool
    ) -> some View {
        Button {
            guard settings.speechRecognitionEngine != option.value else { return }
            onChange(
                settings.updatingSpeechRecognitionEngine(option.value)
            )
        } label: {
            HStack(alignment: .top, spacing: TaptionPopupMetrics.rowSpacing) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(
                        isSelected
                            ? editorInterfaceSettings.palette.menuSelectionAccent
                            : editorInterfaceSettings.palette.secondaryText
                    )
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title)
                        .font(.system(
                            size: TaptionTypographyMetrics.buttonFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(option.detail)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(option.title + ". " + option.detail))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier(
            "button.settings.speech_recognition_engine.\(option.value.rawValue)"
        )
    }
}

/// The three engine options; a nested value type so the row body stays one
/// expression for the Settings popup's generic metadata budget.
private struct STTEngineOption: Identifiable {
    let value: EditorInterfaceSettings.SpeechRecognitionEngine
    let title: String
    let detail: String

    var id: String { value.rawValue }
}
