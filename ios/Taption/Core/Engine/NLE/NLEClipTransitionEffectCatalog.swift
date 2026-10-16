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
        /// Rendered by `NLETransitionVideoCompositor` from the package frame plan.
        case compositedEffect
        case hardCut
    }

    enum TimelineMask: Equatable, Sendable {
        case bowtie
        case none
    }

    /// How strongly a Final Cut Pro mapping is supported. Every level is
    /// based on effect resources observed in FCPXML written by Final Cut Pro;
    /// none is a claim that Final Cut Pro renders the same pixels.
    enum FCPXMLMappingEvidence: String, Equatable, Sendable {
        /// Same name and uid in several independent Final Cut Pro exports.
        case observedInMultipleExports
        /// Same name and uid in one Final Cut Pro export.
        case observedInOneExport
        /// Observed built-in effect whose look is close but not identical.
        case observedApproximateLook
    }

    struct FCPXMLVideoEffect: Equatable, Sendable {
        let name: String
        let uid: String
        let importAliases: [String]
        let evidence: FCPXMLMappingEvidence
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
        let videoBlend: NLEClipTransitionEffectDefinition.VideoBlend =
            descriptor.videoStrategy == .linearCrossDissolve
                ? .linearCrossFade
                : .compositedEffect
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
            fcpxmlVideoEffect: fcpxmlVideoEffect(for: kind)
        )
    }

    /// Final Cut Pro built-in transition used when an effect has no justified
    /// mapping. Sources: ios/Reports/TRN015D/report.md.
    static let fcpxmlCrossDissolve = NLEClipTransitionEffectDefinition
        .FCPXMLVideoEffect(
            name: "Cross Dissolve",
            uid: "FxPlug:4731E73A-8DAC-4113-9A30-AE85B1761265",
            importAliases: [
                "Dissolve",
                "Cross Fade",
                "Standard Cross Fade"
            ],
            evidence: .observedInMultipleExports
        )

    /// Only mappings whose resource name and uid were observed in FCPXML
    /// written by Final Cut Pro are listed. Every other known effect exports
    /// as the Cross Dissolve substitute and is reported to the user.
    private static func fcpxmlVideoEffect(
        for kind: NLEClipTransition.Kind
    ) -> NLEClipTransitionEffectDefinition.FCPXMLVideoEffect? {
        switch kind {
        case .dissolve:
            return fcpxmlCrossDissolve
        case .push:
            return .init(
                name: "Push",
                uid: ".../Transitions.localized/Movements.localized/Push.localized/Push.motr",
                importAliases: [],
                evidence: .observedInOneExport
            )
        case .slide:
            return .init(
                name: "Slide",
                uid: "FxPlug:6AAB0D54-FCD8-4EBD-A62D-D352A5ED1648",
                importAliases: [],
                evidence: .observedInOneExport
            )
        case .blurDissolve:
            return .init(
                name: "Gaussian",
                uid: ".../Transitions.localized/Blurs.localized/Gaussian.localized/Gaussian.motr",
                importAliases: [],
                evidence: .observedApproximateLook
            )
        default:
            return nil
        }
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
