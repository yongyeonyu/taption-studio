import AVKit
import SwiftUI
import TaptionCoreEngine
import UIKit

enum ClipTransitionEffectSelection: Equatable, Hashable, Sendable {
    case none
    case effect(NLEClipTransition.Kind)

    static let dissolve = Self.effect(.dissolve)

    var kind: NLEClipTransition.Kind? {
        guard case let .effect(kind) = self else { return nil }
        return kind
    }
}

enum ClipTransitionAlignmentPreset: String, CaseIterable, Equatable, Hashable,
    Sendable {
    case center
    case start
    case end
    case custom
}

enum ClipTransitionFrameSide: Equatable, Sendable {
    case beforeEditPoint
    case afterEditPoint
}

struct ClipTransitionEditPresentation: Equatable, Identifiable, Sendable {
    let pair: NLEClipTransitionPair
    var effect: ClipTransitionEffectSelection
    var framesBeforeEditPoint: Int
    var framesAfterEditPoint: Int
    let maximumDurationFrames: Int
    let timelineFPS: Double
    var audioMode: NLEClipTransition.AudioMode
    var alignmentPreset: ClipTransitionAlignmentPreset
    var sidesLinked: Bool
    var parameters: [NLETransitionEffectParameter]
    var leftHasAudio: Bool
    var rightHasAudio: Bool
    var audioAvailabilityResolved: Bool
    var preservesImportedExactDurationUntilEdited: Bool
    var isDurationLimitedByMedia: Bool
    let leftPreviewURL: URL?
    let rightPreviewURL: URL?
    let leftPreviewTimeSeconds: Double
    let rightPreviewTimeSeconds: Double

    init(
        pair: NLEClipTransitionPair,
        effect: ClipTransitionEffectSelection,
        durationFrames: Int,
        maximumDurationFrames: Int,
        timelineFPS: Double,
        audioMode: NLEClipTransition.AudioMode,
        framesBeforeEditPoint: Int? = nil,
        framesAfterEditPoint: Int? = nil,
        alignmentPreset: ClipTransitionAlignmentPreset = .center,
        sidesLinked: Bool = true,
        parameters: [NLETransitionEffectParameter] = [],
        leftHasAudio: Bool,
        rightHasAudio: Bool,
        audioAvailabilityResolved: Bool,
        preservesImportedExactDurationUntilEdited: Bool,
        isDurationLimitedByMedia: Bool,
        leftPreviewURL: URL? = nil,
        rightPreviewURL: URL? = nil,
        leftPreviewTimeSeconds: Double = 0,
        rightPreviewTimeSeconds: Double = 0
    ) {
        let duration = max(1, durationFrames)
        let before = framesBeforeEditPoint ?? duration / 2
        self.pair = pair
        self.effect = effect
        self.framesBeforeEditPoint = max(0, before)
        self.framesAfterEditPoint = max(
            0,
            framesAfterEditPoint ?? duration - before
        )
        self.maximumDurationFrames = max(0, maximumDurationFrames)
        self.timelineFPS = timelineFPS
        self.audioMode = audioMode
        self.alignmentPreset = alignmentPreset
        self.sidesLinked = sidesLinked
        self.parameters = parameters
        self.leftHasAudio = leftHasAudio
        self.rightHasAudio = rightHasAudio
        self.audioAvailabilityResolved = audioAvailabilityResolved
        self.preservesImportedExactDurationUntilEdited =
            preservesImportedExactDurationUntilEdited
        self.isDurationLimitedByMedia = isDurationLimitedByMedia
        self.leftPreviewURL = leftPreviewURL
        self.rightPreviewURL = rightPreviewURL
        self.leftPreviewTimeSeconds = leftPreviewTimeSeconds
        self.rightPreviewTimeSeconds = rightPreviewTimeSeconds
    }

