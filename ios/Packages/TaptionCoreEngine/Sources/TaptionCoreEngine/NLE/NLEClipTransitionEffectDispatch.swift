import Foundation

/// The media-independent blend selected by a transition effect.
///
/// The application maps these values to AVFoundation instructions. Keeping
/// the choice in the core package makes playback, export and timeline
/// consumers use the same effect identity without importing a media
/// framework into the engine.
@frozen
public enum NLETransitionVideoBlend: String, Codable, Equatable, Sendable {
    case hardCut
    case linearCrossDissolve
}

/// The audio envelope selected by a transition effect.
@frozen
public enum NLETransitionAudioCurve: String, Codable, Equatable, Sendable {
    case none
    case equalPower
}

/// The timeline decoration selected by a transition effect.
@frozen
public enum NLETransitionTimelineMask: String, Codable, Equatable, Sendable {
    case none
    case bowtie
}

/// Geometry and paint policy for a transition's timeline surface.
///
/// The coordinates are normalized to the transition segment. A consumer may
/// therefore use the same plan for iPad, iPhone and every timeline zoom. The
/// dissolve mask intentionally covers the complete segment height; the
/// centered bowtie is an affordance layered on top of that mask.
@frozen
public struct NLETransitionTimelineMaskPlan: Codable, Equatable, Sendable {
    public let style: NLETransitionTimelineMask
    public let fillOpacity: Double
    public let fillsWholeSegment: Bool
    public let bowtieCenterX: Double
    public let bowtieCenterY: Double
    public let bowtieRelativeSize: Double

    public init(
        style: NLETransitionTimelineMask,
        fillOpacity: Double,
        fillsWholeSegment: Bool,
        bowtieCenterX: Double = 0.5,
        bowtieCenterY: Double = 0.5,
        bowtieRelativeSize: Double = 0.5
    ) {
        self.style = style
        self.fillOpacity = min(1, max(0, fillOpacity.isFinite ? fillOpacity : 0))
        self.fillsWholeSegment = fillsWholeSegment
        self.bowtieCenterX = min(1, max(0, bowtieCenterX.isFinite ? bowtieCenterX : 0.5))
        self.bowtieCenterY = min(1, max(0, bowtieCenterY.isFinite ? bowtieCenterY : 0.5))
        self.bowtieRelativeSize = min(1, max(0, bowtieRelativeSize.isFinite ? bowtieRelativeSize : 0))
    }

    public static let none = Self(
        style: .none,
        fillOpacity: 0,
        fillsWholeSegment: false,
        bowtieRelativeSize: 0
    )

    /// The dissolve presentation contract: 50% colored overlay over the
    /// entire overlap and a centered bowtie affordance.
    public static let fullHeightBowtie = Self(
        style: .bowtie,
        fillOpacity: 0.5,
        fillsWholeSegment: true,
        bowtieCenterX: 0.5,
        bowtieCenterY: 0.5,
        bowtieRelativeSize: 0.5
    )
}

/// Package-facing capabilities for one persisted transition identity.
///
/// New effects can register another definition without changing the project
/// schema: `NLEClipTransition.Kind` remains a forward-compatible raw value.
@frozen
public struct NLEPackagedTransitionEffectDefinition: Equatable, Sendable {
    public let kind: NLEClipTransition.Kind
    public let videoBlend: NLETransitionVideoBlend
    public let audioCurve: NLETransitionAudioCurve
    public let timelineMask: NLETransitionTimelineMaskPlan
    public let supportsEqualPowerAudio: Bool

    public init(
        kind: NLEClipTransition.Kind,
        videoBlend: NLETransitionVideoBlend,
        audioCurve: NLETransitionAudioCurve,
        timelineMask: NLETransitionTimelineMaskPlan,
        supportsEqualPowerAudio: Bool
    ) {
        self.kind = kind
        self.videoBlend = videoBlend
        self.audioCurve = audioCurve
        self.timelineMask = timelineMask
        self.supportsEqualPowerAudio = supportsEqualPowerAudio
    }

