import CoreGraphics
import Foundation

public enum TouchWidgetTrackpadSuppressedSequence: Equatable, Sendable {
    case none
    case doubleTap
    case editingDismiss
    case playbackSearchModeToggle
    case palm
}

public enum TouchWidgetTrackpadInteractionMode: Equatable, Sendable {
    case none
    case singleFingerPending
    case pan
    case twoFingerPending
    case twoFingerSlice
    case singleFingerPlayheadDrag
    case pinch
}

public enum TouchWidgetTrackpadTerminalPhase: Equatable, Sendable {
    case ended
    case cancelled
}

/// UI-free facts needed to decide whether a cancelled first contact may
/// remain only as the first half of a double tap.
public struct TouchWidgetTrackpadCancelledTapCandidateContext: Equatable, Sendable {
    public let terminalPhase: TouchWidgetTrackpadTerminalPhase
    public let hasSuppressedSequence: Bool
    public let activeTouchCount: Int
    public let maximumTouchCount: Int
    public let isSingleFingerPending: Bool
    public let forcesMovementMode: Bool
    public let isRecognizerAwaitingContinuation: Bool
    public let isApplicationActive: Bool
    public let timestamp: TimeInterval
    public let touchBeganTimestamp: TimeInterval
    public let travelDistanceSquared: CGFloat

    public init(
        terminalPhase: TouchWidgetTrackpadTerminalPhase,
        hasSuppressedSequence: Bool,
        activeTouchCount: Int,
        maximumTouchCount: Int,
        isSingleFingerPending: Bool,
        forcesMovementMode: Bool,
        isRecognizerAwaitingContinuation: Bool,
        isApplicationActive: Bool,
        timestamp: TimeInterval,
        touchBeganTimestamp: TimeInterval,
        travelDistanceSquared: CGFloat
    ) {
        self.terminalPhase = terminalPhase
        self.hasSuppressedSequence = hasSuppressedSequence
        self.activeTouchCount = activeTouchCount
        self.maximumTouchCount = maximumTouchCount
        self.isSingleFingerPending = isSingleFingerPending
        self.forcesMovementMode = forcesMovementMode
        self.isRecognizerAwaitingContinuation = isRecognizerAwaitingContinuation
        self.isApplicationActive = isApplicationActive
        self.timestamp = timestamp
        self.touchBeganTimestamp = touchBeganTimestamp
        self.travelDistanceSquared = travelDistanceSquared
    }
}

public enum TouchWidgetTrackpadCancelledTapCandidatePolicy {
    public static func isEligible(
        _ context: TouchWidgetTrackpadCancelledTapCandidateContext,
        holdDelay: TimeInterval = TouchWidgetTrackpadGesturePolicy.singleFingerHoldDelay,
        maximumTravel: CGFloat = TouchWidgetTrackpadGesturePolicy.singleFingerTapMaximumTravel
    ) -> Bool {
        guard context.terminalPhase == .cancelled,
              !context.hasSuppressedSequence,
              context.activeTouchCount == 1,
              context.maximumTouchCount == 1,
              context.isSingleFingerPending,
              !context.forcesMovementMode,
              context.isRecognizerAwaitingContinuation,
              context.isApplicationActive,
              context.timestamp.isFinite,
              context.touchBeganTimestamp.isFinite,
              context.timestamp >= context.touchBeganTimestamp,
              holdDelay.isFinite,
              holdDelay >= 0,
              context.timestamp - context.touchBeganTimestamp < holdDelay,
              context.travelDistanceSquared.isFinite,
              context.travelDistanceSquared >= 0,
              maximumTravel.isFinite,
              maximumTravel >= 0 else {
            return false
        }
        return sqrt(context.travelDistanceSquared) < maximumTravel
    }
}

public struct TouchWidgetTrackpadSystemDoubleTapContext: Equatable, Sendable {
    public let changedTouchCount: Int
    public let tapCount: Int
    public let activeTouchCount: Int
    public let panTranslationX: CGFloat
    public let allowsCurrentMode: Bool

    public init(
        changedTouchCount: Int,
        tapCount: Int,
        activeTouchCount: Int,
        panTranslationX: CGFloat,
        allowsCurrentMode: Bool
    ) {
        self.changedTouchCount = changedTouchCount
        self.tapCount = tapCount
        self.activeTouchCount = activeTouchCount
        self.panTranslationX = panTranslationX
        self.allowsCurrentMode = allowsCurrentMode
    }
}

