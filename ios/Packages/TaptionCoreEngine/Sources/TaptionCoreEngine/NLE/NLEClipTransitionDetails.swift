import Foundation

/// One open, round-trippable effect parameter.
///
/// Values use a locale-independent wire string so a newer producer can add a
/// parameter without making an older Taption build discard it. The effect
/// dispatch owns parsing and validation for keys it executes.
@frozen
public struct NLETransitionEffectParameter: Codable, Equatable, Hashable, Sendable {
    public let key: String
    public let value: String

    public init?(key: String, value: String) {
        guard !key.isEmpty else { return nil }
        self.key = key
        self.value = value
    }
}

/// Versioned extension data for a frozen `NLEClipTransition` value.
///
/// The ordered clip pair and effect kind make stale records fail closed. A
/// missing record is not an error: it derives the exact legacy centered split.
/// Unknown schema versions and parameters remain Codable but are not executed.
@frozen
public struct NLEClipTransitionDetails: Codable, Equatable, Hashable, Sendable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let pair: NLEClipTransitionPair
    public let kind: NLEClipTransition.Kind
    public let framesBeforeEditPoint: Int
    public let framesAfterEditPoint: Int
    public let parameters: [NLETransitionEffectParameter]

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        pair: NLEClipTransitionPair,
        kind: NLEClipTransition.Kind,
        framesBeforeEditPoint: Int,
        framesAfterEditPoint: Int,
        parameters: [NLETransitionEffectParameter] = []
    ) {
        self.schemaVersion = schemaVersion
        self.pair = pair
        self.kind = kind
        self.framesBeforeEditPoint = framesBeforeEditPoint
        self.framesAfterEditPoint = framesAfterEditPoint
        self.parameters = parameters
    }

    public static func legacyCentered(
        for transition: NLEClipTransition
    ) -> Self {
        let before = max(0, transition.durationFrames) / 2
        return Self(
            pair: transition.pair,
            kind: transition.kind,
            framesBeforeEditPoint: before,
            framesAfterEditPoint: max(0, transition.durationFrames) - before
        )
    }

    public var durationFrames: Int? {
        guard framesBeforeEditPoint >= 0, framesAfterEditPoint >= 0 else {
            return nil
        }
        let (sum, overflow) = framesBeforeEditPoint.addingReportingOverflow(
            framesAfterEditPoint
        )
        return overflow ? nil : sum
    }

    public func isExecutable(for transition: NLEClipTransition) -> Bool {
        guard schemaVersion == Self.currentSchemaVersion,
              pair == transition.pair,
              kind == transition.kind,
              durationFrames == transition.durationFrames else {
            return false
        }
        var keys = Set<String>()
        return parameters.allSatisfy { keys.insert($0.key).inserted }
    }

    public func parameterValue(for key: String) -> String? {
        guard !key.isEmpty else { return nil }
        var match: String?
        for parameter in parameters where parameter.key == key {
            guard match == nil else { return nil }
            match = parameter.value
        }
        return match
    }

    public func replacing(
        kind: NLEClipTransition.Kind? = nil,
        framesBeforeEditPoint: Int? = nil,
        framesAfterEditPoint: Int? = nil,
        parameters: [NLETransitionEffectParameter]? = nil
    ) -> Self {
        Self(
            schemaVersion: Self.currentSchemaVersion,
            pair: pair,
            kind: kind ?? self.kind,
            framesBeforeEditPoint: framesBeforeEditPoint
                ?? self.framesBeforeEditPoint,
            framesAfterEditPoint: framesAfterEditPoint
                ?? self.framesAfterEditPoint,
            parameters: parameters ?? self.parameters
        )
    }
}

/// Immutable resolution consumed by projection and rendering.
@frozen
public struct NLEResolvedClipTransitionDetails: Equatable, Hashable, Sendable {
    public let details: NLEClipTransitionDetails
    public let usesLegacyCenteredFallback: Bool
    public let isExecutable: Bool

    public init(
        details: NLEClipTransitionDetails,
        usesLegacyCenteredFallback: Bool,
        isExecutable: Bool
    ) {
        self.details = details
        self.usesLegacyCenteredFallback = usesLegacyCenteredFallback
        self.isExecutable = isExecutable
    }
}

public enum NLEClipTransitionDetailsResolver {
    /// Builds the canonical pair index without discarding malformed duplicate
    /// records. Missing details remain valid because legacy projects derive a
    /// centered placement at execution time. Unknown schemas and parameters
    /// also remain indexed so they can round-trip while rendering fail-closed.
    public static func validatedIndex(
        _ details: [NLEClipTransitionDetails],
        matching transitions: [NLEClipTransition]
    ) -> [NLEClipTransitionPair: NLEClipTransitionDetails]? {
        var transitionByPair: [NLEClipTransitionPair: NLEClipTransition] = [:]
        transitionByPair.reserveCapacity(transitions.count)
        for transition in transitions {
            guard transitionByPair.updateValue(
                transition,
                forKey: transition.pair
            ) == nil else {
                return nil
            }
        }

        var detailsByPair: [
            NLEClipTransitionPair: NLEClipTransitionDetails
        ] = [:]
        detailsByPair.reserveCapacity(details.count)
        for detail in details {
            guard let transition = transitionByPair[detail.pair],
                  detail.kind == transition.kind,
                  detailsByPair.updateValue(
                      detail,
                      forKey: detail.pair
                  ) == nil else {
                return nil
            }
        }
        return detailsByPair
    }

    /// Returns an execution-only index. Invalid raw collections are represented
    /// by non-executable records for every transition instead of falling back
    /// to a centered legacy dissolve. Callers must retain the original array
    /// separately when round-trip preservation is required.
    public static func failClosedExecutionIndex(
        _ details: [NLEClipTransitionDetails],
        matching transitions: [NLEClipTransition]
    ) -> [NLEClipTransitionPair: NLEClipTransitionDetails] {
        if let validated = validatedIndex(details, matching: transitions) {
            return validated
        }

        var invalidByPair: [
            NLEClipTransitionPair: NLEClipTransitionDetails
        ] = [:]
        invalidByPair.reserveCapacity(transitions.count)
        for transition in transitions where invalidByPair[transition.pair] == nil {
            let legacy = NLEClipTransitionDetails.legacyCentered(for: transition)
            invalidByPair[transition.pair] = NLEClipTransitionDetails(
                schemaVersion: -1,
                pair: transition.pair,
                kind: transition.kind,
                framesBeforeEditPoint: legacy.framesBeforeEditPoint,
                framesAfterEditPoint: legacy.framesAfterEditPoint
            )
        }
        return invalidByPair
    }

    public static func resolve(
        _ details: NLEClipTransitionDetails?,
        for transition: NLEClipTransition
    ) -> NLEResolvedClipTransitionDetails {
        guard let details else {
            return NLEResolvedClipTransitionDetails(
                details: .legacyCentered(for: transition),
                usesLegacyCenteredFallback: true,
                isExecutable: true
            )
        }
        return NLEResolvedClipTransitionDetails(
            details: details,
            usesLegacyCenteredFallback: false,
            isExecutable: details.isExecutable(for: transition)
        )
    }
}
