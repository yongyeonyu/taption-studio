import Foundation

struct TimelineScrubSeekCoalescer: Equatable, Sendable {
    var minimumPreviewInterval: TimeInterval
    private(set) var lastPreviewSeekFrame: Int?
    private var lastPreviewSeekTime: TimeInterval?

    init(minimumPreviewInterval: TimeInterval = 1.0 / Double(PlaybackRefreshClock.supportedDisplayFPS())) {
        self.minimumPreviewInterval = max(0, minimumPreviewInterval)
    }

    mutating func shouldSeek(
        frame: Int,
        finished: Bool,
        now: TimeInterval,
        minimumPreviewInterval overrideMinimumPreviewInterval: TimeInterval? = nil,
        minimumPreviewFrameDelta: Int = 1
    ) -> Bool {
        guard !finished else {
            reset()
            return true
        }
        if let lastPreviewSeekFrame {
            let requiredFrameDelta = max(1, minimumPreviewFrameDelta)
            guard abs(lastPreviewSeekFrame - frame) >= requiredFrameDelta else {
                return false
            }
        }
        guard let lastPreviewSeekTime else {
            record(frame: frame, now: now)
            return true
        }
        let interval = resolvedMinimumPreviewInterval(overrideMinimumPreviewInterval)
        guard now - lastPreviewSeekTime >= interval else {
            return false
        }
        record(frame: frame, now: now)
        return true
    }

    mutating func reset() {
        lastPreviewSeekFrame = nil
        lastPreviewSeekTime = nil
    }

    private mutating func record(frame: Int, now: TimeInterval) {
        lastPreviewSeekFrame = frame
        lastPreviewSeekTime = now
    }

    private func resolvedMinimumPreviewInterval(_ overrideMinimumPreviewInterval: TimeInterval?) -> TimeInterval {
        guard let overrideMinimumPreviewInterval, overrideMinimumPreviewInterval.isFinite else {
            return max(0, minimumPreviewInterval)
        }
        return max(0, overrideMinimumPreviewInterval)
    }
}

struct TimelineScrubTelemetrySummary: Equatable, Sendable {
    let intermediateTickCount: Int
    let intermediateSeekCount: Int
    let firstTargetFrame: Int
    let lastTargetFrame: Int
    let minimumTargetFrame: Int
    let maximumTargetFrame: Int
    let finalTargetFrame: Int

    var intermediateCoalescedCount: Int {
        max(0, intermediateTickCount - intermediateSeekCount)
    }

    var replacedDiagnosticRecordCount: Int {
        intermediateSeekCount * 2
    }
}

/// Allocation-free gesture telemetry retained in memory until release.
///
/// Intermediate timeline ticks used to encode and append two JSON records per
/// preview seek. The exact release still emits its detailed records; this
/// accumulator replaces the hot-loop records with one bounded summary.
struct TimelineScrubTelemetryAccumulator: Equatable, Sendable {
    private(set) var intermediateTickCount = 0
    private(set) var intermediateSeekCount = 0
    private var firstTargetFrame: Int?
    private var lastTargetFrame: Int?
    private var minimumTargetFrame: Int?
    private var maximumTargetFrame: Int?

    mutating func recordIntermediateTick(targetFrame: Int) {
        intermediateTickCount += 1
        firstTargetFrame = firstTargetFrame ?? targetFrame
        lastTargetFrame = targetFrame
        minimumTargetFrame = min(minimumTargetFrame ?? targetFrame, targetFrame)
        maximumTargetFrame = max(maximumTargetFrame ?? targetFrame, targetFrame)
    }

    mutating func recordIntermediateSeek() {
        intermediateSeekCount += 1
    }

    mutating func finish(finalTargetFrame: Int) -> TimelineScrubTelemetrySummary? {
        guard intermediateTickCount > 0,
              let firstTargetFrame,
              let lastTargetFrame,
              let minimumTargetFrame,
              let maximumTargetFrame else {
            reset()
            return nil
        }
        let summary = TimelineScrubTelemetrySummary(
            intermediateTickCount: intermediateTickCount,
            intermediateSeekCount: intermediateSeekCount,
            firstTargetFrame: firstTargetFrame,
            lastTargetFrame: lastTargetFrame,
            minimumTargetFrame: minimumTargetFrame,
            maximumTargetFrame: maximumTargetFrame,
            finalTargetFrame: finalTargetFrame
        )
        reset()
        return summary
    }

    mutating func reset() {
        intermediateTickCount = 0
        intermediateSeekCount = 0
        firstTargetFrame = nil
        lastTargetFrame = nil
        minimumTargetFrame = nil
        maximumTargetFrame = nil
    }
}