public enum TouchWidgetTrackpadSystemDoubleTapPolicy {
    public static func isEligible(
        _ context: TouchWidgetTrackpadSystemDoubleTapContext,
        maximumPanTranslation: CGFloat = 6
    ) -> Bool {
        guard context.changedTouchCount == 1,
              context.tapCount >= 2,
              context.activeTouchCount == 1,
              context.allowsCurrentMode,
              context.panTranslationX.isFinite,
              maximumPanTranslation.isFinite,
              maximumPanTranslation >= 0 else {
            return false
        }
        return abs(context.panTranslationX) < maximumPanTranslation
    }
}

public struct TouchWidgetTrackpadTapCandidateToken: RawRepresentable, Hashable, Sendable {
    public let rawValue: UInt64

    public init(rawValue: UInt64) {
        self.rawValue = rawValue
    }
}

public struct TouchWidgetTrackpadSingleTapCandidate: Equatable, Sendable {
    public let token: TouchWidgetTrackpadTapCandidateToken
    public let timestamp: TimeInterval
    public let location: CGPoint

    public init(
        token: TouchWidgetTrackpadTapCandidateToken,
        timestamp: TimeInterval,
        location: CGPoint
    ) {
        self.token = token
        self.timestamp = timestamp
        self.location = location
    }
}

public enum TouchWidgetTrackpadDoubleTapCompletionKind: Equatable, Sendable {
    case action
    case fastSearch
}

public struct TouchWidgetTrackpadDoubleTapCompletion: Equatable, Sendable {
    public let kind: TouchWidgetTrackpadDoubleTapCompletionKind
    public let timestamp: TimeInterval
    public let location: CGPoint?

    public init(
        kind: TouchWidgetTrackpadDoubleTapCompletionKind,
        timestamp: TimeInterval,
        location: CGPoint?
    ) {
        self.kind = kind
        self.timestamp = timestamp
        self.location = location
    }
}

public enum TouchWidgetTrackpadCompletedDoubleTapDedupePolicy {
    public static let defaultWindow: TimeInterval = 0.1

    /// Raw-touch and recognizer delivery of the same completed action must be
    /// close in both time and location.
    public static func isDuplicateAction(
        timestamp: TimeInterval,
        location: CGPoint,
        previous: TouchWidgetTrackpadDoubleTapCompletion?,
        maximumInterval: TimeInterval = Self.defaultWindow,
        maximumDistance: CGFloat = TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    ) -> Bool {
        guard previous?.kind == .action,
              let previous,
              let previousLocation = previous.location,
              hasValidInterval(
                  timestamp: timestamp,
                  previousTimestamp: previous.timestamp,
                  maximumInterval: maximumInterval,
                  includesUpperBound: false
              ),
              isFinite(location),
              isFinite(previousLocation),
              maximumDistance.isFinite,
              maximumDistance >= 0 else {
            return false
        }
        return distance(location, previousLocation) <= maximumDistance
    }

    /// A recognizer completing immediately after a held fast-search tail is the
    /// same double tap. The recognizer location may have drifted during the held
    /// tail, so this guard intentionally uses time only.
    public static func followsFastSearchCompletion(
        timestamp: TimeInterval,
        previous: TouchWidgetTrackpadDoubleTapCompletion?,
        maximumInterval: TimeInterval = Self.defaultWindow
    ) -> Bool {
        guard previous?.kind == .fastSearch, let previous else { return false }
        return hasValidInterval(
            timestamp: timestamp,
            previousTimestamp: previous.timestamp,
            maximumInterval: maximumInterval,
            includesUpperBound: true
        )
    }

    private static func hasValidInterval(
        timestamp: TimeInterval,
        previousTimestamp: TimeInterval,
        maximumInterval: TimeInterval,
        includesUpperBound: Bool
    ) -> Bool {
        guard timestamp.isFinite,
              previousTimestamp.isFinite,
              maximumInterval.isFinite,
              maximumInterval >= 0,
              timestamp >= previousTimestamp else {
            return false
        }
        let interval = timestamp - previousTimestamp
        return includesUpperBound
            ? interval <= maximumInterval
            : interval < maximumInterval
    }

