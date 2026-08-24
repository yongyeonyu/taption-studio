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
                Color.black.opacity(0.48)
                    .ignoresSafeArea()
                    .allowsHitTesting(true)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onCancel)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                    Text(appUILocalization.text(AppUIStrings.clipTransitionEditorTitle))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    Picker(
                    appUILocalization.text(AppUIStrings.clipTransitionEffectTitle),
                    selection: Binding(
                        get: { presentation.effect },
                        set: onSetEffect
                    )
                ) {
                    Text(appUILocalization.text(AppUIStrings.clipTransitionNoneTitle))
                        .tag(ClipTransitionEffectSelection.none)
                    ForEach(
                        NLEClipTransitionEffectCatalog.allDefinitions,
                        id: \.kind
                    ) { definition in
                        Text(effectTitle(for: definition.kind))
                            .tag(
                                ClipTransitionEffectSelection.effect(
                                    definition.kind
                                )
                            )
                    }
                }
                    .pickerStyle(.segmented)

                    if presentation.effect.kind != nil {
                        transitionControls
                    }

                    HStack(spacing: 10) {
                        Spacer()
                        popupButton(
                            title: AppUIStrings.deleteNLEClipCancelButtonTitle,
                            isPrimary: false,
                            action: onCancel
                        )
                        popupButton(
                            title: AppUIStrings.videoCanvasApplyTitle,
                            isPrimary: true,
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
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(appUILocalization.text(AppUIStrings.clipTransitionDurationTitle))
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(durationLabel)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            durationSlider
            advancedDurationRow

            if presentation.isAboveRecommendedRange {
                Text(appUILocalization.text(AppUIStrings.clipTransitionAboveRecommendedMessage))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentAlert)
            }
            if presentation.isDurationLimitedByMedia
                || presentation.maximumDurationSeconds < 0.1 {
                Text(appUILocalization.text(AppUIStrings.clipTransitionInsufficientMediaMessage))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.accentAlert)
            }
        }

        Toggle(
            appUILocalization.text(AppUIStrings.clipTransitionAudioDissolveTitle),
            isOn: Binding(
                get: { presentation.audioMode == .equalPower },
                set: onSetAudioEnabled
            )
        )
        .toggleStyle(.taptionStandard)
        .disabled(!presentation.audioControlIsEnabled)
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

        if presentation.audioAvailabilityResolved, !presentation.hasAnyAudio {
            Text(appUILocalization.text(AppUIStrings.clipTransitionAudioUnavailableMessage))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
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
            .disabled(presentation.maximumDurationSeconds < 0.1)
    }

    private var advancedDurationRow: some View {
        let title = appUILocalization.text(AppUIStrings.clipTransitionAdvancedDurationTitle)
        let placeholder = appUILocalization.text(AppUIStrings.clipTransitionSecondsPlaceholder)
        let unit = appUILocalization.text(AppUIStrings.clipTransitionSecondsUnitTitle)
        return HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            TextField(placeholder, text: $advancedDurationText)
                .textFieldStyle(.roundedBorder)
                .keyboardType(.decimalPad)
                .frame(width: 96)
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

    private func popupButton(
        title: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(appUILocalization.text(title))
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(
                    isPrimary
                        ? editorInterfaceSettings.palette.accentOnPrimary
                        : editorInterfaceSettings.palette.primaryText
                )
                .frame(minWidth: 88, minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            isPrimary
                                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                : editorInterfaceSettings.palette.controlIslandBackground
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            isPrimary
                                ? editorInterfaceSettings.palette.accentPrimaryBorder
                                : editorInterfaceSettings.palette.controlIslandDivider,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
    }
}
