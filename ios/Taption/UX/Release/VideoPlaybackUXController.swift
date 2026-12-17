import AVFoundation
import Combine
import Foundation
import QuartzCore

nonisolated enum ScrubSeekPlayerPausePolicy {
    static func requiresPause(
        controllerIsPlaying: Bool,
        playerRate: Float,
        timeControlStatus: AVPlayer.TimeControlStatus
    ) -> Bool {
        controllerIsPlaying
            || playerRate != 0
            || timeControlStatus != .paused
    }
}

struct VideoPlaybackDiagnosticEvent: Equatable, Sendable {
    let reason: String
    let timeControlStatus: String
    let reasonForWaitingToPlay: String
    let isPlaybackBufferEmpty: Bool
    let isPlaybackLikelyToKeepUp: Bool
    let isPlaybackBufferFull: Bool
    let sourceFPS: Double?
    let observerFPS: Int
    let droppedVideoFrames: Int?
    let stallCount: Int?
    let observedBitrate: Double?
    /// PLYSTT1129: set only on the `play_progress_check` event.
    var progress: VideoPlaybackProgressCheck? = nil
}

/// PLYSTT1129: what the player did in the first second after a play request.
/// An iPad log showed play requests after speech recognition that never moved
/// the frame; the request-time diagnostic could not tell a player that did
/// not start from time updates that were not delivered.
nonisolated struct VideoPlaybackProgressCheck: Equatable, Sendable {
    enum Verdict: String, Sendable {
        case advancing
        case playerNotAdvancing = "player_not_advancing"
        case timeUpdatesNotDelivered = "time_updates_not_delivered"
    }

    let elapsedSeconds: Double
    let playerAdvanceSeconds: Double
    let rate: Float
    let itemStatus: String
    let itemError: String
    let waitsToMinimizeStalling: Bool
    let deliveredTimeUpdateCount: Int
    let hasRefreshLease: Bool

    /// A player that covered under a quarter of the expected distance did not
    /// start. One that moved while the app received no time update is a
    /// delivery fault.
    var verdict: Verdict {
        let expected = max(0, elapsedSeconds) * Double(max(0.1, rate == 0 ? 1 : rate))
        guard playerAdvanceSeconds >= expected * 0.25 else { return .playerNotAdvancing }
        return deliveredTimeUpdateCount > 0 ? .advancing : .timeUpdatesNotDelivered
    }
}

private struct VideoPlaybackTimeUpdateSample: Equatable, Sendable {
    let currentTime: TimeInterval
    let activelyPlaying: Bool
}

#if DEBUG
nonisolated struct ScrubSeekDecoderDebugSnapshot: Equatable, Sendable {
    let issuedCount: Int
    let completionCount: Int
    let completedSeekReuseCount: Int
    let terminalPreemptCount: Int
    let terminalWaitForActiveCount: Int
    let terminalNewIssueCount: Int
    let lastCompletionLatencyMilliseconds: Double
    /// Deceleration predictions recorded (`AISS_RELEASE_SEEK_PRIMING`).
    var primingIssuedCount = 0
    /// Predictions the finger-up actually consumed without a fresh decode.
    var primingHitCount = 0
    /// Predictions superseded before the release could use them.
    var primingWastedCount = 0
    /// Primes that had to cancel an obsolete in-flight preview decode.
    var primingPreemptedActiveCount = 0
}
#endif

nonisolated struct VideoPlaybackTimeUpdateDeliveryKey: Equatable, Sendable {
    let frame: Int
    let activelyPlaying: Bool
}

nonisolated enum VideoPlaybackTimeUpdateDeliveryPolicy {
    /// AVPlayer can enqueue multiple distinct time samples that still resolve
    /// to the same source-video frame. Downstream playback state is frame
    /// based, so forwarding each sample repeats subtitle/clip projection and
    /// publish work without changing the UI. Keep playback-state transitions
    /// in the key so a pause on the current frame is never swallowed.
    static func key(
        currentTime: TimeInterval,
        activelyPlaying: Bool,
        sourceFPS: Double?
    ) -> VideoPlaybackTimeUpdateDeliveryKey? {
        guard let sourceFPS,
              sourceFPS.isFinite,
              sourceFPS > 0 else {
            // Until metadata resolves the real source FPS, preserve the prior
            // exact-sample behavior rather than assuming a fallback frame rate.
            return nil
        }
        return VideoPlaybackTimeUpdateDeliveryKey(
            frame: FrameClockSync.frame(for: currentTime, fps: sourceFPS),
            activelyPlaying: activelyPlaying
        )
    }
}

final class VideoPlaybackUXController {
    private(set) var player: AVPlayer?
    private(set) var isPlaying = false
    private(set) var playerItemRebuildCount = 0
    private var timeObserverToken: Any?
    private var playbackEndObserver: NSObjectProtocol?
    private var playbackStalledObserver: NSObjectProtocol?
    private var playbackFailedObserver: NSObjectProtocol?
    private var playbackAccessLogObserver: NSObjectProtocol?
    private let timeObserverQueue = DispatchQueue(label: "com.taption.playback.time-observer", qos: .userInitiated)
    private let timeUpdateMailbox = SingleSlotMailbox<VideoPlaybackTimeUpdateSample>()
    private var timeUpdateRefreshCoordinator: SceneDisplayRefreshCoordinator?
    private var timeUpdateRefreshClient: VideoPlaybackRefreshClient?
    private var hasTimeUpdateRefreshLease = false
    private var playProgressCheckGeneration = 0
    private var deliveredTimeUpdateCountSincePlay = 0
    /// Seconds between a play request and its progress check.
    var playProgressCheckDelay: TimeInterval = 1
    private var lastDeliveredTimeUpdateSample: VideoPlaybackTimeUpdateSample?
    private var lastDeliveredTimeUpdateKey: VideoPlaybackTimeUpdateDeliveryKey?
    private var sourceFPS: Double?
    private var onTimeUpdate: (@MainActor (TimeInterval, Bool) -> Void)?
    private var onPlaybackDiagnostic: ((VideoPlaybackDiagnosticEvent) -> Void)?

    /// SPDSLD1205: the session playback speed from the transport's slider.
    private(set) var playbackRate: Float = PlaybackSpeedSliderPolicy.normalRate
    private var playbackRateSubscription: AnyCancellable?