    private static func isFinite(_ point: CGPoint) -> Bool {
        point.x.isFinite && point.y.isFinite
    }

    private static func distance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        let dx = lhs.x - rhs.x
        let dy = lhs.y - rhs.y
        return hypot(dx, dy)
    }
}

/// Timer-free state for the one-finger single/double-tap sequence. The app may
/// schedule work for the returned token and later consume only that exact token;
/// stale scheduled work therefore cannot perform a newer tap.
public struct TouchWidgetTrackpadTapSequenceState: Equatable, Sendable {
    public private(set) var pendingSingleTap: TouchWidgetTrackpadSingleTapCandidate?
    public private(set) var lastCompletedAction: TouchWidgetTrackpadDoubleTapCompletion?
    public private(set) var lastFastSearchCompletion: TouchWidgetTrackpadDoubleTapCompletion?

    private var nextTokenRawValue: UInt64 = 0

    public init() {}

    @discardableResult
    public mutating func registerSingleTapCandidate(
        timestamp: TimeInterval,
        location: CGPoint
    ) -> TouchWidgetTrackpadTapCandidateToken? {
        guard timestamp.isFinite,
              location.x.isFinite,
              location.y.isFinite else {
            return nil
        }
        guard nextTokenRawValue < UInt64.max else {
            pendingSingleTap = nil
            return nil
        }
        nextTokenRawValue += 1
        let token = TouchWidgetTrackpadTapCandidateToken(
            rawValue: nextTokenRawValue
        )
        pendingSingleTap = TouchWidgetTrackpadSingleTapCandidate(
            token: token,
            timestamp: timestamp,
            location: location
        )
        return token
    }

    @discardableResult
    public mutating func cancelSingleTapCandidate() -> TouchWidgetTrackpadTapCandidateToken? {
        let token = pendingSingleTap?.token
        pendingSingleTap = nil
        return token
    }

    public func matchesPendingDoubleTap(
        timestamp: TimeInterval,
        location: CGPoint,
        decisionWindow: TimeInterval = TouchWidgetTrackpadTapPolicy.doubleTapInterval,
        maximumDistance: CGFloat = TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    ) -> Bool {
        guard let pendingSingleTap,
              timestamp.isFinite,
              timestamp >= pendingSingleTap.timestamp,
              decisionWindow.isFinite,
              decisionWindow >= 0,
              timestamp - pendingSingleTap.timestamp <= decisionWindow,
              location.x.isFinite,
              location.y.isFinite,
              maximumDistance.isFinite,
              maximumDistance >= 0 else {
            return false
        }
        let dx = location.x - pendingSingleTap.location.x
        let dy = location.y - pendingSingleTap.location.y
        return hypot(dx, dy) <= maximumDistance
    }

    @discardableResult
    public mutating func consumePendingDoubleTap(
        timestamp: TimeInterval,
        location: CGPoint,
        decisionWindow: TimeInterval = TouchWidgetTrackpadTapPolicy.doubleTapInterval,
        maximumDistance: CGFloat = TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    ) -> TouchWidgetTrackpadSingleTapCandidate? {
        guard matchesPendingDoubleTap(
            timestamp: timestamp,
            location: location,
            decisionWindow: decisionWindow,
            maximumDistance: maximumDistance
        ) else {
            return nil
        }
        let candidate = pendingSingleTap
        pendingSingleTap = nil
        return candidate
    }

    @discardableResult
    public mutating func consumeSingleTapCandidate(
        token: TouchWidgetTrackpadTapCandidateToken
    ) -> TouchWidgetTrackpadSingleTapCandidate? {
        guard pendingSingleTap?.token == token else { return nil }
        let candidate = pendingSingleTap
        pendingSingleTap = nil
        return candidate
    }

    public func isDuplicateCompletedAction(
        timestamp: TimeInterval,
        location: CGPoint,
        maximumInterval: TimeInterval =
            TouchWidgetTrackpadCompletedDoubleTapDedupePolicy.defaultWindow,
        maximumDistance: CGFloat = TouchWidgetTrackpadTapPolicy.doubleTapMaximumDistance
    ) -> Bool {
        TouchWidgetTrackpadCompletedDoubleTapDedupePolicy.isDuplicateAction(
            timestamp: timestamp,
            location: location,
            previous: lastCompletedAction,
            maximumInterval: maximumInterval,
            maximumDistance: maximumDistance
        )
    }

