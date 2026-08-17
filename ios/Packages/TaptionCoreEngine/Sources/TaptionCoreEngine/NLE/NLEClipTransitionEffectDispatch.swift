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
