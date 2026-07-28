import AVFoundation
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
    private var timeUpdateDisplayLink: CADisplayLink?
    private var timeUpdateDisplayLinkTargetProxy: VideoPlaybackUXControllerDisplayLinkProxy?
    private var lastDeliveredTimeUpdateSample: VideoPlaybackTimeUpdateSample?
    private var lastDeliveredTimeUpdateKey: VideoPlaybackTimeUpdateDeliveryKey?
    private var sourceFPS: Double?
    private var onTimeUpdate: (@MainActor (TimeInterval, Bool) -> Void)?
    private var onPlaybackDiagnostic: ((VideoPlaybackDiagnosticEvent) -> Void)?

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
        let newPlayer = Self.makeLightweightPlayer(for: asset)
        playerItemRebuildCount += 1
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
            player.playImmediately(atRate: 1)
        } else {
            player.play()
        }
        isPlaying = true
        startTimeUpdateDisplayLink()
        if emitsStartupDiagnostic {
            emitPlaybackDiagnostic(reason: "play_requested", includeAccessLog: false)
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
        player?.pause()
        isPlaying = false
        drainTimeUpdateMailbox()
        stopTimeUpdateDisplayLink()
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
    private var scrubSeekGeneration: UInt64 = 0
    #if DEBUG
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
        requestUptime: TimeInterval
    ) {
        scrubSeekDebugTerminalSettle = TimelineTerminalScrubSeekSettleRecord(
            route: route,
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
                scrubSeekDebugLastCompletionLatencyMS
        )
    }
    #endif

    func scrubSeek(to time: CMTime, tolerance: CMTime) {
        guard let player else { return }
        let request = ScrubSeekRequest(time: time, tolerance: tolerance)
        let shouldPausePlayer: Bool
        let shouldIssueSeek: Bool
        let generation: UInt64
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
        }
        shouldPausePlayer = !isScrubSeekSessionActive
        isScrubSeekSessionActive = true
        generation = scrubSeekGeneration
        if isScrubSeekInFlight {
            pendingScrubSeek = request
            shouldIssueSeek = false
        } else {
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
        // the time mailbox and touching CADisplayLink on the main actor.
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
        #if DEBUG
        let terminalRequestUptime = ProcessInfo.processInfo.systemUptime
        #endif
        guard let player else {
            #if DEBUG
            scrubSeekLock.lock()
            beginTerminalScrubSeekSettleLocked(
                route: .playerUnavailable,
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
        reusesCompletedSeek = PlaybackSeekPolicy.terminalScrubCanReuseCompletedSeek(
            isSeekInFlight: isScrubSeekInFlight,
            completedTime: completedScrubSeek?.time,
            completedTolerance: completedScrubSeek?.tolerance,
            terminalTime: request.time,
            terminalTolerance: request.tolerance
        )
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
        #if DEBUG
        beginTerminalScrubSeekSettleLocked(
            route: TimelineTerminalScrubSeekSettleRecord.route(
                preemptsActiveSeek: shouldCancelActiveSeek,
                reusesCompletedSeek: reusesCompletedSeek,
                issuesNewSeek: shouldIssueSeek
            ),
            requestUptime: terminalRequestUptime
        )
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
        generation: UInt64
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
            next = pendingScrubSeek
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
            startTimeUpdateDisplayLink()
        } else {
            drainTimeUpdateMailbox()
            stopTimeUpdateDisplayLink()
        }
    }

    func tearDownObservers() {
        if let timeObserverToken {
            player?.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        stopTimeUpdateDisplayLink()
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

    private static func makeLightweightPlayer(for asset: AVAsset) -> AVPlayer {
        let item = AVPlayerItem(asset: asset)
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
            startTimeUpdateDisplayLink()
        }
    }

    private func startTimeUpdateDisplayLink() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in
                self?.startTimeUpdateDisplayLink()
            }
            return
        }
        guard timeUpdateDisplayLink == nil else { return }
        let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        let drainFPS = PlaybackRefreshClock.observerFPS(
            forSourceFPS: sourceFPS,
            displayFPS: displayFPS
        )
        let proxy = VideoPlaybackUXControllerDisplayLinkProxy(target: self)
        let link = CADisplayLink(
            target: proxy,
            selector: #selector(VideoPlaybackUXControllerDisplayLinkProxy.displayLinkDidTick(_:))
        )
        link.preferredFramesPerSecond = drainFPS
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(
                minimum: Float(
                    min(
                        drainFPS,
                        PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: displayFPS)
                    )
                ),
                maximum: Float(drainFPS),
                preferred: Float(drainFPS)
            )
        }
        link.add(to: .main, forMode: .common)
        timeUpdateDisplayLinkTargetProxy = proxy
        timeUpdateDisplayLink = link
    }

    private func stopTimeUpdateDisplayLink() {
        timeUpdateDisplayLink?.invalidate()
        timeUpdateDisplayLink = nil
        timeUpdateDisplayLinkTargetProxy = nil
    }

    fileprivate func displayLinkDidTick(_ displayLink: CADisplayLink) {
        _ = displayLink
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
        NLEReactiveBodyInstrumentationPolicy.logPlaybackTick(source: "video_playback_ux_controller")
        NLEReactiveBodyInstrumentationPolicy.logPlaybackTickMainHop(
            source: "video_playback_ux_controller",
            allocated: false
        )
        MainActor.assumeIsolated {
            onTimeUpdate(sample.currentTime, sample.activelyPlaying)
        }
    }

    private func emitPlaybackDiagnostic(reason: String, includeAccessLog: Bool = true) {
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
            observedBitrate: accessLogEvent?.observedBitrate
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

private final class VideoPlaybackUXControllerDisplayLinkProxy: NSObject {
    private weak var target: VideoPlaybackUXController?

    init(target: VideoPlaybackUXController) {
        self.target = target
    }

    @objc func displayLinkDidTick(_ displayLink: CADisplayLink) {
        target?.displayLinkDidTick(displayLink)
    }
}
