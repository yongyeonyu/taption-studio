import SwiftUI
import TaptionSpeechPolicy
import Foundation

struct VoiceInputSpeechPanelView: View {
    enum LayoutStyle {
        case full
        case touchWidgetCompact
    }

    let session: VoiceSegmentSpeechInputSessionState
    let onConfirm: () -> Void
    var layoutStyle: LayoutStyle = .full
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var helperText: String {
        if let failure = session.failure {
            return AppUIStrings.voiceInputSpeechFailureDetail(failure)
        }

        switch session.phase {
        case .ready:
            return AppUIStrings.voiceInputSpeechReadyDetail
        case .requestingPermissions:
            return AppUIStrings.voiceInputSpeechRequestingPermissionsDetail
        case .listening:
            return AppUIStrings.voiceInputSpeechListeningDetail
        case .finalizing:
            return AppUIStrings.voiceInputSpeechFinalizingDetail
        case .review:
            return AppUIStrings.voiceInputSpeechReviewDetail
        case .failed:
            return AppUIStrings.voiceInputSpeechUnavailableMessage
        }
    }

    private var transcriptText: String {
        if !session.transcript.isEmpty {
            return session.transcript
        }
        if session.phase == .failed {
            return uiText(session.placeholderText)
        }
        return uiText(AppUIStrings.voiceInputSpeechTranscriptPlaceholder)
    }

    private var currentSubtitleText: String {
        let trimmed = session.currentSubtitleText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? " " : session.currentSubtitleText
    }

    private var transcriptForegroundColor: Color {
        session.transcript.isEmpty
            ? editorInterfaceSettings.palette.chromeInk(0.62)
            : editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
    }

    private var shouldShowConfirmButton: Bool {
        session.phase == .review
    }