    public static let dissolve = Self(
        kind: .dissolve,
        videoBlend: .linearCrossDissolve,
        audioCurve: .equalPower,
        timelineMask: .fullHeightBowtie,
        supportsEqualPowerAudio: true
    )

    public static func hardCut(for kind: NLEClipTransition.Kind) -> Self {
        Self(
            kind: kind,
            videoBlend: .hardCut,
            audioCurve: .none,
            timelineMask: .none,
            supportsEqualPowerAudio: false
        )
    }
}

/// One exact frame of the shared A/B video and audio plan.
@frozen
public struct NLETransitionABFramePlan: Equatable, Sendable {
    public let frameOffset: Int
    public let durationFrames: Int
    public let progress: Double
    public let leftVideoOpacity: Double
    public let rightVideoOpacity: Double
    public let leftAudioGain: Double
    public let rightAudioGain: Double

    public init(
        frameOffset: Int,
        durationFrames: Int,
        progress: Double,
        leftVideoOpacity: Double,
        rightVideoOpacity: Double,
        leftAudioGain: Double,
        rightAudioGain: Double
    ) {
        self.frameOffset = frameOffset
        self.durationFrames = durationFrames
        self.progress = progress
        self.leftVideoOpacity = leftVideoOpacity
        self.rightVideoOpacity = rightVideoOpacity
        self.leftAudioGain = leftAudioGain
        self.rightAudioGain = rightAudioGain
    }
}

/// Immutable media plan for one projected transition overlap.
///
/// `leftClipID` and `rightClipID` are the A/B identities. The app adapter owns
/// track allocation and turns each sampled frame into AVVideoComposition and
/// AVAudioMix ramps.
@frozen
public struct NLETransitionABMediaPlan: Equatable, Sendable {
    public let transition: NLEClipTransition
    public let leftClipID: String
    public let rightClipID: String
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int
    public let editPointFrame: Int
    public let effect: NLEPackagedTransitionEffectDefinition

    public init(
        transition: NLEClipTransition,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        editPointFrame: Int,
        effect: NLEPackagedTransitionEffectDefinition
    ) {
        self.transition = transition
        self.leftClipID = transition.leftClipID
        self.rightClipID = transition.rightClipID
        self.timelineStartFrame = timelineStartFrame
        self.timelineEndFrame = max(timelineStartFrame, timelineEndFrame)
        self.editPointFrame = editPointFrame
        self.effect = effect
    }

    public var durationFrames: Int {
        max(0, timelineEndFrame - timelineStartFrame)
    }

    public func frame(atOffset offset: Int) -> NLETransitionABFramePlan {
        NLETransitionEffectDispatch.framePlan(
            effect: effect,
            audioMode: transition.audioMode,
            frameOffset: offset,
            durationFrames: durationFrames
        )
    }
}

/// Single dispatch point for transition identity, presentation and media
/// strategy. It deliberately consumes the package projection and returns
/// value types only, so all consumers can share it without shared mutable
/// renderer state.
public enum NLETransitionEffectDispatch {
    public static var allDefinitions: [NLEPackagedTransitionEffectDefinition] {
        NLEClipTransition.Kind.allCases.compactMap { definition(for: $0) }
    }

    public static func definition(
        for kind: NLEClipTransition.Kind
    ) -> NLEPackagedTransitionEffectDefinition? {
        switch kind {
        case .dissolve:
            return .dissolve
        case .dipToColor, .linearWipe, .push, .slide, .crossZoom,
             .blurDissolve, .lumaFade, .circleIris, .reveal, .splitWipe,
             .boxIris, .diagonalWipe:
            // Legacy consumers understand only opacity-based dissolve. Keep
            // every newer known effect fail-closed until they consume the
            // descriptor API below.
            return .hardCut(for: kind)
        default:
            return nil
        }
    }

    public static func renderingDefinition(
        for kind: NLEClipTransition.Kind
    ) -> NLEPackagedTransitionEffectDefinition {
        definition(for: kind) ?? .hardCut(for: kind)
    }

