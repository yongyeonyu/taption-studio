import SwiftUI

/// EMPHDS1213: the project's emphasis for the player overlay raster.
private struct SubtitleEmphasisEnvironmentKey: EnvironmentKey {
    static let defaultValue = SubtitleEmphasis.empty
}

extension EnvironmentValues {
    var subtitleEmphasis: SubtitleEmphasis {
        get { self[SubtitleEmphasisEnvironmentKey.self] }
        set { self[SubtitleEmphasisEnvironmentKey.self] = newValue }
    }
}

/// Injects the typing effect and emphasis in ONE modifier, so ContentView's
/// environment chain stays as long as it was with the typing effect alone
/// (device main-stack budget).
struct SubtitleTextLayersEnvironment: ViewModifier {
    let typingEffect: SubtitleTypingEffectSettings
    let emphasis: SubtitleEmphasis

    func body(content: Content) -> some View {
        content
            .environment(\.subtitleTypingEffect, typingEffect)
            .environment(\.subtitleEmphasis, emphasis)
    }
}