    var durationFrames: Int {
        get {
            let (sum, overflow) = framesBeforeEditPoint.addingReportingOverflow(
                framesAfterEditPoint
            )
            return overflow ? Int.max : sum
        }
        set {
            let duration = max(1, newValue)
            framesBeforeEditPoint = duration / 2
            framesAfterEditPoint = duration - framesBeforeEditPoint
            alignmentPreset = .center
        }
    }

    var id: String { "\(pair.leftClipID)|\(pair.rightClipID)" }

    var durationSeconds: Double {
        FrameClockSync.time(for: durationFrames, fps: timelineFPS)
    }

    var maximumDurationSeconds: Double {
        FrameClockSync.time(for: maximumDurationFrames, fps: timelineFPS)
    }

    var hasAnyAudio: Bool { leftHasAudio || rightHasAudio }

    var audioControlIsEnabled: Bool {
        guard let kind = effect.kind else { return false }
        return NLEClipTransitionEffectCatalog.definition(for: kind)?
            .supportsEqualPowerAudio == true
            && audioAvailabilityResolved
            && hasAnyAudio
    }

    var canApply: Bool {
        effect == .none
            || (maximumDurationFrames > 0 && durationFrames > 0)
    }

    var isAboveRecommendedRange: Bool {
        durationSeconds > 2.000_001
    }
}

struct ClipTransitionEditorView: View {
    let presentation: ClipTransitionEditPresentation
    let previewPlayer: AVPlayer?
    let previewIsPlaying: Bool
    let onSetEffect: (ClipTransitionEffectSelection) -> Void
    let onSetDurationSeconds: (Double) -> Void
    let onSetAudioEnabled: (Bool) -> Void
    let onSetAlignment: (ClipTransitionAlignmentPreset) -> Void
    let onSetSidesLinked: (Bool) -> Void
    let onSetSideFrames: (ClipTransitionFrameSide, Int) -> Void
    let onSetEffectParameter: (String, String) -> Void
    let onSetPreviewPlaying: (Bool) -> Void
    let onSetPreviewProgress: (Double) -> Void
    let onCancel: () -> Void
    let onApply: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var advancedDurationText = ""
    @State private var previewProgress = 0.5
    @State private var showsAdvanced = false
    @FocusState private var advancedDurationIsFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PrimaryEditorPopupScrim(
                    color: editorInterfaceSettings.palette.overlayScrim,
                    onDismiss: onCancel
                )
                if showsAdvanced {
                    advancedPanel(proxy)
                } else {
                    browserPanel(proxy)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.clip_transition.editor")
        .onAppear {
            advancedDurationText = formattedDuration(presentation.durationSeconds)
            startPreviewIfAllowed()
        }
        .onDisappear {
            onSetPreviewPlaying(false)
        }
        .onChange(of: presentation.durationFrames) { _, _ in
            advancedDurationText = formattedDuration(presentation.durationSeconds)
        }
        .onChange(of: presentation.effect) { _, effect in
            if effect.kind == nil {
                onSetPreviewPlaying(false)
            } else {
                previewProgress = reduceMotion ? 0.5 : 0
                startPreviewIfAllowed()
            }
        }
        .onChange(of: reduceMotion) { _, enabled in
            if enabled {
                previewProgress = 0.5
                onSetPreviewPlaying(false)
                onSetPreviewProgress(0.5)
            } else {
                startPreviewIfAllowed()
            }
        }
    }