    public static func mediaPlan(
        for overlap: NLEClipTransitionOverlap
    ) -> NLETransitionABMediaPlan {
        NLETransitionABMediaPlan(
            transition: overlap.transition,
            timelineStartFrame: overlap.timelineStartFrame,
            timelineEndFrame: overlap.timelineEndFrame,
            editPointFrame: overlap.editPointFrame,
            effect: renderingDefinition(for: overlap.transition.kind)
        )
    }

    public static func framePlan(
        effect: NLEPackagedTransitionEffectDefinition,
        audioMode: NLEClipTransition.AudioMode,
        frameOffset: Int,
        durationFrames: Int
    ) -> NLETransitionABFramePlan {
        let duration = max(0, durationFrames)
        let clampedOffset = duration == 0
            ? 0
            : min(max(0, frameOffset), max(0, duration - 1))
        let progress: Double
        if duration <= 1 {
            // An imported one-frame dissolve is a midpoint, not an arbitrary
            // first/last endpoint.
            progress = duration == 0 ? 0 : 0.5
        } else {
            progress = Double(clampedOffset) / Double(duration - 1)
        }

        let video: (Double, Double)
        switch effect.videoBlend {
        case .linearCrossDissolve:
            video = (1 - progress, progress)
        case .hardCut:
            video = progress < 0.5 ? (1, 0) : (0, 1)
        }

        let audio: (Double, Double)
        if effect.audioCurve == .equalPower,
           effect.supportsEqualPowerAudio,
           audioMode == .equalPower {
            audio = (
                cos(.pi * 0.5 * progress),
                sin(.pi * 0.5 * progress)
            )
        } else {
            audio = (1, 1)
        }
        return NLETransitionABFramePlan(
            frameOffset: clampedOffset,
            durationFrames: duration,
            progress: progress,
            leftVideoOpacity: video.0,
            rightVideoOpacity: video.1,
            leftAudioGain: audio.0,
            rightAudioGain: audio.1
        )
    }
}

/// Open video strategy identity for the complete effect renderer.
@frozen
public struct NLETransitionVideoStrategy: RawRepresentable, Codable,
    Equatable, Hashable, Sendable {
    public let rawValue: String

    public static let hardCut = Self(uncheckedRawValue: "hardCut")
    public static let linearCrossDissolve = Self(uncheckedRawValue: "linearCrossDissolve")
    public static let dipToColor = Self(uncheckedRawValue: "dipToColor")
    public static let linearWipe = Self(uncheckedRawValue: "linearWipe")
    public static let push = Self(uncheckedRawValue: "push")
    public static let slide = Self(uncheckedRawValue: "slide")
    public static let crossZoom = Self(uncheckedRawValue: "crossZoom")
    public static let blurDissolve = Self(uncheckedRawValue: "blurDissolve")
    public static let lumaFade = Self(uncheckedRawValue: "lumaFade")
    public static let circleIris = Self(uncheckedRawValue: "circleIris")
    public static let reveal = Self(uncheckedRawValue: "reveal")
    public static let splitWipe = Self(uncheckedRawValue: "splitWipe")
    public static let boxIris = Self(uncheckedRawValue: "boxIris")
    public static let diagonalWipe = Self(uncheckedRawValue: "diagonalWipe")

    public init?(rawValue: String) {
        guard !rawValue.isEmpty else { return nil }
        self.rawValue = rawValue
    }

    private init(uncheckedRawValue: String) {
        rawValue = uncheckedRawValue
    }
}

/// Package-owned immutable definition consumed by preview, player and export.
public struct NLETransitionEffectDescriptor: Equatable, Sendable {
    public let kind: NLEClipTransition.Kind
    public let videoStrategy: NLETransitionVideoStrategy
    public let timelineMask: NLETransitionTimelineMaskPlan
    public let supportsEqualPowerAudio: Bool
    public let allowedParameterKeys: [String]
    public let defaultParameters: [NLETransitionEffectParameter]

    public init(
        kind: NLEClipTransition.Kind,
        videoStrategy: NLETransitionVideoStrategy,
        timelineMask: NLETransitionTimelineMaskPlan,
        supportsEqualPowerAudio: Bool,
        allowedParameterKeys: [String],
        defaultParameters: [NLETransitionEffectParameter]
    ) {
        self.kind = kind
        self.videoStrategy = videoStrategy
        self.timelineMask = timelineMask
        self.supportsEqualPowerAudio = supportsEqualPowerAudio
        self.allowedParameterKeys = allowedParameterKeys
        self.defaultParameters = defaultParameters
    }
}