    private var confirmEnabled: Bool {
        session.phase == .review
            && !session.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var showsRecordingWaveform: Bool {
        switch session.phase {
        case .requestingPermissions, .listening, .finalizing:
            return true
        case .ready, .review, .failed:
            return false
        }
    }

    var body: some View {
        Group {
            switch layoutStyle {
            case .full:
                fullPanelBody
            case .touchWidgetCompact:
                compactTouchWidgetBody
            }
        }
    }

    /// R8 — mic-icon tint for the sustained input-quality warning: clipping is
    /// red, low volume amber, healthy input keeps the active theme accent.
    private var recordingQualityWarningColor: Color? {
        switch session.recordingQuality {
        case .ok: return nil
        case .lowVolume: return editorInterfaceSettings.palette.accentWarning
        case .clipping: return editorInterfaceSettings.palette.destructiveAccent
        }
    }

    private var fullPanelBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.and.mic")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(
                        recordingQualityWarningColor
                            ?? editorInterfaceSettings.palette.accentPrimary.opacity(0.95)
                    )
                    .frame(width: 30, height: 30)
                    .overlay(alignment: .topTrailing) {
                        if let warningColor = recordingQualityWarningColor {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(
                                    size: TaptionTypographyMetrics.compactPreviewFontSize,
                                    weight: .bold
                                ))
                                .foregroundStyle(warningColor)
                                .accessibilityIdentifier("label.voice_input.recording_quality_warning")
                        }
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.screenTitleFontSize,
                            weight: .bold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(uiText(helperText))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .medium
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.70))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputSpeechSegmentTitle),
                    value: session.segmentRangeText,
                    identifier: "label.voice_input.segment"
                )
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputSpeechDurationTitle),
                    value: session.durationText,
                    identifier: "label.voice_input.speech_duration"
                )
            }
            .padding(12)
            .taptionMainScreenPopupSectionChrome(palette: editorInterfaceSettings.palette)

            VStack(alignment: .leading, spacing: 6) {
                Text(uiText(AppUIStrings.voiceInputSpeechTranscriptTitle))
                    .font(TaptionTypographyMetrics.timecodeFont(
                        size: TaptionTypographyMetrics.compactPreviewFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))

                Text(transcriptText)
                    .font(.system(
                        size: EditorTextScaleMetrics.voiceInputTranscriptFontSize(for: editorInterfaceSettings),
                        weight: .medium
                    ))
                    .foregroundStyle(transcriptForegroundColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 58, alignment: .topLeading)
                    .accessibilityIdentifier("label.voice_input.transcript")

                Rectangle()
                    .fill(editorInterfaceSettings.palette.chromeWash(0.10))
                    .frame(height: 1)
                    .padding(.vertical, TaptionDesignMetrics.hairlineSpacing)

                Text(uiText(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle))
                    .font(TaptionTypographyMetrics.timecodeFont(
                        size: TaptionTypographyMetrics.compactPreviewFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.56))

                Text(currentSubtitleText)
                    .font(.system(
                        size: max(11, EditorTextScaleMetrics.voiceInputTranscriptFontSize(for: editorInterfaceSettings) - 1),
                        weight: .medium
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineLimit(3)
                    .accessibilityIdentifier("label.voice_input.current_subtitle")
            }
            .padding(12)
            .taptionMainScreenPopupSectionChrome(palette: editorInterfaceSettings.palette)

            if showsRecordingWaveform {
                VoiceInputRecordingWaveformView(
                    levels: session.microphoneWaveformLevels,
                    recordingStartedUptime: session.recordingStartedUptime,
                    compact: false
                )
                .frame(height: 48)
            }

            HStack(spacing: 10) {
                Spacer(minLength: 0)
                if shouldShowConfirmButton {
                    PrimaryEditorFooterActionButton(
                        title: uiText(AppUIStrings.voiceInputSpeechOKTitle),
                        isEnabled: confirmEnabled,
                        action: onConfirm
                    )
                    .taptionDisabledAppearance(!confirmEnabled)
                    .accessibilityIdentifier("button.voice_input.confirm_speech")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
        .accessibilityValue(session.phase.rawValue)
        .accessibilityIdentifier("panel.voice_input_speech")
    }

    private var compactTouchWidgetBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "waveform.and.mic")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(
                        recordingQualityWarningColor
                            ?? editorInterfaceSettings.palette.accentPrimary.opacity(0.95)
                    )
                    .frame(width: 18, height: 18)

                VStack(alignment: .leading, spacing: 1) {
                    Text(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        .lineLimit(1)

                    Text(uiText(helperText))
                        .font(.system(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .regular))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 4) {
                compactVoiceInfoPill(
                    title: uiText(AppUIStrings.voiceInputSpeechSegmentTitle),
                    value: session.segmentRangeText
                )
                compactVoiceInfoPill(
                    title: uiText(AppUIStrings.voiceInputSpeechDurationTitle),
                    value: session.durationText
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(AppUIStrings.voiceInputSpeechTranscriptTitle))
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                Text(transcriptText)
                    .font(.system(
                        size: max(
                            TaptionTypographyMetrics.compactPreviewFontSize,
                            EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: editorInterfaceSettings)
                        ),
                        weight: .medium
                    ))
                    .foregroundStyle(transcriptForegroundColor)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityIdentifier("label.voice_input.transcript")

                Text(uiText(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle))
                    .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.54))
                    .lineLimit(1)

                Text(currentSubtitleText)
                    .font(.system(
                        size: max(
                            TaptionTypographyMetrics.compactPreviewFontSize,
                            EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: editorInterfaceSettings) - 1
                        ),
                        weight: .medium
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.82))
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("label.voice_input.current_subtitle")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Spacer(minLength: 0)

            if showsRecordingWaveform {
                VoiceInputRecordingWaveformView(
                    levels: session.microphoneWaveformLevels,
                    recordingStartedUptime: session.recordingStartedUptime,
                    compact: true
                )
                .frame(height: 32)
            }

            if shouldShowConfirmButton {
                HStack(spacing: 6) {
                    Button(uiText(AppUIStrings.voiceInputSpeechOKTitle), action: onConfirm)
                        .buttonStyle(.plain)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .taptionDisabledAppearance(!confirmEnabled)
                        .disabled(!confirmEnabled)
                        .taptionButtonFamilyLayoutNeutralHitTarget(
                            .touchWidgetAction,
                            visibleHeight: 28
                        )
                        .accessibilityIdentifier("button.voice_input.confirm_speech")
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
        .accessibilityValue(session.phase.rawValue)
        .accessibilityIdentifier("panel.voice_input_speech")
    }

    private func voiceInfoRow(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(TaptionTypographyMetrics.timecodeFont(
                    size: TaptionTypographyMetrics.compactPreviewFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(TaptionTypographyMetrics.timecodeFont(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func compactVoiceInfoPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.74))
                .lineLimit(1)
            Text(value)
                .font(TaptionTypographyMetrics.timecodeFont(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
        .padding(.vertical, 5)
        .background(editorInterfaceSettings.palette.chromeWash(0.045))
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

private struct VoiceInputRecordingWaveformView: View {
    let levels: [Float]
    let recordingStartedUptime: TimeInterval?
    let compact: Bool
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var displayedLevels: [Float] {
        let source = levels.isEmpty ? VoiceInputMicrophoneWaveformPolicy.placeholderLevels : levels
        return Array(source.suffix(compact ? 24 : VoiceInputMicrophoneWaveformPolicy.sampleLimit))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            GeometryReader { proxy in
                let levels = displayedLevels
                let barCount = max(1, levels.count)
                let spacing: CGFloat = compact ? 2 : 3
                let topInset: CGFloat = compact ? 12 : 16
                let availableHeight = max(1, proxy.size.height - topInset - 4)
                let barWidth = max(
                    compact ? 2 : 3,
                    (proxy.size.width - CGFloat(max(0, barCount - 1)) * spacing) / CGFloat(barCount)
                )

                ZStack(alignment: .topLeading) {
                    editorInterfaceSettings.palette.chromeWash(0.045)

                    HStack(alignment: .center, spacing: spacing) {
                        ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                            let amplitude = max(0.05, CGFloat(VoiceInputMicrophoneWaveformPolicy.clampedLevel(level)))
                            Rectangle()
                                .fill(editorInterfaceSettings.palette.accentPrimary.opacity(0.84))
                                .frame(width: barWidth, height: max(2, availableHeight * amplitude))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: availableHeight, alignment: .center)
                    .padding(.top, topInset)

                    Text(VoiceInputMicrophoneWaveformPolicy.elapsedText(
                        startedUptime: recordingStartedUptime,
                        currentUptime: ProcessInfo.processInfo.systemUptime
                    ))
                    .font(TaptionTypographyMetrics.timecodeFont(
                        size: compact
                            ? TaptionTypographyMetrics.compactPreviewFontSize
                            : TaptionTypographyMetrics.timecodeFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentAlert)
                    .padding(.leading, compact ? 4 : 6)
                    .padding(.top, compact ? 2 : 4)
                    .accessibilityIdentifier("label.voice_input.recording_timer")
                }
            }
        }
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.24), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            appUILocalization.text("Microphone waveform")
        )
        .accessibilityIdentifier("view.voice_input.microphone_waveform")
    }
}