    init(
        refreshCoordinator: SceneDisplayRefreshCoordinator? = nil,
        rateStore: PlaybackRateStore = .shared
    ) {
        timeUpdateRefreshCoordinator = refreshCoordinator
        playbackRate = rateStore.rate
        // The current rate is read above. Dropping the subscription's replay
        // keeps a controller made off the main thread (tests, background
        // preparation) from asserting main-actor isolation during init.
        playbackRateSubscription = rateStore.$rate
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] rate in
                MainActor.assumeIsolated { self?.applyPlaybackRate(rate) }
            }
    }

    /// Applies a new speed at once: the player's default rate always (so
    /// `play()`, loop restarts and fullscreen resume use it), and its live
    /// rate when it is playing.
    func applyPlaybackRate(_ rate: Float) {
        playbackRate = rate
        guard let player else { return }
        player.defaultRate = rate
        if isPlaying, player.rate != 0 {
            player.rate = rate
        }
    }

    deinit {
        tearDownObservers()
    }

    func preparePlayer(
        for url: URL,
        disablePlayer: Bool,
        sourceFPS: Double? = nil,
        onTimeUpdate: @escaping @MainActor (TimeInterval, Bool) -> Void,
        onPlaybackDiagnostic: @escaping (VideoPlaybackDiagnosticEvent) -> Void = { _ in },
        onPlaybackEnded: @escaping () -> Void
    ) -> AVPlayer? {
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return preparePlayer(
            for: asset,
            disablePlayer: disablePlayer,
            sourceFPS: sourceFPS,
            onTimeUpdate: onTimeUpdate,
            onPlaybackDiagnostic: onPlaybackDiagnostic,
            onPlaybackEnded: onPlaybackEnded
        )
    }

    func preparePlayer(
        for asset: AVAsset,
        disablePlayer: Bool,
        sourceFPS: Double? = nil,
        videoComposition: AVVideoComposition? = nil,
        audioMix: AVAudioMix? = nil,
        onTimeUpdate: @escaping @MainActor (TimeInterval, Bool) -> Void,
        onPlaybackDiagnostic: @escaping (VideoPlaybackDiagnosticEvent) -> Void = { _ in },
        onPlaybackEnded: @escaping () -> Void
    ) -> AVPlayer? {
        clear()
        guard !disablePlayer else {
            return nil
        }

        activatePlaybackAudioSessionIfNeeded()

        self.sourceFPS = sourceFPS
        self.onTimeUpdate = onTimeUpdate
        self.onPlaybackDiagnostic = onPlaybackDiagnostic
        let newPlayer = Self.makeLightweightPlayer(
            for: asset,
            videoComposition: videoComposition,
            audioMix: audioMix
        )
        playerItemRebuildCount += 1
        newPlayer.defaultRate = playbackRate
        player = newPlayer
        installObservers(
            for: newPlayer,
            onPlaybackEnded: onPlaybackEnded
        )
        return newPlayer
    }

    func consumePlayerItemRebuildCount() -> Int {
        let count = playerItemRebuildCount
        playerItemRebuildCount = 0
        return count
    }

    func play(
        emitsStartupDiagnostic: Bool = true,
        startsImmediately: Bool = false
    ) {
        guard let player else { return }
        // CORE UX FEATURE: voice capture paths switch the shared audio session to
        // record mode. Playback must always restore a movie-playback session before
        // asking AVPlayer to resume, or the video player can appear stuck after speech input.
        // 삭제 금지: this is the recovery path that keeps video playback working after
        // voice recognition / live VAD sessions finish or fail.
        activatePlaybackAudioSessionIfNeeded()
        if startsImmediately || VideoPreviewPerformancePolicy.minimizesStartupLatency {
            player.automaticallyWaitsToMinimizeStalling = false
            player.playImmediately(atRate: playbackRate)
        } else {
            player.defaultRate = playbackRate
            player.play()
        }
        isPlaying = true
        startTimeUpdateRefreshLease()
        if emitsStartupDiagnostic {
            emitPlaybackDiagnostic(reason: "play_requested", includeAccessLog: false)
        }
        schedulePlayProgressCheck(for: player)
    }

    /// PLYSTT1129: one check per play request, dropped if playback was paused
    /// or the player was replaced before it fires.
    private func schedulePlayProgressCheck(for player: AVPlayer) {
        playProgressCheckGeneration += 1
        let generation = playProgressCheckGeneration
        deliveredTimeUpdateCountSincePlay = 0
        let startTime = player.currentTime().seconds
        let startUptime = ProcessInfo.processInfo.systemUptime
        DispatchQueue.main.asyncAfter(deadline: .now() + playProgressCheckDelay) { [weak self, weak player] in
            MainActor.assumeIsolated {
                guard let self, let player,
                      self.playProgressCheckGeneration == generation,
                      self.isPlaying, self.player === player else { return }
                let item = player.currentItem
                let itemStatus: String
                switch item?.status {
                case .readyToPlay: itemStatus = "ready_to_play"
                case .failed: itemStatus = "failed"
                case .unknown: itemStatus = "unknown"
                case nil: itemStatus = "no_item"
                @unknown default: itemStatus = "unknown"
                }
                let now = player.currentTime().seconds
                let check = VideoPlaybackProgressCheck(
                    elapsedSeconds: ProcessInfo.processInfo.systemUptime - startUptime,
                    playerAdvanceSeconds: now.isFinite && startTime.isFinite ? now - startTime : 0,
                    rate: player.rate,
                    itemStatus: itemStatus,
                    itemError: item?.error.map { String(describing: $0) } ?? "none",
                    waitsToMinimizeStalling: player.automaticallyWaitsToMinimizeStalling,
                    deliveredTimeUpdateCount: self.deliveredTimeUpdateCountSincePlay,
                    hasRefreshLease: self.hasTimeUpdateRefreshLease
                )
                self.emitPlaybackDiagnostic(reason: "play_progress_check", includeAccessLog: false, progress: check)
            }
        }
    }

    @discardableResult
    func prerollForImmediatePlayback(rate: Float = 1) -> Bool {
        guard let player else { return false }
        activatePlaybackAudioSessionIfNeeded()
        player.preroll(atRate: max(0.1, rate)) { _ in }
        return true
    }

    func pause() {
        playProgressCheckGeneration += 1
        player?.pause()
        isPlaying = false
        drainTimeUpdateMailbox()
        stopTimeUpdateRefreshLease()
    }

    func seek(
        to time: CMTime,
        tolerance: CMTime,
        cancelsPendingSeeks: Bool = true,
        completionHandler: (@Sendable (Bool) -> Void)? = nil
    ) {
        // Invalidate the scrub generation first, then wait for its serial
        // submission queue to observe that invalidation. Otherwise a block
        // that was already queued by the finger path can submit one stale
        // AVPlayer seek after this release-time exact seek.
        resetScrubSeekCoalescing()
        scrubSeekQueue.sync {}
        // A seek moves the player on its own, so the distance since Play no
        // longer says whether playback started: drop the pending check.
        playProgressCheckGeneration += 1
        if cancelsPendingSeeks {
            player?.currentItem?.cancelPendingSeeks()
        }
        if let player {
            if let completionHandler {
                player.seek(
                    to: time,
                    toleranceBefore: tolerance,
                    toleranceAfter: tolerance,
                    completionHandler: completionHandler
                )
            } else {
                player.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance)
            }
        } else {
            completionHandler?(false)
        }
        pause()
    }

    // MARK: - Scrub seek (in-flight coalescing)

    /// Owner-reported fullscreen scrub fix: instead of a fixed low-rate
    /// interval throttle (which made fit-to-view scrubbing update the video
    /// only ~4x/sec), scrub seeks coalesce on seek COMPLETION — while one
    /// seek is decoding, only the latest requested frame is kept pending and
    /// is issued the moment the player finishes. Low-end devices therefore
    /// self-throttle to their decode speed and ProMotion devices track the
    /// finger at full rate.
    private let scrubSeekLock = NSLock()
    private let scrubSeekQueue = DispatchQueue(
        label: "com.taption.playback.scrub-seek",
        qos: .userInteractive
    )
    private struct ScrubSeekRequest: @unchecked Sendable {
        let time: CMTime
        let tolerance: CMTime
    }

    private final class ScrubSeekCompletionBox: @unchecked Sendable {
        private let handler: @Sendable (Bool) -> Void

        init(_ handler: @escaping @Sendable (Bool) -> Void) {
            self.handler = handler
        }

        func callAsFunction(_ completed: Bool) {
            handler(completed)
        }
    }

    private struct TerminalScrubSeek: @unchecked Sendable {
        let request: ScrubSeekRequest
        let completion: ScrubSeekCompletionBox
    }

    private var isScrubSeekSessionActive = false
    private var isScrubSeekInFlight = false
    private var activeScrubSeek: ScrubSeekRequest?
    private var pendingScrubSeek: ScrubSeekRequest?
    private var completedScrubSeek: ScrubSeekRequest?
    private var terminalScrubSeek: TerminalScrubSeek?
    /// The exact frame the opt-in deceleration prime predicted for finger-up.
    /// Only a release on this identical time/tolerance may be attributed to it.
    private var primedScrubSeek: ScrubSeekRequest?
    private var scrubSeekGeneration: UInt64 = 0
    #if DEBUG
    private var scrubSeekDebugPrimingIssuedCount = 0
    private var scrubSeekDebugPrimingHitCount = 0
    private var scrubSeekDebugPrimingWastedCount = 0
    private var scrubSeekDebugPrimingPreemptCount = 0
    private var scrubSeekDebugIssuedCount = 0
    private var scrubSeekDebugCompletionCount = 0
    private var scrubSeekDebugCompletedReuseCount = 0
    private var scrubSeekDebugTerminalPreemptCount = 0
    private var scrubSeekDebugTerminalWaitForActiveCount = 0
    private var scrubSeekDebugTerminalNewIssueCount = 0
    private var scrubSeekDebugLastCompletionLatencyMS = 0.0
    private var scrubSeekDebugLastIssueUptime: TimeInterval = 0
    private var scrubSeekDebugTerminalSettle = TimelineTerminalScrubSeekSettleRecord()

    func resetScrubSeekDecoderDebugSnapshot() {
        scrubSeekLock.lock()
        scrubSeekDebugPrimingIssuedCount = 0
        scrubSeekDebugPrimingHitCount = 0
        scrubSeekDebugPrimingWastedCount = 0
        scrubSeekDebugPrimingPreemptCount = 0
        scrubSeekDebugIssuedCount = 0
        scrubSeekDebugCompletionCount = 0
        scrubSeekDebugCompletedReuseCount = 0
        scrubSeekDebugTerminalPreemptCount = 0
        scrubSeekDebugTerminalWaitForActiveCount = 0
        scrubSeekDebugTerminalNewIssueCount = 0
        scrubSeekDebugLastCompletionLatencyMS = 0
        scrubSeekDebugLastIssueUptime = 0
        scrubSeekDebugTerminalSettle = TimelineTerminalScrubSeekSettleRecord()
        scrubSeekLock.unlock()
    }

    /// Stage timestamps for the most recent finger-up scrub seek.
    ///
    /// Read after the release completion has been observed. `hasObservation`
    /// is false until then, and callers must fall back to their own wall
    /// measurement rather than treating an unfilled record as a fast release.
    func terminalScrubSeekSettleSnapshot() -> TimelineTerminalScrubSeekSettleRecord {
        scrubSeekLock.lock()
        defer { scrubSeekLock.unlock() }
        return scrubSeekDebugTerminalSettle
    }

    /// Opens a new stage record at finger-up. The lock is already held by the
    /// caller, which is what keeps the route and the request timestamp from
    /// describing two different releases.
    private func beginTerminalScrubSeekSettleLocked(
        route: TimelineTerminalScrubSeekRoute,
        reuseRejection: PlaybackSeekPolicy.TerminalScrubReuseRejection,
        completedDecodeMatchedTerminal: Bool,
        requestUptime: TimeInterval
    ) {
        scrubSeekDebugTerminalSettle = TimelineTerminalScrubSeekSettleRecord(
            route: route,
            reuseRejection: reuseRejection,
            completedDecodeMatchedTerminal: completedDecodeMatchedTerminal,
            completed: false,
            requestUptime: requestUptime,
            decoderIssueUptime: 0,
            decoderCompletionUptime: 0,
            deliveryUptime: 0
        )
    }

    /// Closes the open stage record as its handler is invoked. Only the first
    /// delivery counts: a replaced or interrupted terminal completion must not
    /// overwrite the release it superseded.
    private func recordTerminalScrubSeekDelivery(
        completed: Bool,
        decoderIssueUptime: TimeInterval,
        decoderCompletionUptime: TimeInterval
    ) {
        let deliveryUptime = ProcessInfo.processInfo.systemUptime
        scrubSeekLock.lock()
        defer { scrubSeekLock.unlock() }
        guard scrubSeekDebugTerminalSettle.hasRequest,
              !scrubSeekDebugTerminalSettle.isDelivered else {
            return
        }
        scrubSeekDebugTerminalSettle.completed = completed
        scrubSeekDebugTerminalSettle.decoderIssueUptime = decoderIssueUptime
        scrubSeekDebugTerminalSettle.decoderCompletionUptime =
            decoderCompletionUptime
        scrubSeekDebugTerminalSettle.deliveryUptime = deliveryUptime
    }

    func scrubSeekDecoderDebugSnapshot() -> ScrubSeekDecoderDebugSnapshot {
        scrubSeekLock.lock()
        defer { scrubSeekLock.unlock() }
        return ScrubSeekDecoderDebugSnapshot(
            issuedCount: scrubSeekDebugIssuedCount,
            completionCount: scrubSeekDebugCompletionCount,
            completedSeekReuseCount: scrubSeekDebugCompletedReuseCount,
            terminalPreemptCount: scrubSeekDebugTerminalPreemptCount,
            terminalWaitForActiveCount:
                scrubSeekDebugTerminalWaitForActiveCount,
            terminalNewIssueCount: scrubSeekDebugTerminalNewIssueCount,
            lastCompletionLatencyMilliseconds:
                scrubSeekDebugLastCompletionLatencyMS,
            primingIssuedCount: scrubSeekDebugPrimingIssuedCount,
            primingHitCount: scrubSeekDebugPrimingHitCount,
            primingWastedCount: scrubSeekDebugPrimingWastedCount,
            primingPreemptedActiveCount: scrubSeekDebugPrimingPreemptCount
        )
    }
    #endif

    /// - Parameter primesTerminalSeek: opt-in deceleration prediction
    ///   (`AISS_RELEASE_SEEK_PRIMING`). The request is recorded as the predicted
    ///   release frame and, when an obsolete preview decode is in flight, that
    ///   decode is preempted so the predicted frame starts decoding before
    ///   finger-up instead of after it. Everything else — the exact tolerance,
    ///   the coalescing rules, the release routes — is unchanged, so a wrong
    ///   prediction costs one preview decode and nothing else.
    func scrubSeek(
        to time: CMTime,
        tolerance: CMTime,
        primesTerminalSeek: Bool = false
    ) {
        guard let player else { return }
        let request = ScrubSeekRequest(time: time, tolerance: tolerance)
        // Keep decoder state arbitration off the input callback. AVPlayer seek
        // completions arrive on their own queue and briefly own
        // `scrubSeekLock`; taking that same lock on every touch sample made the
        // main actor wait for decoder bookkeeping. Serial submission preserves
        // input order while the synchronous caller only posts the newest frame.
        scrubSeekQueue.async { [weak self] in
            self?.performScrubSeek(
                on: player,
                request: request,
                primesTerminalSeek: primesTerminalSeek
            )
        }
    }

    private func performScrubSeek(
        on player: AVPlayer,
        request: ScrubSeekRequest,
        primesTerminalSeek: Bool
    ) {
        let shouldPausePlayer: Bool
        let shouldIssueSeek: Bool
        var shouldCancelActiveSeek = false
        var generation: UInt64
        let interruptedTerminalCompletion: ScrubSeekCompletionBox?
        scrubSeekLock.lock()
        interruptedTerminalCompletion = terminalScrubSeek?.completion
        if terminalScrubSeek != nil {
            // A new finger-down supersedes a release still waiting on the
            // decoder. Its old completion must not terminate the new session.
            scrubSeekGeneration &+= 1
            isScrubSeekSessionActive = false
            isScrubSeekInFlight = false
            activeScrubSeek = nil
            pendingScrubSeek = nil
            completedScrubSeek = nil
            terminalScrubSeek = nil
            if primedScrubSeek != nil {
                // The previous gesture's prediction dies with its session.
                primedScrubSeek = nil
                #if DEBUG
                scrubSeekDebugPrimingWastedCount += 1
                #endif
            }
        }
        shouldPausePlayer = !isScrubSeekSessionActive
        isScrubSeekSessionActive = true
        generation = scrubSeekGeneration
        if primesTerminalSeek {
            let action = PlaybackSeekPolicy.primingAction(
                isSeekInFlight: isScrubSeekInFlight,
                activeTime: activeScrubSeek?.time,
                activeTolerance: activeScrubSeek?.tolerance,
                completedTime: completedScrubSeek?.time,
                completedTolerance: completedScrubSeek?.tolerance,
                primedTime: request.time,
                primedTolerance: request.tolerance
            )
            notePrimedScrubSeekLocked(request, action: action)
            switch action {
            case .alreadyDecoded, .adoptActiveSeek:
                // The predicted frame already owns the decoder. Re-issuing the
                // identical exact seek would repeat a random-access decode.
                // Any queued request is older than this input frame, so letting
                // it run after the adopted decode would only replace the newest
                // preview frame with a stale one.
                pendingScrubSeek = nil
                shouldIssueSeek = false
            case .preemptActiveSeek:
                // Same decision the release would make later, taken early. The
                // cancelled decode targeted an obsolete preview frame.
                scrubSeekGeneration &+= 1
                generation = scrubSeekGeneration
                isScrubSeekInFlight = true
                activeScrubSeek = request
                pendingScrubSeek = nil
                completedScrubSeek = nil
                shouldCancelActiveSeek = true
                shouldIssueSeek = true
            case .issueNewSeek:
                isScrubSeekInFlight = true
                activeScrubSeek = request
                shouldIssueSeek = true
            }
        } else if isScrubSeekInFlight {
            // A different target supersedes the prediction; it can no longer be
            // credited with the release.
            discardPrimedScrubSeekLocked(matching: request)
            pendingScrubSeek = request
            shouldIssueSeek = false
        } else {
            discardPrimedScrubSeekLocked(matching: request)
            isScrubSeekInFlight = true
            activeScrubSeek = request
            shouldIssueSeek = true
        }
        scrubSeekLock.unlock()
        if interruptedTerminalCompletion != nil {
            #if DEBUG
            // A new finger-down ended the previous release before its decoder
            // settled. Close that record as not completed instead of leaving it
            // open, so a later reader cannot mistake it for the current one.
            recordTerminalScrubSeekDelivery(
                completed: false,
                decoderIssueUptime: 0,
                decoderCompletionUptime: 0
            )
            #endif
            interruptedTerminalCompletion?(false)
        }

        // Pause once at scrub-session entry. The old recursive completion path
        // called `pause()` for every decoded preview frame, repeatedly draining
        // the time mailbox and changing its scene-refresh lease on the main actor.
        if shouldPausePlayer,
           ScrubSeekPlayerPausePolicy.requiresPause(
               controllerIsPlaying: isPlaying,
               playerRate: player.rate,
               timeControlStatus: player.timeControlStatus
           ) {
            if isPlaying {
                pause()
            } else {
                player.pause()
            }
        }
        guard shouldIssueSeek else { return }
        issueScrubSeek(
            on: player,
            request: request,
            generation: generation,
            // A prime runs mid-drag, so its cancellation must not cost the input
            // thread an AVFoundation call: it is ordered ahead of the primed
            // seek on the same serial submission queue instead.
            cancelsPendingSeeks: shouldCancelActiveSeek
        )
    }

    /// Records the predicted release frame. The lock is already held so the
    /// prediction and the decoder state it was based on describe one instant.
    private func notePrimedScrubSeekLocked(
        _ request: ScrubSeekRequest,
        action: PlaybackSeekPolicy.TimelineScrubPrimingAction
    ) {
        if let primedScrubSeek,
           !Self.requestsMatch(primedScrubSeek, request) {
            // The gesture moved on before the previous prediction was used.
            #if DEBUG
            scrubSeekDebugPrimingWastedCount += 1
            #endif
        }
        primedScrubSeek = request
        #if DEBUG
        scrubSeekDebugPrimingIssuedCount += 1
        if action == .preemptActiveSeek {
            scrubSeekDebugPrimingPreemptCount += 1
        }
        #else
        _ = action
        #endif
    }

    /// Drops a prediction that a different target has superseded. A prediction
    /// the release cannot consume must be counted as wasted, never as a hit.
    private func discardPrimedScrubSeekLocked(matching request: ScrubSeekRequest) {
        guard let primedScrubSeek,
              !Self.requestsMatch(primedScrubSeek, request) else {
            return
        }
        self.primedScrubSeek = nil
        #if DEBUG
        scrubSeekDebugPrimingWastedCount += 1
        #endif
    }

    /// Closes the prediction at finger-up and reports whether the release
    /// consumed it.
    private func resolvePrimedScrubSeekLocked(
        terminal request: ScrubSeekRequest,
        reusesCompletedSeek: Bool,
        preemptsActiveSeek: Bool,
        issuesNewSeek: Bool
    ) -> Bool {
        guard let primedScrubSeek else { return false }
        let matches = Self.requestsMatch(primedScrubSeek, request)
        let consumed = PlaybackSeekPolicy.terminalScrubConsumedPrimedSeek(
            primedMatchesTerminal: matches,
            reusesCompletedSeek: reusesCompletedSeek,
            preemptsActiveSeek: preemptsActiveSeek,
            issuesNewSeek: issuesNewSeek
        )
        self.primedScrubSeek = nil
        #if DEBUG
        if consumed {
            scrubSeekDebugPrimingHitCount += 1
        } else {
            scrubSeekDebugPrimingWastedCount += 1
        }
        #endif
        return consumed && reusesCompletedSeek
    }

    /// Ends a scrub without cancelling and re-submitting the same last frame.
    /// Every intermediate timeline seek is exact, so when finger-up matches
    /// the active request its existing decoder completion is the exact release
    /// completion. If the final coordinate changed, preempt the obsolete
    /// in-flight decode so long-GOP media does not serialize two random-access
    /// decodes after finger-up.
    func finishScrubSeek(
        to time: CMTime,
        tolerance: CMTime,
        completionHandler: @escaping @Sendable (Bool) -> Void
    ) {
        let terminalRequestUptime = ProcessInfo.processInfo.systemUptime
        guard let player else {
            #if DEBUG
            scrubSeekLock.lock()
            beginTerminalScrubSeekSettleLocked(
                route: .playerUnavailable,
                reuseRejection: .noCompletedDecode,
                completedDecodeMatchedTerminal: false,
                requestUptime: terminalRequestUptime
            )
            scrubSeekLock.unlock()
            recordTerminalScrubSeekDelivery(
                completed: false,
                decoderIssueUptime: 0,
                decoderCompletionUptime: terminalRequestUptime
            )
            #endif
            completionHandler(false)
            return
        }
        let request = ScrubSeekRequest(time: time, tolerance: tolerance)
        scrubSeekQueue.async { [weak self] in
            guard let self else {
                completionHandler(false)
                return
            }
            self.performFinishScrubSeek(
                on: player,
                request: request,
                terminalRequestUptime: terminalRequestUptime,
                completionHandler: completionHandler
            )
        }
    }

    private func performFinishScrubSeek(
        on player: AVPlayer,
        request: ScrubSeekRequest,
        terminalRequestUptime: TimeInterval,
        completionHandler: @escaping @Sendable (Bool) -> Void
    ) {
        let shouldPausePlayer: Bool
        var shouldIssueSeek = false
        let shouldCancelActiveSeek: Bool
        let reusesCompletedSeek: Bool
        var generation: UInt64
        let replacedTerminalCompletion: ScrubSeekCompletionBox?
        scrubSeekLock.lock()
        replacedTerminalCompletion = terminalScrubSeek?.completion
        shouldPausePlayer = !isScrubSeekSessionActive
        isScrubSeekSessionActive = true
        generation = scrubSeekGeneration
        shouldCancelActiveSeek = PlaybackSeekPolicy.terminalScrubShouldPreemptActiveSeek(
            isSeekInFlight: isScrubSeekInFlight,
            activeTime: activeScrubSeek?.time,
            activeTolerance: activeScrubSeek?.tolerance,
            terminalTime: request.time,
            terminalTolerance: request.tolerance
        )
        // One evaluation answers both the decision and the reason it took, so a
        // logged refusal can never name an input the release did not consult.
        let reuseRejection = PlaybackSeekPolicy.terminalScrubReuseRejection(
            isSeekInFlight: isScrubSeekInFlight,
            completedTime: completedScrubSeek?.time,
            completedTolerance: completedScrubSeek?.tolerance,
            terminalTime: request.time,
            terminalTolerance: request.tolerance
        )
        reusesCompletedSeek = reuseRejection == .reused
        #if DEBUG
        // Read before the branches below clear `completedScrubSeek`.
        let completedDecodeMatchedTerminal =
            PlaybackSeekPolicy.terminalScrubCompletedDecodeMatchesTerminal(
                completedTime: completedScrubSeek?.time,
                completedTolerance: completedScrubSeek?.tolerance,
                terminalTime: request.time,
                terminalTolerance: request.tolerance
            )
        #endif
        if reusesCompletedSeek {
            #if DEBUG
            scrubSeekDebugCompletedReuseCount += 1
            #endif
            isScrubSeekSessionActive = false
            activeScrubSeek = nil
            pendingScrubSeek = nil
            completedScrubSeek = nil
            terminalScrubSeek = nil
        } else {
            terminalScrubSeek = TerminalScrubSeek(
                request: request,
                completion: ScrubSeekCompletionBox(completionHandler)
            )
        }
        if shouldCancelActiveSeek {
            #if DEBUG
            scrubSeekDebugTerminalPreemptCount += 1
            #endif
            // Any completion from the cancelled request belongs to the old
            // generation and must not consume the new terminal completion.
            scrubSeekGeneration &+= 1
            generation = scrubSeekGeneration
            isScrubSeekInFlight = true
            activeScrubSeek = request
            pendingScrubSeek = nil
            completedScrubSeek = nil
            shouldIssueSeek = true
        } else if reusesCompletedSeek {
            // The exact terminal frame was already decoded by the final
            // intermediate request. Keep the synchronous release commit and
            // avoid a duplicate long-GOP seek.
        } else if isScrubSeekInFlight {
            #if DEBUG
            scrubSeekDebugTerminalWaitForActiveCount += 1
            #endif
            if let activeScrubSeek,
               Self.requestsMatch(activeScrubSeek, request) {
                pendingScrubSeek = nil
            } else {
                pendingScrubSeek = request
            }
            shouldIssueSeek = false
        } else {
            #if DEBUG
            scrubSeekDebugTerminalNewIssueCount += 1
            #endif
            isScrubSeekInFlight = true
            activeScrubSeek = request
            pendingScrubSeek = nil
            shouldIssueSeek = true
        }
        let reusesPrimedSeek = resolvePrimedScrubSeekLocked(
            terminal: request,
            reusesCompletedSeek: reusesCompletedSeek,
            preemptsActiveSeek: shouldCancelActiveSeek,
            issuesNewSeek: shouldIssueSeek
        )
        #if DEBUG
        beginTerminalScrubSeekSettleLocked(
            route: TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: shouldCancelActiveSeek,
                reusesCompletedSeek: reusesCompletedSeek,
                issuesNewSeek: shouldIssueSeek,
                reusesPrimedSeek: reusesPrimedSeek
            ),
            reuseRejection: reuseRejection,
            completedDecodeMatchedTerminal: completedDecodeMatchedTerminal,
            requestUptime: terminalRequestUptime
        )
        #else
        _ = reusesPrimedSeek
        #endif
        scrubSeekLock.unlock()
        replacedTerminalCompletion?(false)

        if reusesCompletedSeek {
            #if DEBUG
            // The decode finished before finger-up, so the release owes the
            // decoder nothing: settle is zero by construction and this hands
            // the caller its answer on the calling thread.
            recordTerminalScrubSeekDelivery(
                completed: true,
                decoderIssueUptime: 0,
                decoderCompletionUptime: terminalRequestUptime
            )
            #endif
            completionHandler(true)
            return
        }
        if shouldCancelActiveSeek {
            player.currentItem?.cancelPendingSeeks()
        }
        if shouldPausePlayer,
           ScrubSeekPlayerPausePolicy.requiresPause(
               controllerIsPlaying: isPlaying,
               playerRate: player.rate,
               timeControlStatus: player.timeControlStatus
           ) {
            if isPlaying {
                pause()
            } else {
                player.pause()
            }
        }
        guard shouldIssueSeek else { return }
        issueScrubSeek(
            on: player,
            request: request,
            generation: generation
        )
    }

    /// AVPlayer owns decoding off-main. Keep the completion-coalesced chain on
    /// that completion context as well; only the latest pending request
    /// survives. Timeline/playhead/subtitle presentation has already advanced
    /// synchronously through the retained render spine on the input thread.
    private func issueScrubSeek(
        on player: AVPlayer,
        request: ScrubSeekRequest,
        generation: UInt64,
        cancelsPendingSeeks: Bool = false
    ) {
        // Issuing AVPlayer's random-access seek from the input/main thread can
        // let its decoder/layer transaction interrupt the same run-loop turn
        // that must move the retained subtitle transcript. Keep the complete
        // seek chain on one user-interactive serial queue; the input thread only
        // replaces the newest pending target under the lock.
        #if DEBUG
        let issuedUptime = ProcessInfo.processInfo.systemUptime
        scrubSeekLock.lock()
        scrubSeekDebugIssuedCount += 1
        // Only one scrub seek is ever in flight, so the newest issue is the one
        // whose completion resolves any registered terminal request.
        scrubSeekDebugLastIssueUptime = issuedUptime
        scrubSeekLock.unlock()
        #endif
        scrubSeekQueue.async { [weak self] in
            guard let self, self.isCurrentScrubSeekGeneration(generation) else {
                return
            }
            if cancelsPendingSeeks {
                player.currentItem?.cancelPendingSeeks()
            }
            player.seek(
                to: request.time,
                toleranceBefore: request.tolerance,
                toleranceAfter: request.tolerance
            ) { [weak self] completed in
                #if DEBUG
                self?.recordScrubSeekDecoderCompletion(
                    issuedUptime: issuedUptime
                )
                #endif
                self?.completeScrubSeek(
                    on: player,
                    request: request,
                    generation: generation,
                    completed: completed
                )
            }
        }
    }

    #if DEBUG
    private func recordScrubSeekDecoderCompletion(
        issuedUptime: TimeInterval
    ) {
        let latencyMS = max(
            0,
            ProcessInfo.processInfo.systemUptime - issuedUptime
        ) * 1_000
        scrubSeekLock.lock()
        scrubSeekDebugCompletionCount += 1
        scrubSeekDebugLastCompletionLatencyMS = latencyMS
        scrubSeekLock.unlock()
    }
    #endif

    private func isCurrentScrubSeekGeneration(_ generation: UInt64) -> Bool {
        scrubSeekLock.lock()
        defer { scrubSeekLock.unlock() }
        return scrubSeekGeneration == generation && isScrubSeekSessionActive
    }

    private func completeScrubSeek(
        on player: AVPlayer,
        request: ScrubSeekRequest,
        generation: UInt64,
        completed: Bool
    ) {
        let next: ScrubSeekRequest?
        let terminalCompletion: ScrubSeekCompletionBox?
        #if DEBUG
        let completionUptime = ProcessInfo.processInfo.systemUptime
        var terminalIssueUptime: TimeInterval = 0
        #endif
        scrubSeekLock.lock()
        guard scrubSeekGeneration == generation else {
            scrubSeekLock.unlock()
            return
        }
        if let terminalScrubSeek,
           Self.requestsMatch(terminalScrubSeek.request, request) {
            terminalCompletion = terminalScrubSeek.completion
            #if DEBUG
            terminalIssueUptime = scrubSeekDebugLastIssueUptime
            #endif
            self.terminalScrubSeek = nil
            activeScrubSeek = nil
            pendingScrubSeek = nil
            completedScrubSeek = nil
            isScrubSeekInFlight = false
            isScrubSeekSessionActive = false
            next = nil
        } else {
            terminalCompletion = nil
            completedScrubSeek = completed ? request : nil
            if completed, terminalScrubSeek == nil, CMTimeCompare(request.tolerance, .zero) == 0,
               let pending = pendingScrubSeek, Self.requestsMatch(pending, request) {
                next = nil
            } else {
                next = pendingScrubSeek
            }
            pendingScrubSeek = nil
            activeScrubSeek = next
            if next == nil {
                isScrubSeekInFlight = false
            }
        }
        scrubSeekLock.unlock()

        if let terminalCompletion {
            #if DEBUG
            recordTerminalScrubSeekDelivery(
                completed: completed,
                decoderIssueUptime: terminalIssueUptime,
                decoderCompletionUptime: completionUptime
            )
            #endif
            terminalCompletion(completed)
            return
        }
        guard let next else { return }
        issueScrubSeek(
            on: player,
            request: next,
            generation: generation
        )
    }

    func resetScrubSeekCoalescing() {
        // Drain every already-posted input decision before invalidating the
        // generation. A stale decision can then enqueue only an old-generation
        // decoder submission, which the submission guard drops.
        scrubSeekQueue.sync {
            resetScrubSeekCoalescingOnSubmissionQueue()
        }
    }

    private func resetScrubSeekCoalescingOnSubmissionQueue() {
        let terminalCompletion: ScrubSeekCompletionBox?
        scrubSeekLock.lock()
        terminalCompletion = terminalScrubSeek?.completion
        scrubSeekGeneration &+= 1
        isScrubSeekSessionActive = false
        isScrubSeekInFlight = false
        activeScrubSeek = nil
        pendingScrubSeek = nil
        completedScrubSeek = nil
        terminalScrubSeek = nil
        if primedScrubSeek != nil {
            primedScrubSeek = nil
            #if DEBUG
            scrubSeekDebugPrimingWastedCount += 1
            #endif
        }
        scrubSeekLock.unlock()
        if terminalCompletion != nil {
            #if DEBUG
            recordTerminalScrubSeekDelivery(
                completed: false,
                decoderIssueUptime: 0,
                decoderCompletionUptime: 0
            )
            #endif
            terminalCompletion?(false)
        }
    }

    private static func requestsMatch(
        _ lhs: ScrubSeekRequest,
        _ rhs: ScrubSeekRequest
    ) -> Bool {
        CMTimeCompare(lhs.time, rhs.time) == 0
            && CMTimeCompare(lhs.tolerance, rhs.tolerance) == 0
    }

    func seekForLoop(to time: CMTime, tolerance: CMTime, cancelsPendingSeeks: Bool = true) {
        guard let player else { return }
        playProgressCheckGeneration += 1
        if cancelsPendingSeeks {
            player.currentItem?.cancelPendingSeeks()
        }
        player.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance)
        if isPlaying {
            player.play()
        }
    }

    func syncPlaybackActive(_ playing: Bool) {
        isPlaying = playing
        if playing {
            startTimeUpdateRefreshLease()
        } else {
            drainTimeUpdateMailbox()
            stopTimeUpdateRefreshLease()
        }
    }

    func tearDownObservers() {
        if let timeObserverToken {
            player?.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        stopTimeUpdateRefreshLease()
        timeUpdateMailbox.clear()
        lastDeliveredTimeUpdateSample = nil
        lastDeliveredTimeUpdateKey = nil
        if let playbackEndObserver {
            NotificationCenter.default.removeObserver(playbackEndObserver)
            self.playbackEndObserver = nil
        }
        if let playbackStalledObserver {
            NotificationCenter.default.removeObserver(playbackStalledObserver)
            self.playbackStalledObserver = nil
        }
        if let playbackFailedObserver {
            NotificationCenter.default.removeObserver(playbackFailedObserver)
            self.playbackFailedObserver = nil
        }
        if let playbackAccessLogObserver {
            NotificationCenter.default.removeObserver(playbackAccessLogObserver)
            self.playbackAccessLogObserver = nil
        }
    }

    func clear() {
        pause()
        tearDownObservers()
        resetScrubSeekCoalescing()
        player = nil
        isPlaying = false
        sourceFPS = nil
        onTimeUpdate = nil
        onPlaybackDiagnostic = nil
    }

    func updateSourceFPS(_ fps: Double?) {
        sourceFPS = fps
        reinstallTimeObserver()
    }

    @discardableResult
    func refreshPlaybackObservationAfterExternalPresentation() -> Bool {
        guard let player else {
            syncPlaybackActive(false)
            return false
        }

        activatePlaybackAudioSessionIfNeeded()
        reinstallTimeObserver()
        let remainsActivelyPlaying = player.rate > 0
            || player.timeControlStatus == .playing
            || (player.timeControlStatus == .waitingToPlayAtSpecifiedRate && isPlaying)
        syncPlaybackActive(remainsActivelyPlaying)
        emitPlaybackDiagnostic(reason: "external_presentation_recovery")
        return remainsActivelyPlaying
    }

    private func installObservers(
        for player: AVPlayer,
        onPlaybackEnded: @escaping () -> Void
    ) {
        reinstallTimeObserver()

        playbackEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            self?.syncPlaybackActive(false)
            onPlaybackEnded()
        }
        playbackStalledObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemPlaybackStalled,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            self?.emitPlaybackDiagnostic(reason: "playback_stalled", includeAccessLog: true)
        }
        playbackFailedObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemFailedToPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            self?.emitPlaybackDiagnostic(reason: "failed_to_play_to_end", includeAccessLog: true)
        }
        playbackAccessLogObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemNewAccessLogEntry,
            object: player.currentItem,
            queue: .main
        ) { [weak self] _ in
            self?.emitPlaybackDiagnostic(reason: "access_log", includeAccessLog: true)
        }
    }

    private static func makeLightweightPlayer(
        for asset: AVAsset,
        videoComposition: AVVideoComposition?,
        audioMix: AVAudioMix?
    ) -> AVPlayer {
        let item = AVPlayerItem(asset: asset)
        item.videoComposition = videoComposition
        item.audioMix = audioMix
        // SPDSLD1205: speech keeps its pitch over the slider's whole range.
        // The default time-domain algorithm only covers 0.5x to 2x, and the
        // simulator ignored a change made after the item joined a player, so
        // it is set here, once, before that.
        item.audioTimePitchAlgorithm = .spectral
        item.preferredForwardBufferDuration = VideoPreviewPerformancePolicy.preferredForwardBufferDuration
        VideoPreviewPerformancePolicy.applyPreviewTuning(to: item)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.actionAtItemEnd = .pause
        newPlayer.automaticallyWaitsToMinimizeStalling = VideoPreviewPerformancePolicy.waitsToMinimizeStalling
        return newPlayer
    }

    private func reinstallTimeObserver() {
        guard let player,
              onTimeUpdate != nil else { return }
        if let timeObserverToken {
            player.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        timeUpdateMailbox.clear()
        lastDeliveredTimeUpdateSample = nil
        lastDeliveredTimeUpdateKey = nil
        let interval = PlaybackRefreshClock.observerInterval(forSourceFPS: sourceFPS)
        let mailbox = timeUpdateMailbox
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: timeObserverQueue) { [weak player] time in
            let activelyPlaying = (player?.rate ?? 0) > 0 ||
                player?.timeControlStatus == .playing
            mailbox.post(VideoPlaybackTimeUpdateSample(
                currentTime: FrameTimeQuantizer.seconds(from: time),
                activelyPlaying: activelyPlaying
            ))
        }
        if isPlaying {
            startTimeUpdateRefreshLease()
        }
    }

    private func startTimeUpdateRefreshLease() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.startTimeUpdateRefreshLease()
            }
            return
        }
        MainActor.assumeIsolated {
            guard !hasTimeUpdateRefreshLease else { return }
            let coordinator = timeUpdateRefreshCoordinator
                ?? SceneDisplayRefreshCoordinatorRegistry.shared.coordinator(
                    for: .current
                )
            let refreshClient = timeUpdateRefreshClient
                ?? VideoPlaybackRefreshClient(target: self)
            timeUpdateRefreshCoordinator = coordinator
            timeUpdateRefreshClient = refreshClient
            coordinator.acquireContinuousLease(
                reason: .videoPlaybackTimeMailbox,
                client: refreshClient
            )
            hasTimeUpdateRefreshLease = true
        }
    }

    private func stopTimeUpdateRefreshLease() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.stopTimeUpdateRefreshLease()
            }
            return
        }
        MainActor.assumeIsolated {
            guard hasTimeUpdateRefreshLease else { return }
            if let refreshClient = timeUpdateRefreshClient {
                timeUpdateRefreshCoordinator?.releaseLease(refreshClient)
            }
            hasTimeUpdateRefreshLease = false
        }
    }

    fileprivate func sharedDisplayRefreshDidTick(
        _ tick: SceneDisplayRefreshTick
    ) {
        _ = tick
        drainTimeUpdateMailbox()
    }

    private func drainTimeUpdateMailbox() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.drainTimeUpdateMailbox()
            }
            return
        }
        guard let sample = timeUpdateMailbox.takeLatest(),
              let onTimeUpdate else { return }
        if let key = VideoPlaybackTimeUpdateDeliveryPolicy.key(
            currentTime: sample.currentTime,
            activelyPlaying: sample.activelyPlaying,
            sourceFPS: sourceFPS
        ) {
            guard key != lastDeliveredTimeUpdateKey else { return }
            lastDeliveredTimeUpdateKey = key
        } else {
            guard sample != lastDeliveredTimeUpdateSample else { return }
        }
        lastDeliveredTimeUpdateSample = sample
        deliveredTimeUpdateCountSincePlay += 1
        NLEReactiveBodyInstrumentationPolicy.logPlaybackTick(source: "video_playback_ux_controller")
        NLEReactiveBodyInstrumentationPolicy.logPlaybackTickMainHop(
            source: "video_playback_ux_controller",
            allocated: false
        )
        MainActor.assumeIsolated {
            onTimeUpdate(sample.currentTime, sample.activelyPlaying)
        }
    }

    private func emitPlaybackDiagnostic(
        reason: String,
        includeAccessLog: Bool = true,
        progress: VideoPlaybackProgressCheck? = nil
    ) {
        guard let player,
              let onPlaybackDiagnostic else { return }
        let item = player.currentItem
        let accessLogEvent = includeAccessLog ? item?.accessLog()?.events.last : nil
        let event = VideoPlaybackDiagnosticEvent(
            reason: reason,
            timeControlStatus: Self.timeControlStatusDescription(player.timeControlStatus),
            reasonForWaitingToPlay: player.reasonForWaitingToPlay?.rawValue ?? "none",
            isPlaybackBufferEmpty: item?.isPlaybackBufferEmpty ?? false,
            isPlaybackLikelyToKeepUp: item?.isPlaybackLikelyToKeepUp ?? false,
            isPlaybackBufferFull: item?.isPlaybackBufferFull ?? false,
            sourceFPS: sourceFPS,
            observerFPS: PlaybackRefreshClock.observerFPS(forSourceFPS: sourceFPS),
            droppedVideoFrames: accessLogEvent?.numberOfDroppedVideoFrames,
            stallCount: accessLogEvent?.numberOfStalls,
            observedBitrate: accessLogEvent?.observedBitrate,
            progress: progress
        )
        onPlaybackDiagnostic(event)
    }

    private static func timeControlStatusDescription(_ status: AVPlayer.TimeControlStatus) -> String {
        switch status {
        case .paused:
            return "paused"
        case .waitingToPlayAtSpecifiedRate:
            return "waiting"
        case .playing:
            return "playing"
        @unknown default:
            return "unknown"
        }
    }

    private func activatePlaybackAudioSessionIfNeeded() {
        AudioSessionManager.activatePlaybackSession()
    }
}

@MainActor
private final class VideoPlaybackRefreshClient: SceneDisplayRefreshClient {
    private weak var target: VideoPlaybackUXController?

    init(target: VideoPlaybackUXController) {
        self.target = target
    }

    func sceneDisplayRefreshDidTick(_ tick: SceneDisplayRefreshTick) {
        target?.sharedDisplayRefreshDidTick(tick)
    }
}