    private func browserPanel(_ proxy: GeometryProxy) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            popupHeader(
                AppUIStrings.clipTransitionEditorTitle,
                showsAdvancedButton: presentation.effect.kind != nil
            )
            ScrollView(.vertical, showsIndicators: false) {
                VStack(
                    alignment: .leading,
                    spacing: TaptionDesignMetrics.compactSpacing
                ) {
                    previewCard
                    SettingsPopupCard {
                        VStack(alignment: .leading, spacing: 10) {
                            SettingsPopupSectionLabel(
                                title: localized(
                                    AppUIStrings.clipTransitionEffectTitle
                                )
                            )
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10)
                                ],
                                spacing: 10
                            ) {
                                ForEach(effectChoices) { choice in
                                    effectTile(choice)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, TaptionDesignMetrics.compactSpacing)
            }
            footer
        }
        .padding(20)
        .frame(
            width: min(620, max(300, proxy.size.width - 32)),
            height: min(720, max(360, proxy.size.height - 32))
        )
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .contentShape(Rectangle())
        .onTapGesture {}
    }

    private func advancedPanel(_ proxy: GeometryProxy) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
            popupHeader(
                AppUIStrings.clipTransitionAdvancedTitle,
                showsAdvancedButton: false
            )
            ScrollView(.vertical, showsIndicators: false) {
                VStack(
                    alignment: .leading,
                    spacing: TaptionDesignMetrics.compactSpacing
                ) {
                    placementControls
                    durationAndAudioControls
                    effectSpecificControls
                }
                .padding(.bottom, TaptionDesignMetrics.compactSpacing)
            }
            HStack {
                Spacer()
                SettingsPopupFooterActionButton(
                    title: localized(AppUIStrings.clipTransitionBackTitle),
                    accessibilityID: "button.clip_transition.advanced.back",
                    isProminent: true
                ) {
                    advancedDurationIsFocused = false
                    showsAdvanced = false
                }
            }
        }
        .padding(20)
        .frame(
            width: min(620, max(300, proxy.size.width - 32)),
            height: min(720, max(360, proxy.size.height - 32))
        )
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .contentShape(Rectangle())
        .onTapGesture {}
        .accessibilityIdentifier("panel.clip_transition.advanced")
    }

    private func popupHeader(
        _ title: String,
        showsAdvancedButton: Bool
    ) -> some View {
        HStack(spacing: 10) {
            Text(localized(title))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer(minLength: 8)
            if showsAdvancedButton {
                advancedButton(
                    accessibilityID: "button.clip_transition.advanced"
                )
            }
        }
    }

    private func advancedButton(accessibilityID: String) -> some View {
        Button {
            showsAdvanced = true
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .accessibilityLabel(localized(AppUIStrings.clipTransitionAdvancedTitle))
        .accessibilityIdentifier(accessibilityID)
    }

    private var previewCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SettingsPopupSectionLabel(
                        title: localized(AppUIStrings.clipTransitionPreviewTitle)
                    )
                    Spacer()
                    if presentation.effect.kind != nil {
                        advancedButton(
                            accessibilityID:
                                "button.clip_transition.preview.advanced"
                        )
                    }
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(editorInterfaceSettings.palette.surfaceRecessed)
                    if let previewPlayer, presentation.effect.kind != nil {
                        VideoPlayer(player: previewPlayer)
                            .disabled(true)
                            .clipShape(RoundedRectangle(
                                cornerRadius: 12,
                                style: .continuous
                            ))
                    } else {
                        ClipTransitionEffectArtwork(
                            kind: presentation.effect.kind,
                            progress: previewProgress
                        )
                        .padding(12)
                    }
                    HStack {
                        previewBadge(
                            localized(AppUIStrings.clipTransitionPreviewATitle)
                        )
                        Spacer()
                        previewBadge(
                            localized(AppUIStrings.clipTransitionPreviewBTitle)
                        )
                    }
                    .padding(10)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
                .aspectRatio(16 / 9, contentMode: .fit)
                .accessibilityIdentifier("preview.clip_transition.ab")
                HStack(spacing: 10) {
                    Button {
                        onSetPreviewPlaying(!previewIsPlaying)
                    } label: {
                        Image(
                            systemName: previewIsPlaying
                                ? "pause.fill"
                                : "play.fill"
                        )
                        .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .disabled(reduceMotion || presentation.effect.kind == nil)
                    .accessibilityLabel(localized(
                        previewIsPlaying
                            ? AppUIStrings.clipTransitionPreviewPauseTitle
                            : AppUIStrings.clipTransitionPreviewPlayTitle
                    ))
                    .accessibilityIdentifier(
                        "button.clip_transition.preview.play"
                    )
                    Slider(
                        value: Binding(
                            get: { previewProgress },
                            set: {
                                previewProgress = $0
                                onSetPreviewProgress($0)
                            }
                        ),
                        in: 0...1
                    )
                    .disabled(presentation.effect.kind == nil)
                    .accessibilityLabel(localized(
                        AppUIStrings.clipTransitionPreviewScrubTitle
                    ))
                    .accessibilityIdentifier("slider.clip_transition.preview")
                }
            }
        }
    }

    private func previewBadge(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.black.opacity(0.68), in: Capsule())
    }

    private struct EffectChoice: Identifiable {
        let id: String
        let selection: ClipTransitionEffectSelection
        let kind: NLEClipTransition.Kind?
    }

    private var effectChoices: [EffectChoice] {
        [EffectChoice(id: "none", selection: .none, kind: nil)]
            + NLEClipTransitionEffectCatalog.allDefinitions.map {
                EffectChoice(
                    id: $0.kind.rawValue,
                    selection: .effect($0.kind),
                    kind: $0.kind
                )
            }
    }

    private func effectTile(_ choice: EffectChoice) -> some View {
        let selected = presentation.effect == choice.selection
        return ZStack(alignment: .topTrailing) {
            Button {
                onSetEffect(choice.selection)
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    ClipTransitionEffectArtwork(
                        kind: choice.kind,
                        progress: selected ? previewProgress : 0.5
                    )
                    .frame(height: 64)
                    Text(effectTitle(choice.kind))
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(
                            editorInterfaceSettings.palette.primaryText
                        )
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    selected
                        ? editorInterfaceSettings.palette.chromeChipActiveSurface
                        : editorInterfaceSettings.palette.surfaceRecessed,
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(
                            selected
                                ? editorInterfaceSettings.palette.accentPrimary
                                : editorInterfaceSettings.palette.border,
                            lineWidth: selected ? 2 : 1
                        )
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("tile.clip_transition.\(choice.id)")
            if selected, choice.kind != nil {
                Button {
                    showsAdvanced = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(.black.opacity(0.58), in: Circle())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .padding(6)
                .accessibilityLabel(localized(
                    AppUIStrings.clipTransitionAdvancedTitle
                ))
                .accessibilityIdentifier(
                    "button.clip_transition.\(choice.id).advanced"
                )
            }
        }
    }

    private var placementControls: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 12) {
                SettingsPopupSectionLabel(
                    title: localized(AppUIStrings.clipTransitionAlignmentTitle)
                )
                SettingsPopupSegmentedControl(
                    selection: Binding(
                        get: { presentation.alignmentPreset },
                        set: onSetAlignment
                    ),
                    options: alignmentOptions,
                    accessibilityID: "control.clip_transition.alignment"
                )
                HStack(spacing: 10) {
                    frameStepper(
                        AppUIStrings.clipTransitionBeforeEditPointTitle,
                        side: .beforeEditPoint,
                        value: presentation.framesBeforeEditPoint
                    )
                    frameStepper(
                        AppUIStrings.clipTransitionAfterEditPointTitle,
                        side: .afterEditPoint,
                        value: presentation.framesAfterEditPoint
                    )
                }
                SettingsPopupToggleControl(
                    title: localized(AppUIStrings.clipTransitionLinkSidesTitle),
                    detail: nil,
                    isOn: presentation.sidesLinked,
                    isEnabled: presentation.maximumDurationFrames > 1,
                    accessibilityID: "toggle.clip_transition.link_sides"
                ) {
                    onSetSidesLinked(!presentation.sidesLinked)
                }
                Text(durationLabel)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(
                        editorInterfaceSettings.palette.secondaryText
                    )
            }
        }
    }

    private var alignmentOptions:
        [SettingsSegmentedOption<ClipTransitionAlignmentPreset>] {
        [
            .init(
                value: .center,
                title: localized(
                    AppUIStrings.clipTransitionAlignmentCenterTitle
                ),
                id: "center"
            ),
            .init(
                value: .start,
                title: localized(
                    AppUIStrings.clipTransitionAlignmentStartTitle
                ),
                id: "start"
            ),
            .init(
                value: .end,
                title: localized(
                    AppUIStrings.clipTransitionAlignmentEndTitle
                ),
                id: "end"
            ),
            .init(
                value: .custom,
                title: localized(
                    AppUIStrings.clipTransitionAlignmentCustomTitle
                ),
                id: "custom"
            )
        ]
    }

    private func frameStepper(
        _ title: String,
        side: ClipTransitionFrameSide,
        value: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localized(title))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .lineLimit(2)
            Stepper(
                value: Binding(
                    get: { value },
                    set: { onSetSideFrames(side, $0) }
                ),
                in: 0...max(0, presentation.maximumDurationFrames)
            ) {
                Text(verbatim: "\(value) F")
                    .font(.system(
                        size: 14,
                        weight: .bold,
                        design: .monospaced
                    ))
            }
            .accessibilityIdentifier(
                side == .beforeEditPoint
                    ? "stepper.clip_transition.before"
                    : "stepper.clip_transition.after"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var durationAndAudioControls: some View {
        VStack(
            alignment: .leading,
            spacing: TaptionDesignMetrics.compactSpacing
        ) {
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsPopupSectionLabel(
                        title: localized(
                            AppUIStrings.clipTransitionDurationTitle
                        )
                    )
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
                    SettingsPopupToggleControl(
                        title: localized(
                            AppUIStrings.clipTransitionAudioDissolveTitle
                        ),
                        detail: nil,
                        isOn: presentation.audioMode == .equalPower,
                        isEnabled: presentation.audioControlIsEnabled,
                        accessibilityID: "toggle.clip_transition.audio"
                    ) {
                        onSetAudioEnabled(
                            presentation.audioMode != .equalPower
                        )
                    }
                    if presentation.audioAvailabilityResolved,
                       !presentation.hasAnyAudio {
                        statusText(
                            AppUIStrings.clipTransitionAudioUnavailableMessage,
                            color: editorInterfaceSettings.palette.mutedText
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var effectSpecificControls: some View {
        if let kind = presentation.effect.kind {
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: 12) {
                    SettingsPopupSectionLabel(title: effectTitle(kind))
                    effectParameterControls(kind)
                }
            }
        }
    }

    @ViewBuilder
    private func effectParameterControls(
        _ kind: NLEClipTransition.Kind
    ) -> some View {
        switch kind {
        case .dissolve:
            parameterPicker(
                "easing",
                title: AppUIStrings.clipTransitionEasingTitle,
                options: easingOptions
            )
        case .dipToColor:
            parameterColor(
                "color",
                title: AppUIStrings.clipTransitionColorTitle
            )
            parameterSlider(
                "midpoint",
                title: AppUIStrings.clipTransitionMidpointTitle,
                range: 0.1...0.9,
                step: 0.05
            )
        case .linearWipe:
            parameterPicker(
                "direction",
                title: AppUIStrings.clipTransitionDirectionTitle,
                options: wipeDirectionOptions
            )
            parameterToggle(
                "reverse",
                title: AppUIStrings.clipTransitionReverseTitle
            )
            parameterSlider(
                "softness",
                title: AppUIStrings.clipTransitionSoftnessTitle,
                range: 0...0.5,
                step: 0.01
            )
        case .push, .slide:
            parameterPicker(
                "direction",
                title: AppUIStrings.clipTransitionDirectionTitle,
                options: directionOptions
            )
            parameterPicker(
                "easing",
                title: AppUIStrings.clipTransitionEasingTitle,
                options: easingOptions
            )
        case .crossZoom:
            parameterSlider(
                "zoomAmount",
                title: AppUIStrings.clipTransitionZoomAmountTitle,
                range: 0...1,
                step: 0.05
            )
            parameterPicker(
                "emphasis",
                title: AppUIStrings.clipTransitionEmphasisTitle,
                options: emphasisOptions
            )
            parameterPicker(
                "easing",
                title: AppUIStrings.clipTransitionEasingTitle,
                options: easingOptions
            )
        case .blurDissolve:
            parameterSlider(
                "blurStrength",
                title: AppUIStrings.clipTransitionBlurStrengthTitle,
                range: 0...40,
                step: 1
            )
        case .lumaFade:
            parameterPicker(
                "order",
                title: AppUIStrings.clipTransitionOrderTitle,
                options: lumaOrderOptions
            )
            parameterSlider(
                "softness",
                title: AppUIStrings.clipTransitionSoftnessTitle,
                range: 0...0.5,
                step: 0.01
            )
        case .circleIris:
            parameterSlider(
                "centerX",
                title: AppUIStrings.clipTransitionCenterXTitle,
                range: 0...1,
                step: 0.01
            )
            parameterSlider(
                "centerY",
                title: AppUIStrings.clipTransitionCenterYTitle,
                range: 0...1,
                step: 0.01
            )
            parameterToggle(
                "reverse",
                title: AppUIStrings.clipTransitionReverseTitle
            )
            parameterSlider(
                "softness",
                title: AppUIStrings.clipTransitionSoftnessTitle,
                range: 0...0.5,
                step: 0.01
            )
        default:
            EmptyView()
        }
    }

    private var durationLabel: String {
        "\(formattedDuration(presentation.durationSeconds)) s · "
            + "\(presentation.durationFrames) F"
    }

    private var durationSlider: some View {
        let upperBound = max(
            0.2,
            min(2, presentation.maximumDurationSeconds)
        )
        let value = min(upperBound, max(0.1, presentation.durationSeconds))
        let title = localized(AppUIStrings.clipTransitionDurationTitle)
        return SettingsPopupSliderValueControl(
            value: Binding(get: { value }, set: onSetDurationSeconds),
            range: 0.1...upperBound,
            step: 0.1,
            valueText: durationLabel,
            minLabel: "0.1",
            maxLabel: formattedDuration(upperBound),
            decreaseAccessibilityLabel: title + ", " + localized(
                AppUIStrings.settingsSliderDecreaseAccessibilityTitle
            ),
            increaseAccessibilityLabel: title + ", " + localized(
                AppUIStrings.settingsSliderIncreaseAccessibilityTitle
            ),
            accessibilityID: "slider.clip_transition.duration",
            valueWidth: 112,
            isEnabled: presentation.maximumDurationSeconds >= 0.1
        )
    }

    private var advancedDurationRow: some View {
        HStack(spacing: 8) {
            Text(localized(AppUIStrings.clipTransitionExactDurationTitle))
                .font(.system(
                    size: EditorSettingsPopupView.Metrics.titleFontSize,
                    weight: .semibold
                ))
            TextField(
                localized(AppUIStrings.clipTransitionSecondsPlaceholder),
                text: $advancedDurationText
            )
            .textFieldStyle(.plain)
            .keyboardType(.decimalPad)
            .padding(.horizontal, 7)
            .settingsPopupValueChrome(width: 96)
            .focused($advancedDurationIsFocused)
            .onChange(of: advancedDurationText) { _, value in
                guard advancedDurationIsFocused,
                      let duration = parsedAdvancedDuration(value),
                      duration > 2 else { return }
                onSetDurationSeconds(duration)
            }
            .onSubmit(commitAdvancedDuration)
            .disabled(presentation.maximumDurationSeconds <= 2)
            Text(localized(AppUIStrings.clipTransitionSecondsUnitTitle))
                .font(.system(size: 13, weight: .medium))
        }
        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
    }

    private typealias ParameterOption = (value: String, title: String)

    private func parameterPicker(
        _ key: String,
        title: String,
        options: [ParameterOption]
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localized(title))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            Picker(
                localized(title),
                selection: Binding(
                    get: { parameterValue(key) },
                    set: { onSetEffectParameter(key, $0) }
                )
            ) {
                ForEach(options, id: \.value) { option in
                    Text(localized(option.title)).tag(option.value)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.clip_transition.\(key)")
        }
    }

    private func parameterToggle(
        _ key: String,
        title: String
    ) -> some View {
        SettingsPopupToggleControl(
            title: localized(title),
            detail: nil,
            isOn: parameterValue(key) == "true",
            isEnabled: true,
            accessibilityID: "toggle.clip_transition.\(key)"
        ) {
            onSetEffectParameter(
                key,
                parameterValue(key) == "true" ? "false" : "true"
            )
        }
    }

    private func parameterSlider(
        _ key: String,
        title: String,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        let value = min(
            range.upperBound,
            max(range.lowerBound, Double(parameterValue(key)) ?? range.lowerBound)
        )
        return SettingsPopupSliderValueControl(
            value: Binding(
                get: { value },
                set: { onSetEffectParameter(key, parameterString($0)) }
            ),
            range: range,
            step: step,
            valueText: parameterString(value),
            minLabel: parameterString(range.lowerBound),
            maxLabel: parameterString(range.upperBound),
            decreaseAccessibilityLabel: localized(title),
            increaseAccessibilityLabel: localized(title),
            accessibilityID: "slider.clip_transition.\(key)",
            valueWidth: 72,
            isEnabled: true
        )
    }

    private func parameterColor(
        _ key: String,
        title: String
    ) -> some View {
        ColorPicker(
            localized(title),
            selection: Binding(
                get: { parameterColor(parameterValue(key)) },
                set: { onSetEffectParameter(key, colorParameter($0)) }
            ),
            supportsOpacity: false
        )
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
        .accessibilityIdentifier("color_picker.clip_transition.\(key)")
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            SettingsPopupFooterActionButton(
                title: localized(AppUIStrings.deleteNLEClipCancelButtonTitle),
                accessibilityID: "button.clip_transition.cancel",
                isProminent: false,
                action: onCancel
            )
            SettingsPopupFooterActionButton(
                title: localized(AppUIStrings.videoCanvasApplyTitle),
                accessibilityID: "button.clip_transition.apply",
                isProminent: true,
                action: onApply
            )
            .disabled(!presentation.canApply)
        }
    }

    private var easingOptions: [ParameterOption] {
        [
            ("linear", AppUIStrings.clipTransitionLinearTitle),
            ("smooth", AppUIStrings.clipTransitionSmoothTitle)
        ]
    }

    private var directionOptions: [ParameterOption] {
        [
            ("left", AppUIStrings.clipTransitionLeftTitle),
            ("right", AppUIStrings.clipTransitionRightTitle),
            ("up", AppUIStrings.clipTransitionUpTitle),
            ("down", AppUIStrings.clipTransitionDownTitle)
        ]
    }

    private var wipeDirectionOptions: [ParameterOption] {
        [
            ("leftToRight", AppUIStrings.clipTransitionLeftToRightTitle),
            ("rightToLeft", AppUIStrings.clipTransitionRightToLeftTitle),
            ("topToBottom", AppUIStrings.clipTransitionTopToBottomTitle),
            ("bottomToTop", AppUIStrings.clipTransitionBottomToTopTitle)
        ]
    }

    private var emphasisOptions: [ParameterOption] {
        [
            ("in", AppUIStrings.clipTransitionInTitle),
            ("out", AppUIStrings.clipTransitionOutTitle),
            ("both", AppUIStrings.clipTransitionBothTitle)
        ]
    }

    private var lumaOrderOptions: [ParameterOption] {
        [
            ("lightToDark", AppUIStrings.clipTransitionLightToDarkTitle),
            ("darkToLight", AppUIStrings.clipTransitionDarkToLightTitle)
        ]
    }

    private func effectTitle(_ kind: NLEClipTransition.Kind?) -> String {
        guard let kind else {
            return localized(AppUIStrings.clipTransitionNoneTitle)
        }
        let source: String
        switch kind {
        case .dissolve:
            source = AppUIStrings.clipTransitionCrossDissolveTitle
        case .dipToColor:
            source = AppUIStrings.clipTransitionDipToColorTitle
        case .linearWipe:
            source = AppUIStrings.clipTransitionLinearWipeTitle
        case .push:
            source = AppUIStrings.clipTransitionPushTitle
        case .slide:
            source = AppUIStrings.clipTransitionSlideTitle
        case .crossZoom:
            source = AppUIStrings.clipTransitionCrossZoomTitle
        case .blurDissolve:
            source = AppUIStrings.clipTransitionBlurDissolveTitle
        case .lumaFade:
            source = AppUIStrings.clipTransitionLumaFadeTitle
        case .circleIris:
            source = AppUIStrings.clipTransitionCircleIrisTitle
        default:
            source = AppUIStrings.clipTransitionNoneTitle
        }
        return localized(source)
    }

    private func parameterValue(_ key: String) -> String {
        presentation.parameters.first { $0.key == key }?.value ?? ""
    }

    private func statusText(_ source: String, color: Color) -> some View {
        Text(localized(source))
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .medium
            ))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func startPreviewIfAllowed() {
        guard presentation.effect.kind != nil else { return }
        if reduceMotion {
            previewProgress = 0.5
            onSetPreviewProgress(0.5)
        } else {
            onSetPreviewPlaying(true)
        }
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
        let precision = abs(value * 10 - (value * 10).rounded()) < 0.000_001
            ? 1
            : 3
        return String(format: "%.*f", precision, value)
    }

    private func parameterString(_ value: Double) -> String {
        String(format: "%.3f", value)
            .replacingOccurrences(
                of: #"0+$"#,
                with: "",
                options: .regularExpression
            )
            .replacingOccurrences(
                of: #"\.$"#,
                with: "",
                options: .regularExpression
            )
    }

    private func parameterColor(_ parameter: String) -> Color {
        let values = parameter.split(separator: ",").compactMap {
            Double($0.trimmingCharacters(in: .whitespaces))
        }
        guard values.count >= 3 else { return .black }
        return Color(
            red: min(1, max(0, values[0])),
            green: min(1, max(0, values[1])),
            blue: min(1, max(0, values[2]))
        )
    }

    private func colorParameter(_ color: Color) -> String {
        let resolved = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard resolved.getRed(
            &red,
            green: &green,
            blue: &blue,
            alpha: &alpha
        ) else { return "0,0,0,1" }
        return [red, green, blue, CGFloat(1)]
            .map { String(format: "%.3f", $0) }
            .joined(separator: ",")
    }

    private func localized(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

private struct ClipTransitionEffectArtwork: View {
    let kind: NLEClipTransition.Kind?
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            let value = min(1, max(0, progress))
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.15, green: 0.43, blue: 0.86))
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.95, green: 0.36, blue: 0.24))
                    .opacity(rightOpacity(value))
                    .mask(effectMask(value, size: proxy.size))
                if kind == nil {
                    Rectangle()
                        .fill(.white.opacity(0.8))
                        .frame(width: 2)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .accessibilityHidden(true)
    }

    private func rightOpacity(_ progress: Double) -> Double {
        guard let kind else { return progress < 0.5 ? 0 : 1 }
        if kind == .dipToColor {
            return progress < 0.5 ? 0 : (progress - 0.5) * 2
        }
        return progress
    }

    @ViewBuilder
    private func effectMask(_ progress: Double, size: CGSize) -> some View {
        if kind == .linearWipe {
            Rectangle()
                .frame(width: max(1, size.width * progress))
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if kind == .circleIris {
            Circle()
                .frame(
                    width: max(
                        1,
                        max(size.width, size.height) * 1.6 * progress
                    ),
                    height: max(
                        1,
                        max(size.width, size.height) * 1.6 * progress
                    )
                )
        } else {
            Rectangle()
        }
    }
}