    public func followsFastSearchCompletion(
        timestamp: TimeInterval,
        maximumInterval: TimeInterval =
            TouchWidgetTrackpadCompletedDoubleTapDedupePolicy.defaultWindow
    ) -> Bool {
        TouchWidgetTrackpadCompletedDoubleTapDedupePolicy
            .followsFastSearchCompletion(
                timestamp: timestamp,
                previous: lastFastSearchCompletion,
                maximumInterval: maximumInterval
            )
    }

    public mutating func recordCompletedAction(
        timestamp: TimeInterval,
        location: CGPoint
    ) {
        guard timestamp.isFinite,
              location.x.isFinite,
              location.y.isFinite else {
            return
        }
        lastCompletedAction = TouchWidgetTrackpadDoubleTapCompletion(
            kind: .action,
            timestamp: timestamp,
            location: location
        )
    }

    public mutating func recordFastSearchCompletion(
        timestamp: TimeInterval,
        location: CGPoint? = nil
    ) {
        guard timestamp.isFinite,
              location.map({ $0.x.isFinite && $0.y.isFinite }) ?? true else {
            return
        }
        lastFastSearchCompletion = TouchWidgetTrackpadDoubleTapCompletion(
            kind: .fastSearch,
            timestamp: timestamp,
            location: location
        )
    }

    public mutating func reset() {
        pendingSingleTap = nil
        lastCompletedAction = nil
        lastFastSearchCompletion = nil
    }
}

/// UI-free lifecycle for the held tail of a one-finger double tap. The app
/// supplies touch positions and executes begin/change/end callbacks; this
/// value guarantees a single fast-search activation and a single terminal
/// discrete action only when fast search never engaged.
public struct TouchWidgetTrackpadFastSearchTailState: Equatable, Sendable {
    public private(set) var isPending = false
    public private(set) var anchorX: CGFloat?
    public private(set) var actionLocation: CGPoint?
    public private(set) var didEngageFastSearch = false
    public private(set) var isFastSearchActive = false

    public init() {}

    @discardableResult
    public mutating func begin(
        anchorX: CGFloat?,
        actionLocation: CGPoint
    ) -> Bool {
        guard !isPending,
              actionLocation.x.isFinite,
              actionLocation.y.isFinite else {
            return false
        }
        isPending = true
        self.anchorX = anchorX.flatMap { $0.isFinite ? $0 : nil }
        self.actionLocation = actionLocation
        didEngageFastSearch = false
        isFastSearchActive = false
        return true
    }

    public func displacement(currentX: CGFloat) -> CGFloat? {
        guard let anchorX,
              currentX.isFinite else {
            return nil
        }
        let displacement = currentX - anchorX
        return displacement.isFinite ? displacement : nil
    }

    @discardableResult
    public mutating func engageFastSearch() -> Bool {
        guard isPending,
              anchorX != nil,
              !isFastSearchActive else {
            return false
        }
        isFastSearchActive = true
        didEngageFastSearch = true
        return true
    }

    /// Atomically consumes the held tail and returns all app-side effects.
    /// Calling this again yields `.none`, so neither the terminal action nor
    /// the fast-search end callback can be delivered twice.
    public mutating func finish(
        recognizesTap: Bool
    ) -> TouchWidgetTrackpadFastSearchTailCompletion {
        guard isPending else { return .none }
        let result = TouchWidgetTrackpadFastSearchTailCompletion(
            actionLocation: TouchWidgetTrackpadTapPolicy
                .completesSingleFingerDoubleTapAction(
                    recognizesTap: recognizesTap,
                    didEngageShuttle: didEngageFastSearch
                ) ? actionLocation : nil,
            didEngageFastSearch: didEngageFastSearch,
            shouldEndFastSearch: isFastSearchActive
        )
        clear()
        return result
    }

    private mutating func clear() {
        isPending = false
        anchorX = nil
        actionLocation = nil
        didEngageFastSearch = false
        isFastSearchActive = false
    }
}

