import SwiftUI
import TaptionCoreEngine

enum ClipTransitionEffectSelection: Equatable, Hashable, Sendable {
    case none
    case effect(NLEClipTransition.Kind)

    static let dissolve = Self.effect(.dissolve)

    var kind: NLEClipTransition.Kind? {
        guard case let .effect(kind) = self else { return nil }
        return kind
    }
}

struct ClipTransitionEditPresentation: Equatable, Identifiable, Sendable {
    let pair: NLEClipTransitionPair
    var effect: ClipTransitionEffectSelection
    var durationFrames: Int
    let maximumDurationFrames: Int
    let timelineFPS: Double
    var audioMode: NLEClipTransition.AudioMode
    var leftHasAudio: Bool
    var rightHasAudio: Bool
    var audioAvailabilityResolved: Bool
    var preservesImportedExactDurationUntilEdited: Bool
    var isDurationLimitedByMedia: Bool

    var id: String {
        "\(pair.leftClipID)|\(pair.rightClipID)"
    }

    var durationSeconds: Double {
        FrameClockSync.time(for: durationFrames, fps: timelineFPS)
    }

    var maximumDurationSeconds: Double {
        FrameClockSync.time(for: maximumDurationFrames, fps: timelineFPS)
    }

    var hasAnyAudio: Bool {
        leftHasAudio || rightHasAudio
    }

    var audioControlIsEnabled: Bool {
        guard let kind = effect.kind else { return false }
        return NLEClipTransitionEffectCatalog.definition(for: kind)?
            .supportsEqualPowerAudio == true
            && audioAvailabilityResolved
            && hasAnyAudio
    }

    var canApply: Bool {
        effect == .none || maximumDurationFrames > 0
    }

    var isAboveRecommendedRange: Bool {
        durationSeconds > 2.000_001
    }
}

struct ClipTransitionEditorView: View {
    let presentation: ClipTransitionEditPresentation
    let onSetEffect: (ClipTransitionEffectSelection) -> Void
    let onSetDurationSeconds: (Double) -> Void
    let onSetAudioEnabled: (Bool) -> Void
    let onCancel: () -> Void
    let onApply: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var advancedDurationText = ""
    @FocusState private var advancedDurationIsFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PrimaryEditorPopupScrim(
                    color: editorInterfaceSettings.palette.overlayScrim,
                    onDismiss: onCancel
                )

                ScrollView {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        Text(appUILocalization.text(AppUIStrings.clipTransitionEditorTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.screenTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                        SettingsPopupCard {
                            VStack(alignment: .leading, spacing: 8) {
                                settingLabel(AppUIStrings.clipTransitionEffectTitle)
                                SettingsPopupSegmentedControl(
                                    selection: Binding(
                                        get: { presentation.effect },
                                        set: onSetEffect
                                    ),
                                    options: effectOptions,
                                    accessibilityID: "control.clip_transition.effect"
                                )
                            }
                        }

                        Group {
                            if presentation.effect.kind != nil {
                                transitionControls
                            } else {
                                Color.clear
                            }
                        }
                        .frame(minHeight: 214, alignment: .top)

                        HStack(spacing: 8) {
                            Spacer(minLength: 0)
                            SettingsPopupFooterActionButton(
                                title: appUILocalization.text(
                                    AppUIStrings.deleteNLEClipCancelButtonTitle
                                ),
                                accessibilityID: "button.clip_transition.cancel",
                                isProminent: false,
                                action: onCancel
                            )
                            SettingsPopupFooterActionButton(
                                title: appUILocalization.text(AppUIStrings.videoCanvasApplyTitle),
                                accessibilityID: "button.clip_transition.apply",
                                isProminent: true,
                                action: onApply
                            )
                            .disabled(!presentation.canApply)
                        }
                    }
                    .padding(22)
                }
                .frame(
                    width: min(480, max(240, proxy.size.width - 48)),
                    height: min(430, max(240, proxy.size.height - 48))
                )
                .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
                .contentShape(Rectangle())
                // Consume otherwise-empty card taps so only the surrounding scrim
                // follows the cancel path.
                .onTapGesture {}
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.clip_transition.editor")
        .onAppear {
            advancedDurationText = formattedDuration(presentation.durationSeconds)
        }
        .onChange(of: presentation.durationFrames) { _, _ in
            advancedDurationText = formattedDuration(presentation.durationSeconds)
        }
    }

    private var durationLabel: String {
        "\(formattedDuration(presentation.durationSeconds)) s · \(presentation.durationFrames) F"
    }

    @ViewBuilder
    private var transitionControls: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        settingLabel(AppUIStrings.clipTransitionDurationTitle)
                        Spacer(minLength: 8)
                        Text(durationLabel)
                            .font(.system(
                                size: TaptionTypographyMetrics.timecodeFontSize,
                                weight: .semibold,
                                design: .monospaced
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 7)
                            .frame(minHeight: EditorSettingsPopupView.Metrics.valueBadgeHeight)
                            .background(editorInterfaceSettings.palette.badgeBackground)
                            .clipShape(
                                RoundedRectangle(
                                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                    style: .continuous
                                )
                            )
                            .overlay(
                                RoundedRectangle(
                                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                                    style: .continuous
                                )
                                .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                            )
                    }

                    durationSlider
                    advancedDurationRow

