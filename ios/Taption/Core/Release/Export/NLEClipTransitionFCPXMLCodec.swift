import Foundation
import TaptionCoreEngine

nonisolated struct NLEClipTransitionFCPXMLResourcePlan: Equatable, Sendable {
    nonisolated struct VideoResource: Equatable, Sendable {
        let id: String
        let kind: NLEClipTransition.Kind
        let name: String
        let uid: String
    }

    let videoResources: [VideoResource]
    let audioResourceID: String?

    var videoResourceIDByKind: [NLEClipTransition.Kind: String] {
        Dictionary(
            uniqueKeysWithValues: videoResources.map { ($0.kind, $0.id) }
        )
    }
}

/// Focused FCPXML registration boundary for transition resource allocation,
/// import matching and unsupported-effect fallback.
nonisolated enum NLEClipTransitionFCPXMLCodec {
    nonisolated static func resourcePlan(
        overlaps: [NLEClipTransitionOverlap],
        firstResourceIndex: Int = 4
    ) -> NLEClipTransitionFCPXMLResourcePlan {
        var seen: Set<NLEClipTransition.Kind> = []
        let kinds = overlaps.compactMap { overlap -> NLEClipTransition.Kind? in
            let kind = overlap.transition.kind
            guard !seen.contains(kind),
                  videoEffect(for: kind) != nil else {
                return nil
            }
            seen.insert(kind)
            return kind
        }
        let videoResources = kinds.enumerated().compactMap {
            offset, kind -> NLEClipTransitionFCPXMLResourcePlan.VideoResource? in
            guard let effect = videoEffect(for: kind) else {
                return nil
            }
            return .init(
                id: "r\(firstResourceIndex + offset)",
                kind: kind,
                name: effect.name,
                uid: effect.uid
            )
        }
        let audioResourceID = overlaps.contains(where: {
            NLEClipTransitionEffectCatalog.effectiveAudioMode(
                for: $0.transition
            ) == .equalPower
        })
            ? "r\(firstResourceIndex + videoResources.count)"
            : nil
        return NLEClipTransitionFCPXMLResourcePlan(
            videoResources: videoResources,
            audioResourceID: audioResourceID
        )
    }

    nonisolated static func videoEffect(
        for kind: NLEClipTransition.Kind
    ) -> NLEClipTransitionEffectDefinition.FCPXMLVideoEffect? {
        NLEClipTransitionEffectCatalog.definition(for: kind)?.fcpxmlVideoEffect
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
        return ["crossfade", "cross fade", "ffaudiotransition"]
            .contains(normalized)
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