public struct TouchWidgetTrackpadFastSearchTailCompletion: Equatable, Sendable {
    public let actionLocation: CGPoint?
    public let didEngageFastSearch: Bool
    public let shouldEndFastSearch: Bool

    public init(
        actionLocation: CGPoint?,
        didEngageFastSearch: Bool,
        shouldEndFastSearch: Bool
    ) {
        self.actionLocation = actionLocation
        self.didEngageFastSearch = didEngageFastSearch
        self.shouldEndFastSearch = shouldEndFastSearch
    }

    public static let none = Self(
        actionLocation: nil,
        didEngageFastSearch: false,
        shouldEndFastSearch: false
    )
}

public struct TouchWidgetTrackpadShuttleBeginResult: Equatable, Sendable {
    public let frame: Int
    public let didActivate: Bool

    public init(frame: Int, didActivate: Bool) {
        self.frame = frame
        self.didActivate = didActivate
    }
}

public struct TouchWidgetTrackpadShuttleStepResult: Equatable, Sendable {
    /// A transient frame to publish immediately, or `nil` when this input did
    /// not move the clamped project frame.
    public let frameToPublish: Int?
    public let frame: Int
    public let signedStep: Int
    public let rate: Double
    public let effectiveAudioRate: Double
    public let didCrossDetent: Bool

    public init(
        frameToPublish: Int?,
        frame: Int,
        signedStep: Int,
        rate: Double,
        effectiveAudioRate: Double,
        didCrossDetent: Bool
    ) {
        self.frameToPublish = frameToPublish
        self.frame = frame
        self.signedStep = signedStep
        self.rate = rate
        self.effectiveAudioRate = effectiveAudioRate
        self.didCrossDetent = didCrossDetent
    }
}

public struct TouchWidgetTrackpadShuttleEndResult: Equatable, Sendable {
    public let settledFrame: Int
    public let effectiveAudioRate: Double

    public init(settledFrame: Int, effectiveAudioRate: Double) {
        self.settledFrame = settledFrame
        self.effectiveAudioRate = effectiveAudioRate
    }
}

/// UI-free fast-search integrator. A display-link owner supplies `deltaTime`;
/// this value owns only deterministic frame/rate state.
public struct TouchWidgetTrackpadShuttleSession: Equatable, Sendable {
    public private(set) var isActive = false
    public private(set) var activationCount = 0
    public private(set) var deactivationCount = 0
    public private(set) var displacement: CGFloat = 0
    public private(set) var frame = 0
    public private(set) var accumulator: Double = 0
    public private(set) var signedStep = 0
    public private(set) var fps: Double = 30
    public private(set) var totalFrames = 1
    public private(set) var maximumRate = Double(
        TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate
    )

    public init() {}

    @discardableResult
    public mutating func begin(
        fromFrame: Int,
        fps: Double,
        totalFrames: Int,
        maximumRate: Double = Double(
            TouchWidgetTrackpadShuttlePolicy.defaultMaximumRate
        )
    ) -> TouchWidgetTrackpadShuttleBeginResult {
        guard !isActive else {
            return TouchWidgetTrackpadShuttleBeginResult(
                frame: frame,
                didActivate: false
            )
        }
        isActive = true
        if activationCount < Int.max {
            activationCount += 1
        }
        self.fps = fps.isFinite && fps > 0 ? fps : 30
        self.totalFrames = max(1, totalFrames)
        self.maximumRate = TouchWidgetTrackpadShuttlePolicy
            .normalizedMaximumRate(maximumRate)
        frame = max(0, min(self.totalFrames - 1, fromFrame))
        displacement = 0
        accumulator = 0
        signedStep = 0
        return TouchWidgetTrackpadShuttleBeginResult(
            frame: frame,
            didActivate: true
        )
    }