public extension NLETransitionEffectDispatch {
    static var allEffectDescriptors: [NLETransitionEffectDescriptor] {
        NLEClipTransition.Kind.allCases.compactMap(effectDescriptor(for:))
    }

    static func effectDescriptor(
        for kind: NLEClipTransition.Kind
    ) -> NLETransitionEffectDescriptor? {
        switch kind {
        case .dissolve:
            return descriptor(kind, .linearCrossDissolve, [
                parameter("easing", "linear")
            ])
        case .dipToColor:
            return descriptor(kind, .dipToColor, [
                parameter("color", "0,0,0,1"),
                parameter("midpoint", "0.5")
            ])
        case .linearWipe:
            return descriptor(kind, .linearWipe, [
                parameter("direction", "leftToRight"),
                parameter("reverse", "false"),
                parameter("softness", "0")
            ])
        case .push:
            return descriptor(kind, .push, [
                parameter("direction", "left"),
                parameter("easing", "smooth")
            ])
        case .slide:
            return descriptor(kind, .slide, [
                parameter("direction", "left"),
                parameter("easing", "smooth")
            ])
        case .crossZoom:
            return descriptor(kind, .crossZoom, [
                parameter("zoomAmount", "0.2"),
                parameter("emphasis", "both"),
                parameter("easing", "smooth")
            ])
        case .blurDissolve:
            return descriptor(kind, .blurDissolve, [
                parameter("blurStrength", "20")
            ])
        case .lumaFade:
            return descriptor(kind, .lumaFade, [
                parameter("order", "lightToDark"),
                parameter("softness", "0.1")
            ])
        case .circleIris:
            return descriptor(kind, .circleIris, [
                parameter("centerX", "0.5"),
                parameter("centerY", "0.5"),
                parameter("reverse", "false"),
                parameter("softness", "0.02")
            ])
        case .reveal:
            return descriptor(kind, .reveal, [
                parameter("direction", "left"),
                parameter("easing", "smooth")
            ])
        case .splitWipe:
            return descriptor(kind, .splitWipe, [
                parameter("orientation", "vertical"),
                parameter("reverse", "false"),
                parameter("softness", "0")
            ])
        case .boxIris:
            return descriptor(kind, .boxIris, [
                parameter("centerX", "0.5"),
                parameter("centerY", "0.5"),
                parameter("reverse", "false")
            ])
        case .diagonalWipe:
            return descriptor(kind, .diagonalWipe, [
                parameter("direction", "topLeftToBottomRight"),
                parameter("softness", "0")
            ])
        default:
            return nil
        }
    }

    /// Returns a deterministic complete parameter set. Unknown keys,
    /// duplicates and invalid details versions fail closed.
    static func resolvedParameters(
        for transition: NLEClipTransition,
        details: NLEClipTransitionDetails?
    ) -> [NLETransitionEffectParameter]? {
        guard let descriptor = effectDescriptor(for: transition.kind) else {
            return nil
        }
        let resolution = NLEClipTransitionDetailsResolver.resolve(
            details,
            for: transition
        )
        guard resolution.isExecutable else { return nil }
        let allowed = Set(descriptor.allowedParameterKeys)
        var values = Dictionary(
            descriptor.defaultParameters.map { ($0.key, $0.value) },
            uniquingKeysWith: { first, _ in first }
        )
        for parameter in resolution.details.parameters {
            guard allowed.contains(parameter.key) else { return nil }
            values[parameter.key] = parameter.value
        }
        let parameters: [NLETransitionEffectParameter] = descriptor
            .allowedParameterKeys.compactMap { key in
            guard let value = values[key] else { return nil }
            return NLETransitionEffectParameter(key: key, value: value)
        }
        guard parameters.count == descriptor.allowedParameterKeys.count,
              parametersAreValid(parameters, for: transition.kind) else {
            return nil
        }
        return parameters
    }

