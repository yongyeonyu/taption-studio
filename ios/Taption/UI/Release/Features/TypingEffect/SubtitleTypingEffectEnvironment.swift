import SwiftUI

/// JAM1125A01: the project's typing-effect selection for the player overlays.
/// ContentView injects it, so the overlay needs no new initializer argument
/// in each video panel.
private struct SubtitleTypingEffectEnvironmentKey: EnvironmentKey {
    static let defaultValue = SubtitleTypingEffectSettings.empty
}

extension EnvironmentValues {
    var subtitleTypingEffect: SubtitleTypingEffectSettings {
        get { self[SubtitleTypingEffectEnvironmentKey.self] }
        set { self[SubtitleTypingEffectEnvironmentKey.self] = newValue }
    }
}