    public mutating func update(
        displacement: CGFloat
    ) -> TouchWidgetTrackpadShuttleStepResult {
        guard isActive else { return inactiveStepResult() }
        self.displacement = displacement.isFinite ? displacement : 0
        let previousSignedStep = signedStep
        let nextSignedStep = TouchWidgetTrackpadShuttlePolicy.signedStep(
            forDisplacement: self.displacement,
            maximumRate: maximumRate
        )
        let immediateAdvance =
            TouchWidgetTrackpadShuttlePolicy.immediateEngagementFrameAdvance(
                previousSignedStep: previousSignedStep,
                currentSignedStep: nextSignedStep
            )
        var frameToPublish: Int?
        if immediateAdvance != 0 {
            let nextFrame = TouchWidgetTrackpadShuttlePolicy.advancedFrame(
                currentFrame: frame,
                frameAdvance: immediateAdvance,
                totalFrames: totalFrames
            )
            if nextFrame != frame {
                frame = nextFrame
                frameToPublish = nextFrame
            }
        }
        let didCrossDetent = TouchWidgetTrackpadShuttlePolicy.crossesDetent(
            previousSignedStep: previousSignedStep,
            currentSignedStep: nextSignedStep
        )
        if didCrossDetent {
            signedStep = nextSignedStep
        }
        return stepResult(
            frameToPublish: frameToPublish,
            didCrossDetent: didCrossDetent
        )
    }

    public mutating func tick(
        deltaTime: TimeInterval
    ) -> TouchWidgetTrackpadShuttleStepResult {
        guard isActive else { return inactiveStepResult() }
        let advance = TouchWidgetTrackpadShuttlePolicy.frameAdvance(
            rate: rate,
            fps: fps,
            deltaTime: deltaTime,
            accumulator: accumulator
        )
        accumulator = advance.accumulator
        guard advance.frames != 0 else {
            return stepResult(frameToPublish: nil, didCrossDetent: false)
        }
        let nextFrame = TouchWidgetTrackpadShuttlePolicy.advancedFrame(
            currentFrame: frame,
            frameAdvance: advance.frames,
            totalFrames: totalFrames
        )
        guard nextFrame != frame else {
            return stepResult(frameToPublish: nil, didCrossDetent: false)
        }
        frame = nextFrame
        return stepResult(frameToPublish: nextFrame, didCrossDetent: false)
    }

    @discardableResult
    public mutating func end() -> TouchWidgetTrackpadShuttleEndResult? {
        guard isActive else { return nil }
        isActive = false
        if deactivationCount < Int.max {
            deactivationCount += 1
        }
        let settledFrame = frame
        displacement = 0
        accumulator = 0
        signedStep = 0
        return TouchWidgetTrackpadShuttleEndResult(
            settledFrame: settledFrame,
            effectiveAudioRate: 0
        )
    }

    public var rate: Double {
        isActive
            ? TouchWidgetTrackpadShuttlePolicy.rate(
                forDisplacement: displacement,
                maximumRate: maximumRate
            )
            : 0
    }

    public var effectiveAudioRate: Double {
        guard isActive else { return 0 }
        return TouchWidgetTrackpadShuttleAudioRatePolicy.effectiveRate(
            shuttleRate: rate,
            frame: frame,
            totalFrames: totalFrames
        )
    }

    private func stepResult(
        frameToPublish: Int?,
        didCrossDetent: Bool
    ) -> TouchWidgetTrackpadShuttleStepResult {
        TouchWidgetTrackpadShuttleStepResult(
            frameToPublish: frameToPublish,
            frame: frame,
            signedStep: signedStep,
            rate: rate,
            effectiveAudioRate: effectiveAudioRate,
            didCrossDetent: didCrossDetent
        )
    }

    private func inactiveStepResult() -> TouchWidgetTrackpadShuttleStepResult {
        TouchWidgetTrackpadShuttleStepResult(
            frameToPublish: nil,
            frame: frame,
            signedStep: 0,
            rate: 0,
            effectiveAudioRate: 0,
            didCrossDetent: false
        )
    }
}

public struct TouchWidgetTrackpadFrameDetentDecision: Equatable, Sendable {
    public let detentCount: Int
    public let hapticTickCount: Int

    public init(detentCount: Int, hapticTickCount: Int) {
        self.detentCount = detentCount
        self.hapticTickCount = hapticTickCount
    }
}

public struct TouchWidgetTrackpadPlayheadJitterSession: Equatable, Sendable {
    private var smoother: SubtitleDragFrameSmoother

    public init(
        jitterFrames: Int = 1,
        reverseConfirmations: Int = 2
    ) {
        smoother = SubtitleDragFrameSmoother(
            jitterFrames: jitterFrames,
            reverseConfirmations: reverseConfirmations
        )
    }

