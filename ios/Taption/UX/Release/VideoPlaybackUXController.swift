import AVFoundation
import Foundation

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

final class VideoPlaybackUXController {
    private(set) var player: AVPlayer?
    private(set) var isPlaying = false
    private(set) var playerItemRebuildCount = 0
    private var timeObserverToken: Any?
    private let timeObserverQueue = DispatchQueue(
        label: "com.taption.playback.time-observer",
        qos: .userInteractive
    )
    private var playbackEndObserver: NSObjectProtocol?
    private var playbackStalledObserver: NSObjectProtocol?
    private var playbackFailedObserver: NSObjectProtocol?
    private var playbackAccessLogObserver: NSObjectProtocol?
    private var sourceFPS: Double?
    private var onTimeUpdate: ((TimeInterval, Bool) -> Void)?
    private var onPlaybackDiagnostic: ((VideoPlaybackDiagnosticEvent) -> Void)?

    deinit {
        tearDownObservers()
    }

    func preparePlayer(
        for url: URL,
        disablePlayer: Bool,
        sourceFPS: Double? = nil,
        onTimeUpdate: @escaping (TimeInterval, Bool) -> Void,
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
        onTimeUpdate: @escaping (TimeInterval, Bool) -> Void,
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
    }

    func tearDownObservers() {
        if let timeObserverToken {
            player?.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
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
            isPlaying = false
            return false
        }

        activatePlaybackAudioSessionIfNeeded()
        reinstallTimeObserver()
        let remainsActivelyPlaying = player.rate > 0
            || player.timeControlStatus == .playing
            || (player.timeControlStatus == .waitingToPlayAtSpecifiedRate && isPlaying)
        isPlaying = remainsActivelyPlaying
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
        ) { _ in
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
              let onTimeUpdate else { return }
        if let timeObserverToken {
            player.removeTimeObserver(timeObserverToken)
            self.timeObserverToken = nil
        }
        let interval = PlaybackRefreshClock.observerInterval(forSourceFPS: sourceFPS)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: timeObserverQueue) { [weak player] time in
            let activelyPlaying = (player?.rate ?? 0) > 0 ||
                player?.timeControlStatus == .playing
            onTimeUpdate(time.seconds, activelyPlaying)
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
