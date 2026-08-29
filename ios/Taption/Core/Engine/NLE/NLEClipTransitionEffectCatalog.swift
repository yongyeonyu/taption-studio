import Foundation
import TaptionCoreEngine

/// App-side capabilities for one package transition kind.
///
/// The package planner deliberately owns only ordered pairs and exact frame
/// overlap. Media rendering, timeline presentation and external interchange
/// stay in the app, but must resolve through this one exhaustive catalog so a
/// newly added kind cannot silently inherit dissolve behavior.
nonisolated struct NLEClipTransitionEffectDefinition: Equatable, Sendable {
    enum VideoBlend: Equatable, Sendable {
        case linearCrossFade
        case hardCut
    }

    enum TimelineMask: Equatable, Sendable {
        case bowtie
        case none
    }

    struct FCPXMLVideoEffect: Equatable, Sendable {
        let name: String
        let uid: String
        let importAliases: [String]
    }

    let kind: NLEClipTransition.Kind
    let videoBlend: VideoBlend
    let timelineMask: TimelineMask
    let supportsEqualPowerAudio: Bool
    let fcpxmlVideoEffect: FCPXMLVideoEffect?
}

nonisolated enum NLEClipTransitionEffectCatalog {
    static var allDefinitions: [NLEClipTransitionEffectDefinition] {
        NLEClipTransition.Kind.allCases.compactMap(definition(for:))
    }

    /// Known package identities must register their media, timeline and
    /// interchange behavior here. Unknown future identities intentionally
    /// return `nil` so the deterministic fallback can preserve them as cuts.
    static func definition(
        for kind: NLEClipTransition.Kind
    ) -> NLEClipTransitionEffectDefinition? {
        // Media and timeline behavior are package-owned. This adapter only
        // translates the package dispatch into app-local FCPXML metadata.
        guard let descriptor = NLETransitionEffectDispatch.effectDescriptor(
            for: kind
        ) else { return nil }
        let videoBlend: NLEClipTransitionEffectDefinition.VideoBlend
        switch descriptor.videoStrategy {
        case .linearCrossDissolve:
            videoBlend = .linearCrossFade
        default:
            videoBlend = .hardCut
        }
        let timelineMask: NLEClipTransitionEffectDefinition.TimelineMask
        switch descriptor.timelineMask.style {
        case .bowtie:
            timelineMask = .bowtie
        case .none:
            timelineMask = .none
        }
        return NLEClipTransitionEffectDefinition(
            kind: kind,
            videoBlend: videoBlend,
            timelineMask: timelineMask,
            supportsEqualPowerAudio: descriptor.supportsEqualPowerAudio,
            fcpxmlVideoEffect: kind == .dissolve
                ? .init(
                    name: "Cross Dissolve",
                    uid: ".../Transitions.localized/Dissolves.localized/Cross Dissolve.localized/Cross Dissolve.motr",
                    importAliases: [
                        "Dissolve",
                        "Cross Fade",
                        "Standard Cross Fade"
                    ]
                )
                : nil
        )
    }

    /// Unknown future identities remain persisted but use a deterministic
    /// hard-cut/no-audio rendering policy in this app version.
    static func renderingDefinition(
        for kind: NLEClipTransition.Kind
    ) -> NLEClipTransitionEffectDefinition {
        definition(for: kind) ?? NLEClipTransitionEffectDefinition(
            kind: kind,
            videoBlend: .hardCut,
            timelineMask: .none,
            supportsEqualPowerAudio: false,
            fcpxmlVideoEffect: nil
        )
    }

    /// Resolves persisted audio identity through the selected effect's
    /// capability. Unknown audio identities and effects that do not opt in to
    /// equal-power mixing deterministically fall back to the hard-cut audio
    /// policy used by `.none`.
    static func effectiveAudioMode(
        for transition: NLEClipTransition
    ) -> NLEClipTransition.AudioMode {
        let definition = renderingDefinition(for: transition.kind)
        guard definition.supportsEqualPowerAudio,
              transition.audioMode == .equalPower else {
            return .none
        }
        return .equalPower
    }

}