    private static func descriptor(
        _ kind: NLEClipTransition.Kind,
        _ strategy: NLETransitionVideoStrategy,
        _ defaults: [NLETransitionEffectParameter]
    ) -> NLETransitionEffectDescriptor {
        NLETransitionEffectDescriptor(
            kind: kind,
            videoStrategy: strategy,
            timelineMask: .fullHeightBowtie,
            supportsEqualPowerAudio: true,
            allowedParameterKeys: defaults.map(\.key),
            defaultParameters: defaults
        )
    }

    private static func parameter(
        _ key: String,
        _ value: String
    ) -> NLETransitionEffectParameter {
        // Static authored keys are nonempty by construction.
        NLETransitionEffectParameter(key: key, value: value)!
    }

    static func parametersAreValid(
        _ parameters: [NLETransitionEffectParameter],
        for kind: NLEClipTransition.Kind
    ) -> Bool {
        let values = Dictionary(
            uniqueKeysWithValues: parameters.map { ($0.key, $0.value) }
        )
        switch kind {
        case .dissolve:
            return value(values, "easing", isOneOf: ["linear", "smooth"])
        case .dipToColor:
            return color(values["color"])
                && number(values["midpoint"], in: 0...1)
        case .linearWipe:
            return value(
                values,
                "direction",
                isOneOf: [
                    "leftToRight",
                    "rightToLeft",
                    "topToBottom",
                    "bottomToTop"
                ]
            )
                && value(values, "reverse", isOneOf: ["false", "true"])
                && number(values["softness"], in: 0...0.5)
        case .push, .slide, .reveal:
            return value(
                values,
                "direction",
                isOneOf: ["left", "right", "up", "down"]
            )
                && value(values, "easing", isOneOf: ["linear", "smooth"])
        case .crossZoom:
            return number(values["zoomAmount"], in: 0...1)
                && value(
                    values,
                    "emphasis",
                    isOneOf: ["in", "out", "both"]
                )
                && value(values, "easing", isOneOf: ["linear", "smooth"])
        case .blurDissolve:
            return number(values["blurStrength"], in: 0...40)
        case .lumaFade:
            return value(
                values,
                "order",
                isOneOf: ["lightToDark", "darkToLight"]
            )
                && number(values["softness"], in: 0...0.5)
        case .circleIris:
            return number(values["centerX"], in: 0...1)
                && number(values["centerY"], in: 0...1)
                && value(values, "reverse", isOneOf: ["false", "true"])
                && number(values["softness"], in: 0...0.5)
        case .splitWipe:
            return value(
                values,
                "orientation",
                isOneOf: ["vertical", "horizontal"]
            )
                && value(values, "reverse", isOneOf: ["false", "true"])
                && number(values["softness"], in: 0...0.5)
        case .boxIris:
            return number(values["centerX"], in: 0...1)
                && number(values["centerY"], in: 0...1)
                && value(values, "reverse", isOneOf: ["false", "true"])
        case .diagonalWipe:
            return value(
                values,
                "direction",
                isOneOf: [
                    "topLeftToBottomRight",
                    "topRightToBottomLeft",
                    "bottomLeftToTopRight",
                    "bottomRightToTopLeft"
                ]
            )
                && number(values["softness"], in: 0...0.5)
        default:
            return false
        }
    }

    private static func value(
        _ values: [String: String],
        _ key: String,
        isOneOf allowed: Set<String>
    ) -> Bool {
        guard let value = values[key] else { return false }
        return allowed.contains(value)
    }

    private static func number(
        _ value: String?,
        in range: ClosedRange<Double>
    ) -> Bool {
        guard let value,
              let number = Double(value),
              number.isFinite else {
            return false
        }
        return range.contains(number)
    }

    private static func color(_ value: String?) -> Bool {
        guard let components = value?.split(
            separator: ",",
            omittingEmptySubsequences: false
        ), components.count == 4 else {
            return false
        }
        return components.allSatisfy {
            number(
                String($0).trimmingCharacters(in: .whitespaces),
                in: 0...1
            )
        }
    }
}
