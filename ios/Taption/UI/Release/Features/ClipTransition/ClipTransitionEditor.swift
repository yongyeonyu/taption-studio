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
            onSetPreviewPlaying(false)
        }
        .onDisappear {
            onSetPreviewPlaying(false)
        }
        .onChange(of: presentation.durationFrames) { _, _ in
            advancedDurationText = formattedDuration(presentation.durationSeconds)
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
                    SettingsPopupCard {
                        VStack(alignment: .leading, spacing: 10) {
                            SettingsPopupSectionLabel(
                                title: localized(
                                    AppUIStrings.clipTransitionEffectTitle
                                )
                            )
                            TimelineView(.animation(
                                minimumInterval: 1.0 / 15.0,
                                paused: reduceMotion
                            )) { timeline in
                                let cycle = timeline.date.timeIntervalSinceReferenceDate
                                    .truncatingRemainder(dividingBy: 2.6) / 2.6
                                let progress = reduceMotion
                                    ? 0.5
                                    : min(1, max(0, (cycle - 0.15) / 0.7))
                                LazyVGrid(
                                    columns: [
                                        GridItem(.flexible(), spacing: 10),
                                        GridItem(.flexible(), spacing: 10)
                                    ],
                                    spacing: 10
                                ) {
                                    ForEach(effectChoices) { choice in
                                        effectTile(choice, progress: progress)
                                    }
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
            height: min(820, max(360, proxy.size.height - 32))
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
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.8))
        .background(editorInterfaceSettings.palette.subtleControlFill)
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .accessibilityLabel(localized(AppUIStrings.clipTransitionAdvancedTitle))
        .accessibilityIdentifier(accessibilityID)
    }

    private struct EffectChoice: Identifiable {
        let id: String
        let number: Int
        let selection: ClipTransitionEffectSelection
        let kind: NLEClipTransition.Kind?
        let defaultParameters: [NLETransitionEffectParameter]
    }

    private let effectChoices: [EffectChoice] = {
        [EffectChoice(id: "none", number: 0, selection: .none, kind: nil,
                      defaultParameters: [])]
            + NLEClipTransitionEffectCatalog.allDefinitions.enumerated().map { index, definition in
                EffectChoice(
                    id: definition.kind.rawValue,
                    number: index + 1,
                    selection: .effect(definition.kind),
                    kind: definition.kind,
                    defaultParameters: NLETransitionEffectDispatch.effectDescriptor(
                        for: definition.kind
                    )?.defaultParameters ?? []
                )
            }
    }()

    private func effectTile(_ choice: EffectChoice, progress: Double) -> some View {
        let selected = presentation.effect == choice.selection
        return ZStack(alignment: .topTrailing) {
            Button {
                onSetEffect(choice.selection)
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    ClipTransitionEffectArtwork(
                        kind: choice.kind,
                        parameters: selected ? presentation.parameters : choice.defaultParameters,
                        progress: progress
                    )
                    .frame(height: 72)
                    .overlay(alignment: .topTrailing) {
                        Text(localized(AppUIStrings.clipTransitionABBadgeTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.compactPreviewFontSize,
                                weight: .bold,
                                design: .rounded
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                editorInterfaceSettings.palette.badgeBackground,
                                in: Capsule()
                            )
                            .padding(5)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(String(format: "%02d", choice.number))
                            .font(.system(
                                size: TaptionTypographyMetrics.screenTitleFontSize,
                                weight: .heavy,
                                design: .rounded
                            ))
                            .monospacedDigit()
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                        Text(effectTitle(choice.kind))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .bold
                            ))
                            .lineLimit(1)
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    }
                    .padding(.trailing, selected && choice.kind != nil ? 38 : 0)
                    Text(effectSummary(choice.kind))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .topLeading)
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    editorInterfaceSettings.palette.surfaceRecessed,
                    in: RoundedRectangle(cornerRadius: TaptionDesignMetrics.cardCornerRadius, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: TaptionDesignMetrics.cardCornerRadius, style: .continuous)
                        .stroke(
                            selected
                                ? editorInterfaceSettings.palette.accentPrimary
                                : editorInterfaceSettings.palette.border.opacity(0.35),
                            lineWidth: selected ? 2 : 1
                        )
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("tile.clip_transition.\(choice.id)")
            if selected, choice.kind != nil {
                Button {
                    showsAdvanced = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(
                            editorInterfaceSettings.palette.subtleControlFill,
                            in: Circle()
                        )
                        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.8))
                }
                .buttonStyle(.plain)
                .taptionButtonFamilyLayoutNeutralHitTarget(
                    .compactStep,
                    visibleHeight: 34,
                    horizontalInset: 5
                )
                .padding(.top, 83)
                .padding(.trailing, 6)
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
            HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                frameStepButton(
                    title: "\u{2212}",
                    accessibilityLabel: localized(title) + ", "
                        + localized(AppUIStrings.settingsSliderDecreaseAccessibilityTitle),
                    accessibilityID: side == .beforeEditPoint
                        ? "button.clip_transition.before.decrease"
                        : "button.clip_transition.after.decrease",
                    isEnabled: value > 0
                ) {
                    onSetSideFrames(side, max(0, value - 1))
                }
                Text(verbatim: "\(value) F")
                    .font(TaptionTypographyMetrics.timecodeFont(
                        size: TaptionTypographyMetrics.buttonFontSize,
                        weight: .bold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                frameStepButton(
                    title: "+",
                    accessibilityLabel: localized(title) + ", "
                        + localized(AppUIStrings.settingsSliderIncreaseAccessibilityTitle),
                    accessibilityID: side == .beforeEditPoint
                        ? "button.clip_transition.before.increase"
                        : "button.clip_transition.after.increase",
                    isEnabled: value < max(0, presentation.maximumDurationFrames)
                ) {
                    onSetSideFrames(side, value + 1)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(
                side == .beforeEditPoint
                    ? "stepper.clip_transition.before"
                    : "stepper.clip_transition.after"
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// compactStep family: 36 pt visible box, 44 pt finger target.
    private func frameStepButton(
        title: String,
        accessibilityLabel: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold,
                    design: .monospaced
                ))
                .foregroundStyle(
                    isEnabled
                        ? editorInterfaceSettings.palette.primaryText
                        : editorInterfaceSettings.palette.mutedText
                )
                .frame(
                    width: TaptionButtonFamily.compactStep.metrics.visibleHeight,
                    height: TaptionButtonFamily.compactStep.metrics.visibleHeight
                )
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
        }
        .buttonStyle(.plain)
        .taptionButtonFamilyHitTarget(.compactStep)
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityID)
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
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .medium
                ))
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
            SettingsPopupSegmentedControl(
                selection: Binding(
                    get: { parameterValue(key) },
                    set: { onSetEffectParameter(key, $0) }
                ),
                options: options.map {
                    SettingsSegmentedOption(
                        value: $0.value,
                        title: localized($0.title),
                        id: $0.value
                    )
                },
                accessibilityID: "picker.clip_transition.\(key)"
            )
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
        .font(.system(
            size: TaptionTypographyMetrics.bodyFontSize,
            weight: .semibold
        ))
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

    private func effectSummary(_ kind: NLEClipTransition.Kind?) -> String {
        guard let kind else {
            return localized(AppUIStrings.clipTransitionNoneSummary)
        }
        let source: String
        switch kind {
        case .dissolve: source = AppUIStrings.clipTransitionCrossDissolveSummary
        case .dipToColor: source = AppUIStrings.clipTransitionDipToColorSummary
        case .linearWipe: source = AppUIStrings.clipTransitionLinearWipeSummary
        case .push: source = AppUIStrings.clipTransitionPushSummary
        case .slide: source = AppUIStrings.clipTransitionSlideSummary
        case .crossZoom: source = AppUIStrings.clipTransitionCrossZoomSummary
        case .blurDissolve: source = AppUIStrings.clipTransitionBlurDissolveSummary
        case .lumaFade: source = AppUIStrings.clipTransitionLumaFadeSummary
        case .circleIris: source = AppUIStrings.clipTransitionCircleIrisSummary
        default: source = AppUIStrings.clipTransitionNoneSummary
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

struct ClipTransitionEffectArtwork: View {
    let kind: NLEClipTransition.Kind?
    let parameters: [NLETransitionEffectParameter]
    let progress: Double

    var body: some View {
        GeometryReader { proxy in
            let value = min(1, max(0, progress))
            effectFrames(progress: value, size: proxy.size)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func effectFrames(progress rawProgress: Double, size: CGSize) -> some View {
        let progress = easedProgress(rawProgress)
        // The reference cards keep one large letter centered on a simple,
        // high-contrast A/B frame. Reusing the same pair makes each motion
        // directly comparable rather than disguising it with different art.
        let from = sampleFrame(
            "A",
            color: Color(red: 0.08, green: 0.10, blue: 0.14),
            ink: .white,
            size: size
        )
        let to = sampleFrame(
            "B",
            color: Color(red: 1.00, green: 0.35, blue: 0.59),
            ink: .black,
            size: size
        )
        if let kind {
            switch kind {
            case .dissolve:
                ZStack {
                    from
                    to.opacity(progress)
                }
            case .dipToColor:
                let midpoint = min(0.99, max(0.01, Double(parameter("midpoint")) ?? 0.5))
                let dipColor = parsedDipColor()
                ZStack {
                    dipColor
                    from.opacity(max(0, 1 - progress / midpoint))
                    to.opacity(max(0, (progress - midpoint) / (1 - midpoint)))
                }
            case .linearWipe:
                ZStack {
                    from
                    to.mask(wipeMask(progress: progress, size: size))
                }
            case .push:
                let motion = motionVector(size: size)
                ZStack {
                    from.offset(
                        x: motion.width * progress,
                        y: motion.height * progress
                    )
                    to.offset(
                        x: motion.width * (progress - 1),
                        y: motion.height * (progress - 1)
                    )
                }
            case .slide:
                let motion = motionVector(size: size)
                ZStack {
                    from
                    to.offset(
                        x: motion.width * (progress - 1),
                        y: motion.height * (progress - 1)
                    )
                }
            case .crossZoom:
                let amount = min(1, max(0, Double(parameter("zoomAmount")) ?? 0.2))
                let emphasis = parameter("emphasis")
                ZStack {
                    from
                        .scaleEffect(emphasis == "in" ? 1 : 1 + amount * progress)
                        .opacity(1 - progress)
                    to
                        .scaleEffect(emphasis == "out" ? 1 : 1 + amount * (1 - progress))
                        .opacity(progress)
                }
            case .blurDissolve:
                let strength = min(40, max(0, Double(parameter("blurStrength")) ?? 20))
                let radius = sin(.pi * progress) * strength * 0.45
                ZStack {
                    from
                        .blur(radius: radius)
                        .opacity(1 - progress)
                    to
                        .blur(radius: radius)
                        .opacity(progress)
                }
            case .lumaFade:
                ZStack {
                    from
                    to.mask(lumaMask(progress: progress, size: size))
                }
            case .circleIris:
                if progress <= 0 {
                    from
                } else if progress >= 1 {
                    to
                } else {
                    ZStack {
                        from
                        to.mask(irisMask(progress: progress, size: size))
                    }
                }
            default:
                progress < 0.5 ? from : to
            }
        } else {
            progress < 0.5 ? from : to
        }
    }

    private func sampleFrame(
        _ letter: String,
        color: Color,
        ink: Color,
        size: CGSize
    ) -> some View {
        ZStack {
            color
            Text(letter)
                .font(.system(
                    size: min(42, max(24, size.height * 0.58)),
                    weight: .heavy,
                    design: .rounded
                ))
                .foregroundStyle(ink)
        }
        .frame(width: size.width, height: size.height)
    }

    private func parameter(_ key: String) -> String {
        parameters.first(where: { $0.key == key })?.value ?? ""
    }

    private func parsedDipColor() -> Color {
        let components = parameter("color").split(separator: ",").compactMap {
            Double($0.trimmingCharacters(in: .whitespaces))
        }
        guard components.count == 4 else { return .black }
        return Color(
            .sRGB,
            red: min(1, max(0, components[0])),
            green: min(1, max(0, components[1])),
            blue: min(1, max(0, components[2])),
            opacity: min(1, max(0, components[3]))
        )
    }

    private func easedProgress(_ progress: Double) -> Double {
        parameter("easing") == "smooth"
            ? progress * progress * (3 - 2 * progress)
            : progress
    }

    private func motionVector(size: CGSize) -> CGSize {
        switch parameter("direction") {
        case "right": CGSize(width: size.width, height: 0)
        case "up": CGSize(width: 0, height: -size.height)
        case "down": CGSize(width: 0, height: size.height)
        default: CGSize(width: -size.width, height: 0)
        }
    }

    @ViewBuilder
    private func wipeMask(progress: Double, size: CGSize) -> some View {
        let fraction = parameter("reverse") == "true" ? 1 - progress : progress
        switch parameter("direction") {
        case "rightToLeft":
            Rectangle()
                .frame(width: size.width * fraction)
                .frame(width: size.width, height: size.height, alignment: .trailing)
        case "topToBottom":
            Rectangle()
                .frame(height: size.height * fraction)
                .frame(width: size.width, height: size.height, alignment: .top)
        case "bottomToTop":
            Rectangle()
                .frame(height: size.height * fraction)
                .frame(width: size.width, height: size.height, alignment: .bottom)
        default:
            Rectangle()
                .frame(width: size.width * fraction)
                .frame(width: size.width, height: size.height, alignment: .leading)
        }
    }

    private func lumaMask(progress: Double, size: CGSize) -> some View {
        let softness = min(1, max(0.001, Double(parameter("softness")) ?? 0.1))
        let darkFirst = parameter("order") == "darkToLight"
        let scale = (darkFirst ? -1.0 : 1.0) / softness
        let threshold = darkFirst ? progress : 1 - progress
        let opacity = { (luma: Double) -> Double in
            if progress <= 0 { return 0 }
            if progress >= 1 { return 1 }
            return min(1, max(0, 0.5 + (luma - threshold) * scale))
        }
        return ZStack {
            Color.white.opacity(opacity(0.10))
            Text("A")
                .font(.system(
                    size: min(42, max(24, size.height * 0.58)),
                    weight: .heavy,
                    design: .rounded
                ))
                .foregroundStyle(Color.white.opacity(opacity(1)))
        }
        .frame(width: size.width, height: size.height)
    }

    private func irisMask(progress: Double, size: CGSize) -> some View {
        let maximumRadius = max(1, hypot(size.width, size.height))
        let reverse = parameter("reverse") == "true"
        let radius = maximumRadius * CGFloat(reverse ? 1 - progress : progress)
        let softness = CGFloat(min(1, max(0, Double(parameter("softness")) ?? 0.02)))
        let feather = max(0.5, maximumRadius * softness)
        let inner = max(0, (radius - feather) / maximumRadius)
        let outer = min(1, (radius + feather) / maximumRadius)
        let centerX = min(1, max(0, Double(parameter("centerX")) ?? 0.5))
        // The video compositor uses a bottom-left CI coordinate origin.
        let centerY = 1 - min(1, max(0, Double(parameter("centerY")) ?? 0.5))
        return RadialGradient(
            stops: [
                .init(color: reverse ? .clear : .white, location: inner),
                .init(color: reverse ? .white : .clear, location: outer)
            ],
            center: UnitPoint(x: centerX, y: centerY),
            startRadius: 0,
            endRadius: maximumRadius
        )
        .frame(width: size.width, height: size.height)
    }
}