enum TimelineScrubSeekPerformancePolicy {
    static let defaultPreviewFPS = Double(PlaybackRefreshClock.maximumDisplayFPS)
    static let expandedLongVideoPreviewFPS = 12.0
    static let expandedVeryLongVideoPreviewFPS = 8.0
    static let expandedHugeVideoPreviewFPS = 6.0
    // Owner-reported fullscreen scrub regression fix: fit/global-canvas
    // scrubbing should pace to the panel's maximum refresh rate. Decode
    // pressure is handled by in-flight seek coalescing, not a 30 Hz cap.
    static let globalCanvasOverviewPreviewFPS = Double(PlaybackRefreshClock.maximumDisplayFPS)
    static let globalCanvasOverviewLongVideoPreviewFPS = Double(PlaybackRefreshClock.maximumDisplayFPS)
    static let longVideoDuration: TimeInterval = 10 * 60
    static let veryLongVideoDuration: TimeInterval = 30 * 60
    static let hugeVideoDuration: TimeInterval = 60 * 60

    static func minimumPreviewInterval(
        videoDuration: TimeInterval,
        isTimelineExpanded: Bool,
        isGlobalCanvasOverview: Bool = false,
        displayFPS: Int = PlaybackRefreshClock.supportedDisplayFPS()
    ) -> TimeInterval {
        1.0 / previewFPS(
            videoDuration: videoDuration,
            isTimelineExpanded: isTimelineExpanded,
            isGlobalCanvasOverview: isGlobalCanvasOverview,
            displayFPS: displayFPS
        )
    }

    static func previewFPS(
        videoDuration: TimeInterval,
        isTimelineExpanded: Bool,
        isGlobalCanvasOverview: Bool = false,
        displayFPS: Int = PlaybackRefreshClock.supportedDisplayFPS()
    ) -> Double {
        let displayBound = max(1.0, Double(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)))
        let duration = videoDuration.isFinite ? max(0, videoDuration) : 0
        if isGlobalCanvasOverview {
            let fps = duration >= longVideoDuration
                ? globalCanvasOverviewLongVideoPreviewFPS
                : globalCanvasOverviewPreviewFPS
            return min(fps, displayBound)
        }

        guard isTimelineExpanded else {
            return min(defaultPreviewFPS, displayBound)
        }

        if duration >= hugeVideoDuration {
            return min(expandedHugeVideoPreviewFPS, displayBound)
        }
        if duration >= veryLongVideoDuration {
            return min(expandedVeryLongVideoPreviewFPS, displayBound)
        }
        if duration >= longVideoDuration {
            return min(expandedLongVideoPreviewFPS, displayBound)
        }
        return min(defaultPreviewFPS, displayBound)
    }

    static func minimumPreviewFrameDelta(
        fps: Double,
        isGlobalCanvasOverview: Bool
    ) -> Int {
        // Every visually meaningful frame move may seek; in-flight
        // coalescing (not a coarse frame delta) absorbs decode pressure.
        // The old overview delta of >= 6-10 frames made the fullscreen
        // scrub preview visibly skip.
        _ = isGlobalCanvasOverview
        _ = fps
        return 1
    }
}

/// Which decision the finger-up (terminal) scrub seek took.
///
/// Two of these routes hand the caller its completion synchronously on the
/// input thread; the rest deliver it from AVFoundation's completion context and
/// therefore need a main-actor turn before any awaiting caller observes it. A
/// release measured without the route conflates those cases.
nonisolated enum TimelineTerminalScrubSeekRoute: String, Equatable, Sendable {
    case none = "none"
    /// The identical exact frame had already finished decoding before finger-up.
    case reusedCompletedSeek = "reused_completed_seek"
    /// Same as `reusedCompletedSeek`, except the finished decode was started by
    /// the opt-in deceleration prime (`AISS_RELEASE_SEEK_PRIMING`) rather than
    /// by an ordinary preview tick. Kept separate so the A/B can tell a lucky
    /// reuse from a predicted one.
    case primedReuse = "primed_reuse"
    /// An obsolete in-flight decode was cancelled and replaced by the release.
    case preemptedActiveSeek = "preempted_active_seek"
    /// The identical exact request was already decoding; its completion is the
    /// release completion.
    case awaitedActiveSeek = "awaited_active_seek"
    /// Nothing was in flight, so the release started the decode itself.
    case issuedNewSeek = "issued_new_seek"
    /// No player was attached; the caller was answered inline as not completed.
    case playerUnavailable = "player_unavailable"

    /// Routes answered on the calling thread, with no AVFoundation callback and
    /// no main-actor hop between the decoder and the caller.
    var deliversInline: Bool {
        self == .reusedCompletedSeek
            || self == .primedReuse
            || self == .playerUnavailable
    }

    /// Whether the release consumed an already finished decode. Both reuse
    /// routes owe the decoder nothing, so the settle gate must read them the
    /// same way.
    var reusesCompletedDecode: Bool {
        self == .reusedCompletedSeek || self == .primedReuse
    }
}

