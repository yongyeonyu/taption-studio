import SwiftUI

/// JAM1125A01: the one typing-effect settings popup. The editor row (double-tap
/// menu, speaker popup, VoiceOver) and the timeline segment's typewriter icon
/// all open this same content.
struct SubtitleTypingEffectSettingsMenuContent: View {
    let isEnabled: Bool
    let speed: Double
    let onAction: (SubtitleEditorRowContextAction) -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        if isEnabled {
            // TYPEFX1128 (owner 2026-11-28): the speeds are one stepped slider;
            // remove sits bottom-left and cancel bottom-right.
            SubtitleTypingEffectSpeedSlider(speed: speed, onCommit: onAction)
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                actionButton(.removeTypingEffect)
                Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {}
                    .accessibilityIdentifier("button.typing_effect_settings.cancel")
            }
        } else {
            actionButton(.addTypingEffect)
            Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {}
                .accessibilityIdentifier("button.typing_effect_settings.cancel")
        }
    }

    private func actionButton(_ action: SubtitleEditorRowContextAction) -> some View {
        Button(
            SubtitleEditorRowAccessibility.contextActionName(action, appUILocalization),
            role: action == .removeTypingEffect ? .destructive : nil
        ) {
            onAction(action)
        }
        .accessibilityIdentifier("button.typing_effect_settings.\(action.typingEffectSettingsIdentifier)")
    }
}

/// The four speed presets on one slider, slow at the left. The thumb moves
/// with the finger; the speed is committed once, on release, so it is one
/// Undo step.
private struct SubtitleTypingEffectSpeedSlider: View {
    let speed: Double
    let onCommit: (SubtitleEditorRowContextAction) -> Void
    @State private var draftIndex: Double
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(speed: Double, onCommit: @escaping (SubtitleEditorRowContextAction) -> Void) {
        self.speed = speed
        self.onCommit = onCommit
        _draftIndex = State(initialValue: Double(SubtitleTypingEffectSpeedSliderPolicy.index(forSpeed: speed)))
    }

    private var draftPreset: SubtitleTypingEffectSpeedPreset {
        SubtitleTypingEffectSpeedSliderPolicy.preset(atSliderValue: draftIndex)
    }

    private var slowName: String {
        SubtitleEditorRowAccessibility.typingEffectSpeedName(.slow, appUILocalization)
    }

    private var veryFastName: String {
        SubtitleEditorRowAccessibility.typingEffectSpeedName(.veryFast, appUILocalization)
    }

    private func commitIfReleased(_ editing: Bool) {
        guard !editing else { return }
        let preset = SubtitleTypingEffectSpeedSliderPolicy.preset(atSliderValue: draftIndex)
        draftIndex = Double(SubtitleTypingEffectSpeedSliderPolicy.index(of: preset))
        onCommit(.setTypingEffectSpeed(preset))
    }

    var body: some View {
        let presets = SubtitleTypingEffectSpeedPreset.allCases
        let title: String = appUILocalization.text(AppUIStrings.segmentContextMenuTypingEffectTitle)
        let valueName: String = SubtitleEditorRowAccessibility.typingEffectSpeedName(draftPreset, appUILocalization)
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(valueName)
                .font(TaptionPopupTextRole.action.font)
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .accessibilityHidden(true)
            Slider(
                value: $draftIndex,
                in: 0...Double(presets.count - 1),
                step: 1,
                label: { Text(title) },
                minimumValueLabel: { Text(slowName) },
                maximumValueLabel: { Text(veryFastName) },
                onEditingChanged: commitIfReleased
            )
            .tint(editorInterfaceSettings.palette.accentPrimary)
            .accessibilityLabel(title)
            .accessibilityValue(valueName)
            .accessibilityIdentifier("slider.typing_effect_settings.speed")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: speed) { _, newSpeed in
            draftIndex = Double(SubtitleTypingEffectSpeedSliderPolicy.index(forSpeed: newSpeed))
        }
    }
}

/// Slider positions 0...3 map to slow, normal, fast, very fast. A stored
/// speed that matches no preset shows at the nearest one.
nonisolated enum SubtitleTypingEffectSpeedSliderPolicy {
    static func index(of preset: SubtitleTypingEffectSpeedPreset) -> Int {
        SubtitleTypingEffectSpeedPreset.allCases.firstIndex(of: preset) ?? 1
    }

    static func index(forSpeed speed: Double) -> Int {
        let presets = SubtitleTypingEffectSpeedPreset.allCases
        let nearest = presets.min { abs($0.speed - speed) < abs($1.speed - speed) } ?? .normal
        return index(of: nearest)
    }

    static func preset(atSliderValue value: Double) -> SubtitleTypingEffectSpeedPreset {
        let presets = SubtitleTypingEffectSpeedPreset.allCases
        guard value.isFinite else { return .normal }
        let index = min(max(0, Int(value.rounded())), presets.count - 1)
        return presets[index]
    }
}

/// What the settings popup lists: turn the effect on, or turn it off and pick
/// one of the speeds. The speed is one value per project.
nonisolated enum SubtitleTypingEffectSettingsMenuPolicy {
    static func actions(isEnabled: Bool) -> [SubtitleEditorRowContextAction] {
        guard isEnabled else { return [.addTypingEffect] }
        return [.removeTypingEffect]
            + SubtitleTypingEffectSpeedPreset.allCases.map { .setTypingEffectSpeed($0) }
    }
}

extension SubtitleEditorRowContextAction {
    var typingEffectSettingsIdentifier: String {
        switch self {
        case .addTypingEffect: "add"
        case .removeTypingEffect: "remove"
        case .openTypingEffectSettings: "open"
        case .setTypingEffectSpeed(let preset): "speed_\(preset.rawValue)"
        case .splitAtPlayhead: "split"
        case .addMarker: "add_marker"
        case .deleteMarker: "delete_marker"
        case .removeEmphasis: "remove_emphasis"
        case .delete: "delete"
        }
    }
}