    private init(smoother: SubtitleDragFrameSmoother) {
        self.smoother = smoother
    }

    public static func immediateResponse() -> Self {
        Self(smoother: .immediateResponse())
    }

    public mutating func reset(anchorFrame: Int? = nil) {
        smoother.reset(anchorFrame: anchorFrame)
    }

    public mutating func filteredFrame(
        _ requestedFrame: Int,
        finished: Bool
    ) -> Int {
        guard !finished else {
            reset()
            return requestedFrame
        }
        return smoother.filteredFrame(requestedFrame)
    }
}

public struct TouchWidgetTrackpadFrameDetentSession: Equatable, Sendable {
    public private(set) var lastFrame: Int?

    public init() {}

    public mutating func begin(atFrame frame: Int) {
        lastFrame = frame
    }

    public mutating func note(
        frame: Int,
        maximumDetentBurst: Int = TrackpadFrameDetentMetrics.maximumDetentBurst
    ) -> TouchWidgetTrackpadFrameDetentDecision {
        guard let previousFrame = lastFrame else {
            lastFrame = frame
            return TouchWidgetTrackpadFrameDetentDecision(
                detentCount: 0,
                hapticTickCount: 0
            )
        }
        lastFrame = frame
        let detentCount = TrackpadFrameDetentMetrics.detentCount(
            fromFrame: previousFrame,
            toFrame: frame
        )
        return TouchWidgetTrackpadFrameDetentDecision(
            detentCount: detentCount,
            hapticTickCount: TrackpadFrameDetentMetrics.hapticTickCount(
                detentCount: detentCount,
                maximumDetentBurst: maximumDetentBurst
            )
        )
    }

    public mutating func end() {
        lastFrame = nil
    }
}

public struct TouchWidgetTrackpadBoundarySession: Equatable, Sendable {
    public private(set) var index = TouchWidgetSegmentBoundaryIndex(
        subtitleFrames: [],
        clipFrames: []
    )
    public private(set) var lastFrame: Int?

    public init() {}

    public mutating func begin(
        atFrame frame: Int,
        index: TouchWidgetSegmentBoundaryIndex
    ) {
        self.index = index
        lastFrame = frame
    }

    public mutating func note(
        frame: Int
    ) -> TouchWidgetSegmentBoundaryCrossing {
        guard let previousFrame = lastFrame else {
            lastFrame = frame
            return []
        }
        lastFrame = frame
        return index.crossings(
            fromFrame: previousFrame,
            toFrame: frame
        )
    }

    public mutating func end() {
        lastFrame = nil
    }
}

public struct TouchWidgetTrackpadTwoFingerGeometry: Equatable, Sendable {
    public let centroid: CGPoint
    public let distance: CGFloat

    public init(centroid: CGPoint, distance: CGFloat) {
        self.centroid = centroid
        self.distance = distance
    }
}

public enum TouchWidgetTrackpadTouchGeometry {
    public static func clampedX(
        _ x: CGFloat,
        width: CGFloat
    ) -> CGFloat {
        guard x.isFinite else { return 0 }
        let resolvedWidth = width.isFinite ? max(1, width) : 1
        return max(0, min(resolvedWidth, x))
    }

    public static func twoFingerGeometry(
        first: CGPoint,
        second: CGPoint
    ) -> TouchWidgetTrackpadTwoFingerGeometry? {
        guard first.x.isFinite,
              first.y.isFinite,
              second.x.isFinite,
              second.y.isFinite else {
            return nil
        }
        let dx = second.x - first.x
        let dy = second.y - first.y
        let centroid = CGPoint(
            x: first.x / 2 + second.x / 2,
            y: first.y / 2 + second.y / 2
        )
        let distance = hypot(dx, dy)
        guard centroid.x.isFinite,
              centroid.y.isFinite,
              distance.isFinite else {
            return nil
        }
        return TouchWidgetTrackpadTwoFingerGeometry(
            centroid: centroid,
            distance: distance
        )
    }

    public static func pinchMagnification(
        currentDistance: CGFloat,
        startDistance: CGFloat,
        minimumMagnification: CGFloat = 0.05
    ) -> CGFloat {
        let resolvedMinimum = minimumMagnification.isFinite
            ? max(0, minimumMagnification)
            : 0.05
        guard currentDistance.isFinite, startDistance.isFinite else {
            return max(resolvedMinimum, 1)
        }
        return max(
            resolvedMinimum,
            max(0, currentDistance) / max(1, startDistance)
        )
    }
}

