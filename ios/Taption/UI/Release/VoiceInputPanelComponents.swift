import SwiftUI
import Foundation

struct VoiceInputBoundaryPanelView: View {
    let draft: VoiceInputBoundaryDraftState
    let menuState: VoiceInputMenuState
    let onOpenVideo: () -> Void
    let onMarkStart: () -> Void
    let onStartLiveVAD: () -> Void
    let onStartScriptAuthoring: () -> Void
    let onCreateSegment: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var helperText: String {
        menuState.helperText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.badge.mic")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceSegmentPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(uiText(helperText))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.70))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(menuState.routes) { route in
                    voiceRouteRow(route)
                }
            }
            .padding(12)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))

            if menuState.isVideoReady {
                VStack(alignment: .leading, spacing: 7) {
                    voiceInfoRow(
                        title: uiText(AppUIStrings.voiceSegmentCurrentTitle),
                        value: draft.currentPositionText,
                        identifier: "label.voice_input.current"
                    )
                    if let startPositionText = draft.startPositionText {
                        voiceInfoRow(
                            title: uiText(AppUIStrings.voiceSegmentStartTitle),
                            value: startPositionText,
                            identifier: "label.voice_input.start"
                        )
                        voiceInfoRow(
                            title: uiText(AppUIStrings.voiceSegmentDurationTitle),
                            value: draft.durationText,
                            identifier: "label.voice_input.duration"
                        )
                    }
                }
                .padding(12)
                .background(editorInterfaceSettings.palette.chromeWash(0.045))
                .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))
            }

            HStack(spacing: 10) {
                if menuState.shouldShowOpenVideoAction {
                    Button(uiText(AppUIStrings.voiceInputOpenVideoTitle), action: onOpenVideo)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .accessibilityIdentifier("button.voice_input.open_video")
                } else if draft.hasMarkedStart {
                    HStack(spacing: 10) {
                        Button(uiText(AppUIStrings.voiceSegmentCreateTitle), action: onCreateSegment)
                            .buttonStyle(.plain)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                            .frame(height: 40)
                            .padding(.horizontal, 20)
                            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                            .opacity(menuState.canCreateSegment ? 1 : 0.42)
                            .disabled(!menuState.canCreateSegment)
                            .accessibilityIdentifier("button.voice_input.create_segment")

                        scriptAuthoringButton
                    }
                } else {
                    HStack(spacing: 10) {
                        Button(uiText(AppUIStrings.voiceInputLiveVADQuickStartTitle), action: onStartLiveVAD)
                            .buttonStyle(.plain)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.84))
                            .frame(height: 38)
                            .padding(.horizontal, 16)
                            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimary.opacity(0.32), lineWidth: 1))
                            .opacity(menuState.canStartLiveVAD ? 1 : 0.42)
                            .disabled(!menuState.canStartLiveVAD)
                            .accessibilityIdentifier("button.voice_input.live_vad")

                        Button(uiText(AppUIStrings.voiceSegmentMarkStartTitle), action: onMarkStart)
                            .buttonStyle(.plain)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                            .frame(height: 40)
                            .padding(.horizontal, 20)
                            .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                            .opacity(menuState.canMarkStart ? 1 : 0.42)
                            .disabled(!menuState.canMarkStart)
                            .accessibilityIdentifier("button.voice_input.mark_start")

                        scriptAuthoringButton
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 24, x: 0, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceSegmentPanelTitle))
        .accessibilityValue(menuState.accessibilityValue)
        .accessibilityIdentifier("panel.voice_input_boundary")
    }

    private var scriptAuthoringButton: some View {
        Button(uiText(AppUIStrings.voiceScriptAuthoringTitle), action: onStartScriptAuthoring)
            .buttonStyle(.plain)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.9))
            .frame(height: 38)
            .padding(.horizontal, 16)
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentAlert.opacity(0.42), lineWidth: 1))
            .accessibilityIdentifier("button.voice_input.script_authoring")
    }

    @ViewBuilder
    private func voiceRouteRow(_ route: VoiceInputMenuState.Route) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(uiText(route.title))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                Text(uiText(route.detail))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.70))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            Text(availabilityTitle(route.availability))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(availabilityForeground(route.availability))
                .padding(.horizontal, 8)
                .frame(height: 22)
                .overlay(
                    Rectangle()
                        .stroke(availabilityForeground(route.availability).opacity(0.36), lineWidth: 1)
                )
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("row.voice_input.\(route.kind.rawValue)")
    }

    private func voiceInfoRow(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func availabilityTitle(_ availability: VoiceInputMenuState.RouteAvailability) -> String {
        switch availability {
        case .ready:
            return uiText(AppUIStrings.voiceRouteAvailabilityReadyTitle)
        case .next:
            return uiText(AppUIStrings.voiceRouteAvailabilityNextTitle)
        case .blocked:
            return uiText(AppUIStrings.voiceRouteAvailabilityBlockedTitle)
        }
    }

    private func availabilityForeground(_ availability: VoiceInputMenuState.RouteAvailability) -> Color {
        switch availability {
        case .ready:
            return editorInterfaceSettings.palette.accentPrimary.opacity(0.92)
        case .next:
            return editorInterfaceSettings.palette.chromeInk(0.78)
        case .blocked:
            return editorInterfaceSettings.palette.chromeInk(0.56)
        }
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VoiceInputLiveVADPanelView: View {
    let session: VoiceInputLiveVADSessionState
    let onStartCapture: () -> Void
    let onStopCapture: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var helperText: String {
        if let failure = session.failure {
            return AppUIStrings.voiceInputLiveVADFailureDetail(failure)
        }

        switch session.phase {
        case .ready:
            return AppUIStrings.voiceInputLiveVADReadyDetail
        case .requestingPermissions:
            return AppUIStrings.voiceInputLiveVADRequestingPermissionsDetail
        case .listening:
            return AppUIStrings.voiceInputLiveVADListeningDetail
        case .transcribing:
            return AppUIStrings.voiceInputLiveVADTranscribingDetail
        case .failed:
            return AppUIStrings.voiceInputLiveVADUnavailableMessage
        }
    }

    private var primaryButtonTitle: String {
        switch session.phase {
        case .ready:
            return uiText(AppUIStrings.voiceInputLiveVADStartTitle)
        case .requestingPermissions:
            return uiText(AppUIStrings.voiceInputLiveVADStartTitle)
        case .listening:
            return uiText(AppUIStrings.voiceInputLiveVADStopTitle)
        case .transcribing:
            return uiText(AppUIStrings.voiceInputLiveVADStopTitle)
        case .failed:
            return uiText(AppUIStrings.voiceInputLiveVADStartTitle)
        }
    }

    private var primaryAction: () -> Void {
        switch session.phase {
        case .ready, .failed:
            return onStartCapture
        case .listening:
            return onStopCapture
        case .requestingPermissions, .transcribing:
            return {}
        }
    }

    private var primaryEnabled: Bool {
        switch session.phase {
        case .ready, .listening, .failed:
            return true
        case .requestingPermissions, .transcribing:
            return false
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "mic.badge.waveform")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.95))
                    .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceInputLiveVADPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(uiText(helperText))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.70))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputLiveVADDurationTitle),
                    value: session.durationText,
                    identifier: "label.voice_input.live_vad_duration"
                )
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputLiveVADDetectedTitle),
                    value: "\(session.detectedSegmentCount)",
                    identifier: "label.voice_input.live_vad_segment_count"
                )
                voiceInfoRow(
                    title: uiText(AppUIStrings.voiceInputLiveVADDetectorTitle),
                    value: uiText(session.detectorLabel),
                    identifier: "label.voice_input.live_vad_detector"
                )
                if let sourceLabel = session.sourceLabel, !sourceLabel.isEmpty {
                    voiceInfoRow(
                        title: uiText(AppUIStrings.voiceInputLiveVADSourceTitle),
                        value: sourceLabel,
                        identifier: "label.voice_input.live_vad_source"
                    )
                }
            }
            .padding(12)
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))

            HStack(spacing: 10) {
                Spacer(minLength: 0)
                Button(primaryButtonTitle, action: primaryAction)
                    .buttonStyle(.plain)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .frame(height: 40)
                    .padding(.horizontal, 20)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .opacity(primaryEnabled ? 1 : 0.42)
                    .disabled(!primaryEnabled)
                    .accessibilityIdentifier(
                        session.phase == .listening
                            ? "button.voice_input.stop_live_vad"
                            : "button.voice_input.start_live_vad"
                    )
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 24, x: 0, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.voiceInputLiveVADPanelTitle))
        .accessibilityValue(session.phase.rawValue)
        .accessibilityIdentifier("panel.voice_input_live_vad")
    }

    private func voiceInfoRow(title: String, value: String, identifier: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
                .lineLimit(2)
                .minimumScaleFactor(0.72)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VoiceInputSpeechPanelView: View {
    enum LayoutStyle {
        case full
        case touchWidgetCompact
    }

    let session: VoiceSegmentSpeechInputSessionState
    let onStartListening: () -> Void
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
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(warningColor)
                                .accessibilityIdentifier("label.voice_input.recording_quality_warning")
                        }
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(uiText(AppUIStrings.voiceInputSpeechPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                    Text(uiText(helperText))
                        .font(.system(size: 11, weight: .medium))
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
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                Text(uiText(AppUIStrings.voiceInputSpeechTranscriptTitle))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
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
                    .padding(.vertical, 2)

                Text(uiText(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle))
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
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
            .background(editorInterfaceSettings.palette.chromeWash(0.045))
            .overlay(Rectangle().stroke(editorInterfaceSettings.palette.chromeOutline(0.12), lineWidth: 1))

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
                    Button(uiText(AppUIStrings.voiceInputSpeechOKTitle), action: onConfirm)
                        .buttonStyle(.plain)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                        .frame(height: 40)
                        .padding(.horizontal, 20)
                        .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .opacity(confirmEnabled ? 1 : 0.42)
                        .disabled(!confirmEnabled)
                        .accessibilityIdentifier("button.voice_input.confirm_speech")
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(editorInterfaceSettings.palette.floatingPopupSurface)
        .overlay(Rectangle().stroke(editorInterfaceSettings.palette.accentPrimaryBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.52), radius: 24, x: 0, y: 14)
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
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(1))
                        .lineLimit(1)

                    Text(uiText(helperText))
                        .font(.system(size: 9, weight: .medium))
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
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                Text(transcriptText)
                    .font(.system(
                        size: EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: editorInterfaceSettings),
                        weight: .medium
                    ))
                    .foregroundStyle(transcriptForegroundColor)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .accessibilityIdentifier("label.voice_input.transcript")

                Text(uiText(AppUIStrings.voiceInputSpeechCurrentSubtitleTitle))
                    .font(.system(size: 7, weight: .semibold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.54))
                    .lineLimit(1)

                Text(currentSubtitleText)
                    .font(.system(
                        size: max(9, EditorTextScaleMetrics.voiceInputCompactTranscriptFontSize(for: editorInterfaceSettings) - 1),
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
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                        .opacity(confirmEnabled ? 1 : 0.42)
                        .disabled(!confirmEnabled)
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
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.78))
                .frame(width: 76, alignment: .leading)

            Text(value)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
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
                .font(.system(size: 7, weight: .semibold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimary.opacity(0.74))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 8, weight: .medium, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.78))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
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
                    .font(.system(size: compact ? 9 : 11, weight: .bold, design: .monospaced))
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