/// Stage timestamps for one finger-up scrub seek.
///
/// Build 653 reported `release_seek_completion_ms = 5292.835` on the 0% lane
/// while the same release recorded a 7.39 ms AVPlayer completion latency, an
/// exact immediate frame/model commit and zero retained-layer mismatches. That
/// single number timed finger-up until an awaiting main-actor continuation
/// resumed, so it summed decoder settle, completion delivery and main-actor
/// scheduling into one value whose meaning also changed with the route. Keeping
/// the stages apart is what lets the 100 ms decoder gate mean the decoder.
///
/// All fields are monotonic `systemUptime` readings; zero means "not observed".
nonisolated struct TimelineTerminalScrubSeekSettleRecord: Equatable, Sendable {
    /// Which finish path serviced the release.
    var route: TimelineTerminalScrubSeekRoute = .none
    /// Which input refused reuse of the completed decode at finger-up.
    ///
    /// `nil` means the record was never opened, which is why it is not folded
    /// into the enum: an unarmed probe must read as unobserved, never as a
    /// verdict. Non-`nil` values are taken under the same lock as `route`, so
    /// the reason and the route always describe one release.
    var reuseRejection: PlaybackSeekPolicy.TerminalScrubReuseRejection?
    /// Whether a finished decode of this exact terminal frame existed anyway,
    /// ignoring the in-flight guard. Only meaningful when `reuseRejection` is
    /// `seek_in_flight`; that combination is the sole case where relaxing the
    /// guard could have saved a decode.
    var completedDecodeMatchedTerminal = false
    /// AVPlayer's own completion verdict for the resolving seek.
    var completed = false
    /// Finger-up, taken as `finishScrubSeek` is entered.
    var requestUptime: TimeInterval = 0
    /// When the resolving seek was handed to AVPlayer. This can precede
    /// `requestUptime` when the release adopted an already running decode.
    var decoderIssueUptime: TimeInterval = 0
    /// When AVPlayer invoked the resolving seek's completion handler.
    var decoderCompletionUptime: TimeInterval = 0
    /// When the caller's release handler actually ran.
    var deliveryUptime: TimeInterval = 0

    static func route(
        preemptsActiveSeek: Bool,
        reusesCompletedSeek: Bool,
        issuesNewSeek: Bool,
        reusesPrimedSeek: Bool = false
    ) -> TimelineTerminalScrubSeekRoute {
        if preemptsActiveSeek {
            return .preemptedActiveSeek
        }
        if reusesCompletedSeek {
            return reusesPrimedSeek ? .primedReuse : .reusedCompletedSeek
        }
        return issuesNewSeek ? .issuedNewSeek : .awaitedActiveSeek
    }

    var hasRequest: Bool { requestUptime > 0 }
    var isDelivered: Bool { deliveryUptime > 0 }
    var issuedDecoderSeek: Bool { decoderIssueUptime > 0 }
    var observedDecoderCompletion: Bool { decoderCompletionUptime > 0 }

    /// A record is only usable when the release was seen and answered.
    var hasObservation: Bool {
        hasRequest && isDelivered && deliveryUptime >= requestUptime
    }

    /// How long AVPlayer spent on the resolving decode itself.
    var decoderDurationMilliseconds: Double {
        guard issuedDecoderSeek, observedDecoderCompletion else { return 0 }
        return Self.milliseconds(from: decoderIssueUptime, to: decoderCompletionUptime)
    }

    /// Finger-up until the decoder held the exact release frame. This is the
    /// value the 100 ms release gate judges; an adopted or reused decode that
    /// was already finished costs zero.
    var decoderSettleMilliseconds: Double {
        guard hasRequest, observedDecoderCompletion else { return 0 }
        return Self.milliseconds(from: requestUptime, to: decoderCompletionUptime)
    }

    /// Decoder completion until the caller's handler ran.
    var completionDeliveryMilliseconds: Double {
        guard observedDecoderCompletion, isDelivered else { return 0 }
        return Self.milliseconds(from: decoderCompletionUptime, to: deliveryUptime)
    }

    /// Finger-up until the caller's handler ran.
    var handlerLatencyMilliseconds: Double {
        guard hasObservation else { return 0 }
        return Self.milliseconds(from: requestUptime, to: deliveryUptime)
    }

    /// Handler until an awaiting main actor observed it. Everything this
    /// measures is main-thread occupancy, not seek work.
    func mainActorPublishMilliseconds(observedUptime: TimeInterval) -> Double {
        guard isDelivered else { return 0 }
        return Self.milliseconds(from: deliveryUptime, to: observedUptime)
    }

    private static func milliseconds(
        from start: TimeInterval,
        to end: TimeInterval
    ) -> Double {
        guard start.isFinite, end.isFinite else { return 0 }
        return max(0, end - start) * 1_000
    }
}