/// UI-free scalar transforms shared by the touch-widget's pan, pinch and
/// precise-navigation adapters. App code supplies viewport and project state;
/// this policy never reads SwiftUI, UIKit or persistence.
public enum TouchWidgetTrackpadNavigationPolicy {
    public static let globalCanvasPanSensitivity: CGFloat = 0.32
    public static let detailedPinchSensitivity: Double = 0.56

    public static func preciseFallbackSensitivity(
        slowdownFactor: CGFloat
    ) -> CGFloat {
        guard slowdownFactor.isFinite, slowdownFactor > 0 else { return 0 }
        return (1 / 3) / slowdownFactor
    }

    public static func relativePinchScale(
        targetScale: CGFloat,
        baseScale: CGFloat
    ) -> CGFloat {
        guard targetScale.isFinite,
              baseScale.isFinite,
              baseScale > 0 else {
            return 1
        }
        let relativeScale = targetScale / baseScale
        guard relativeScale.isFinite else { return 1 }
        return max(0.000_001, relativeScale)
    }

    public static func zoomSensitivityMultiplier(
        currentScale: Double,
        minimumScale: Double,
        maximumScale: Double,
        fitScaleFactor: CGFloat = 1.8,
        maximumScaleFactor: CGFloat = 1
    ) -> CGFloat {
        guard currentScale.isFinite,
              minimumScale.isFinite,
              maximumScale.isFinite,
              minimumScale > 0,
              maximumScale > 0,
              fitScaleFactor.isFinite,
              maximumScaleFactor.isFinite else {
            return 1
        }
        let lowerScale = min(minimumScale, maximumScale)
        let upperScale = max(minimumScale, maximumScale)
        guard upperScale > lowerScale else {
            return max(0, fitScaleFactor)
        }
        let resolvedScale = max(lowerScale, min(upperScale, currentScale))
        let logMinimum = log(lowerScale)
        let logMaximum = log(upperScale)
        let logCurrent = log(resolvedScale)
        let progress = max(
            0,
            min(1, (logCurrent - logMinimum) / (logMaximum - logMinimum))
        )
        let factorDelta = maximumScaleFactor - fitScaleFactor
        guard factorDelta.isFinite else { return 1 }
        let resolvedFactor = fitScaleFactor + factorDelta * CGFloat(progress)
        guard resolvedFactor.isFinite else { return 1 }
        return max(0, resolvedFactor)
    }
}

/// Pure expiry arithmetic for coordination with an app-owned gesture recognizer.
public struct TouchWidgetTrackpadHistorySuppressionState: Equatable, Sendable {
    public private(set) var suppressedUntil: TimeInterval = 0

    public init() {}

    @discardableResult
    public mutating func suppress(
        currentTime: TimeInterval,
        duration: TimeInterval
    ) -> TimeInterval {
        guard currentTime.isFinite, duration.isFinite else {
            return suppressedUntil
        }
        let resolvedDuration = max(0, duration)
        let proposedExpiry = currentTime + resolvedDuration
        let finiteExpiry = proposedExpiry.isFinite
            ? proposedExpiry
            : TimeInterval.greatestFiniteMagnitude
        suppressedUntil = max(suppressedUntil, finiteExpiry)
        return suppressedUntil
    }

    public func isSuppressed(
        touchCount: Int,
        currentTime: TimeInterval
    ) -> Bool {
        guard TouchWidgetTrackpadTapPolicy.historyAction(
            forTapTouchCount: touchCount
        ) != nil,
              currentTime.isFinite else {
            return false
        }
        return currentTime < suppressedUntil
    }

    public func remainingDuration(
        at currentTime: TimeInterval
    ) -> TimeInterval {
        guard currentTime.isFinite else { return 0 }
        let remaining = suppressedUntil - currentTime
        guard remaining.isFinite else {
            return remaining > 0 ? .greatestFiniteMagnitude : 0
        }
        return max(0, remaining)
    }

    public mutating func reset() {
        suppressedUntil = 0
    }
}
