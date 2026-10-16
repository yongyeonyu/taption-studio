import Foundation
import TaptionCoreEngine

nonisolated struct NLEClipTransitionFCPXMLResourcePlan: Equatable, Sendable {
    nonisolated struct VideoResource: Equatable, Sendable {
        let id: String
        /// First effect kind that uses this resource. Several kinds share the
        /// Cross Dissolve resource when they are exported as its substitute.
        let kind: NLEClipTransition.Kind
        let name: String
        let uid: String
    }

    let videoResources: [VideoResource]
    let videoResourceIDByKind: [NLEClipTransition.Kind: String]
    let audioResourceID: String?
}

/// Effects exported as a Final Cut Pro Cross Dissolve because no built-in
/// Final Cut Pro transition has a justified mapping.
nonisolated struct NLEClipTransitionFCPXMLSubstitutionSummary: Equatable, Sendable {
    let substitutedTransitionCount: Int
    /// Distinct substituted kinds in timeline order.
    let substitutedKinds: [NLEClipTransition.Kind]

    static let none = Self(substitutedTransitionCount: 0, substitutedKinds: [])
}

/// Focused FCPXML registration boundary for transition resource allocation,
/// import matching and the Cross Dissolve substitute for unmapped effects.
nonisolated enum NLEClipTransitionFCPXMLCodec {
    /// Final Cut Pro writes this name for the `FFAudioTransition` resource.
    static let audioCrossfadeName = "Audio Crossfade"

    nonisolated static func resourcePlan(
        overlaps: [NLEClipTransitionOverlap],
        firstResourceIndex: Int = 4
    ) -> NLEClipTransitionFCPXMLResourcePlan {
        var resources: [NLEClipTransitionFCPXMLResourcePlan.VideoResource] = []
        var idByUID: [String: String] = [:]
        var idByKind: [NLEClipTransition.Kind: String] = [:]
        for overlap in overlaps {
            let kind = overlap.transition.kind
            guard idByKind[kind] == nil,
                  let exported = exportedVideoEffect(for: kind) else {
                continue
            }
            if let existing = idByUID[exported.effect.uid] {
                idByKind[kind] = existing
                continue
            }
            let id = "r\(firstResourceIndex + resources.count)"
            resources.append(.init(
                id: id,
                kind: kind,
                name: exported.effect.name,
                uid: exported.effect.uid
            ))
            idByUID[exported.effect.uid] = id
            idByKind[kind] = id
        }
        let audioResourceID = overlaps.contains(where: {
            exportedVideoEffect(for: $0.transition.kind) != nil
                && NLEClipTransitionEffectCatalog.effectiveAudioMode(
                    for: $0.transition
                ) == .equalPower
        })
            ? "r\(firstResourceIndex + resources.count)"
            : nil
        return NLEClipTransitionFCPXMLResourcePlan(
            videoResources: resources,
            videoResourceIDByKind: idByKind,
            audioResourceID: audioResourceID
        )
    }

    /// The justified Final Cut Pro mapping, or nil when the effect exports as
    /// the Cross Dissolve substitute (or is an unknown future identity).
    nonisolated static func videoEffect(
        for kind: NLEClipTransition.Kind
    ) -> NLEClipTransitionEffectDefinition.FCPXMLVideoEffect? {
        NLEClipTransitionEffectCatalog.definition(for: kind)?.fcpxmlVideoEffect
    }

    /// The effect actually written for a projected overlap. Known effects
    /// without a justified mapping use Cross Dissolve and are reported as
    /// substituted. Unknown identities never project an overlap.
    nonisolated static func exportedVideoEffect(
        for kind: NLEClipTransition.Kind
    ) -> (effect: NLEClipTransitionEffectDefinition.FCPXMLVideoEffect,
          isSubstitute: Bool)? {
        guard NLEClipTransitionEffectCatalog.definition(for: kind) != nil else {
            return nil
        }
        if let mapped = videoEffect(for: kind) {
            return (mapped, false)
        }
        return (NLEClipTransitionEffectCatalog.fcpxmlCrossDissolve, true)
    }

    nonisolated static func substitutionSummary(
        overlaps: [NLEClipTransitionOverlap]
    ) -> NLEClipTransitionFCPXMLSubstitutionSummary {
        var count = 0
        var kinds: [NLEClipTransition.Kind] = []
        for overlap in overlaps {
            let kind = overlap.transition.kind
            guard exportedVideoEffect(for: kind)?.isSubstitute == true else {
                continue
            }
            count += 1
            if !kinds.contains(kind) { kinds.append(kind) }
        }
        return NLEClipTransitionFCPXMLSubstitutionSummary(
            substitutedTransitionCount: count,
            substitutedKinds: kinds
        )
    }

    nonisolated static func kind(
        matchingVideoEffectName name: String?
    ) -> NLEClipTransition.Kind? {
        let normalized = normalize(name)
        guard !normalized.isEmpty else { return nil }
        if let exact = NLEClipTransitionEffectCatalog.allDefinitions.first(
            where: { normalize($0.fcpxmlVideoEffect?.name) == normalized }
        ) {
            return exact.kind
        }
        return NLEClipTransitionEffectCatalog.allDefinitions.first {
            definition in
            definition.fcpxmlVideoEffect?.importAliases.contains {
                normalized == normalize($0)
            } == true
        }?.kind
    }

    nonisolated static func hasSupportedAudioCrossfade(
        named name: String?
    ) -> Bool {
        let normalized = normalize(name)
        return [
            "crossfade",
            "cross fade",
            "audio crossfade",
            "ffaudiotransition"
        ].contains(normalized)
    }

    nonisolated static func exportsEqualPowerAudio(
        for transition: NLEClipTransition
    ) -> Bool {
        NLEClipTransitionEffectCatalog.effectiveAudioMode(
            for: transition
        ) == .equalPower
    }

    private nonisolated static func normalize(_ value: String?) -> String {
        value?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() ?? ""
    }
}