                    if presentation.isAboveRecommendedRange {
                        statusText(
                            AppUIStrings.clipTransitionAboveRecommendedMessage,
                            color: editorInterfaceSettings.palette.accentAlert
                        )
                    }
                    if presentation.isDurationLimitedByMedia
                        || presentation.maximumDurationSeconds < 0.1 {
                        statusText(
                            AppUIStrings.clipTransitionInsufficientMediaMessage,
                            color: editorInterfaceSettings.palette.accentAlert
                        )
                    }
                }
            }

            SettingsPopupCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        settingLabel(AppUIStrings.clipTransitionAudioDissolveTitle)
                        Spacer(minLength: 8)
                        Toggle(
                            "",
                            isOn: Binding(
                                get: { presentation.audioMode == .equalPower },
                                set: onSetAudioEnabled
                            )
                        )
                        .labelsHidden()
                        .toggleStyle(.taptionStandard)
                        .disabled(!presentation.audioControlIsEnabled)
                        .accessibilityLabel(
                            appUILocalization.text(
                                AppUIStrings.clipTransitionAudioDissolveTitle
                            )
                        )
                        .accessibilityIdentifier("toggle.clip_transition.audio")
                    }

                    if presentation.audioAvailabilityResolved, !presentation.hasAnyAudio {
                        statusText(
                            AppUIStrings.clipTransitionAudioUnavailableMessage,
                            color: editorInterfaceSettings.palette.mutedText
                        )
                    }
                }
            }
        }
    }

    private var durationSlider: some View {
        let selectableUpperBound = min(2, presentation.maximumDurationSeconds)
        // SwiftUI Slider requires a non-empty range even while disabled. A
        // sub-0.1 s clip budget still displays its exact frame duration in the
        // label and cannot be expanded by this control.
        let upperBound = max(0.2, selectableUpperBound)
        let value = min(upperBound, max(0.1, presentation.durationSeconds))
        let binding = Binding<Double>(
            get: { value },
            set: onSetDurationSeconds
        )
        return Slider(value: binding, in: 0.1...upperBound, step: 0.1)
            .tint(editorInterfaceSettings.palette.accentPrimary)
            .disabled(presentation.maximumDurationSeconds < 0.1)
            .accessibilityIdentifier("slider.clip_transition.duration")
    }

    private var advancedDurationRow: some View {
        let title = appUILocalization.text(AppUIStrings.clipTransitionAdvancedDurationTitle)
        let placeholder = appUILocalization.text(AppUIStrings.clipTransitionSecondsPlaceholder)
        let unit = appUILocalization.text(AppUIStrings.clipTransitionSecondsUnitTitle)
        return HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            TextField(placeholder, text: $advancedDurationText)
                .textFieldStyle(.plain)
                .keyboardType(.decimalPad)
                .frame(width: 96)
                .padding(.horizontal, 7)
                .frame(minHeight: EditorSettingsPopupView.Metrics.valueBadgeHeight)
                .background(editorInterfaceSettings.palette.badgeBackground)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.microCornerRadius,
                        style: .continuous
                    )
                )
                .overlay(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.microCornerRadius,
                        style: .continuous
                    )
                    .stroke(editorInterfaceSettings.palette.cardBorder, lineWidth: 1)
                )
                .focused($advancedDurationIsFocused)
                .onChange(of: advancedDurationText) { _, value in
                    guard advancedDurationIsFocused else { return }
                    guard let duration = parsedAdvancedDuration(value),
                          duration > 2 else { return }
                    onSetDurationSeconds(duration)
                }
                .onSubmit(commitAdvancedDuration)
                .disabled(presentation.maximumDurationSeconds <= 2)
            Text(unit)
                .font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
    }

    private var effectOptions: [SettingsSegmentedOption<ClipTransitionEffectSelection>] {
        [
            SettingsSegmentedOption(
                value: .none,
                title: appUILocalization.text(AppUIStrings.clipTransitionNoneTitle),
                id: "none"
            )
        ] + NLEClipTransitionEffectCatalog.allDefinitions.map { definition in
            SettingsSegmentedOption(
                value: .effect(definition.kind),
                title: effectTitle(for: definition.kind),
                id: definition.kind.rawValue
            )
        }
    }

    private func settingLabel(_ source: String) -> some View {
        Text(appUILocalization.text(source))
            .font(.system(
                size: EditorSettingsPopupView.Metrics.titleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
    }

    private func statusText(_ source: String, color: Color) -> some View {
        Text(appUILocalization.text(source))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .medium))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func commitAdvancedDuration() {
        guard let value = parsedAdvancedDuration(advancedDurationText),
              value > 2 else {
            advancedDurationText = formattedDuration(presentation.durationSeconds)
            return
        }
        onSetDurationSeconds(value)
    }

    private func parsedAdvancedDuration(_ text: String) -> Double? {
        guard let value = Double(text.replacingOccurrences(of: ",", with: ".")),
              value.isFinite else { return nil }
        return value
    }

    private func formattedDuration(_ value: Double) -> String {
        let precision = abs(value * 10 - (value * 10).rounded()) < 0.000_001 ? 1 : 3
        return String(format: "%.*f", precision, value)
    }

    private func effectTitle(for kind: NLEClipTransition.Kind) -> String {
        switch kind {
        case .dissolve:
            return appUILocalization.text(AppUIStrings.clipTransitionDissolveTitle)
        default:
            return appUILocalization.text(AppUIStrings.clipTransitionNoneTitle)
        }
    }

}
