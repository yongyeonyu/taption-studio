import AVFoundation
import Foundation
import QuartzCore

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

    func seek(to time: CMTime, tolerance: CMTime, cancelsPendingSeeks: Bool = true) {
        if cancelsPendingSeeks {
            player?.currentItem?.cancelPendingSeeks()
        }
        resetScrubSeekCoalescing()
        player?.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance)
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
    private var isScrubSeekInFlight = false
    private var pendingScrubSeek: (time: CMTime, tolerance: CMTime)?

    func scrubSeek(to time: CMTime, tolerance: CMTime) {
        guard let player else { return }
        if isScrubSeekInFlight {
            pendingScrubSeek = (time, tolerance)
            return
        }
        isScrubSeekInFlight = true
        player.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                self?.finishScrubSeek()
            }
        }
        pause()
    }

    private func finishScrubSeek() {
        isScrubSeekInFlight = false
        guard let next = pendingScrubSeek else { return }
        pendingScrubSeek = nil
        scrubSeek(to: next.time, tolerance: next.tolerance)
    }

    func resetScrubSeekCoalescing() {
        isScrubSeekInFlight = false
        pendingScrubSeek = nil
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
