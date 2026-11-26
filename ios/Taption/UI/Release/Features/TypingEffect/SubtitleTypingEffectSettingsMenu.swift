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
        let actions = SubtitleTypingEffectSettingsMenuPolicy.actions(isEnabled: isEnabled)
        let current = SubtitleTypingEffectSpeedPreset.matching(speed)
        ForEach(actions, id: \.typingEffectSettingsIdentifier) { action in
            let title = SubtitleEditorRowAccessibility.contextActionName(action, appUILocalization)
            Button {
                onAction(action)
            } label: {
                if case .setTypingEffectSpeed(let preset) = action, preset == current {
                    Label(title, systemImage: "checkmark")
                } else {
                    Text(title)
                }
            }
            .accessibilityAddTraits(isSelectedSpeed(action, current: current) ? .isSelected : [])
            .accessibilityIdentifier("button.typing_effect_settings.\(action.typingEffectSettingsIdentifier)")
        }
        Button(appUILocalization.text(AppUIStrings.markerMemoCancelTitle), role: .cancel) {}
    }

    private func isSelectedSpeed(
        _ action: SubtitleEditorRowContextAction,
        current: SubtitleTypingEffectSpeedPreset?
    ) -> Bool {
        if case .setTypingEffectSpeed(let preset) = action { return preset == current }
        return false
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
        case .delete: "delete"
        }
    }
}
