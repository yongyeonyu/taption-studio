import AVFoundation
import Foundation

final class VideoPlaybackUXController {
    private(set) var player: AVPlayer?
    private(set) var isPlaying = false
    private var timeObserverToken: Any?
    private var playbackEndObserver: NSObjectProtocol?

    func preparePlayer(
        for url: URL,
        disablePlayer: Bool,
        onTimeUpdate: @escaping (TimeInterval, Bool) -> Void,
        onPlaybackEnded: @escaping () -> Void
    ) -> AVPlayer? {
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: false]
        )
        return preparePlayer(
            for: asset,
            disablePlayer: disablePlayer,
            onTimeUpdate: onTimeUpdate,
            onPlaybackEnded: onPlaybackEnded
        )
    }

    func preparePlayer(
        for asset: AVAsset,
        disablePlayer: Bool,
        onTimeUpdate: @escaping (TimeInterval, Bool) -> Void,
        onPlaybackEnded: @escaping () -> Void
    ) -> AVPlayer? {
        clear()
        guard !disablePlayer else {
            return nil
        }

        let newPlayer = Self.makeLightweightPlayer(for: asset)
        player = newPlayer
        installObservers(
            for: newPlayer,
            onTimeUpdate: onTimeUpdate,
            onPlaybackEnded: onPlaybackEnded
        )
        return newPlayer
    }

    func play() {
        guard let player else { return }
        // CORE UX FEATURE: voice capture paths switch the shared audio session to
        // record mode. Playback must always restore a movie-playback session before
        // asking AVPlayer to resume, or the video player can appear stuck after speech input.
        // 삭제 금지: this is the recovery path that keeps video playback working after
        // voice recognition / live VAD sessions finish or fail.
        activatePlaybackAudioSessionIfNeeded()
        if VideoPreviewPerformancePolicy.minimizesStartupLatency {
            player.playImmediately(atRate: 1)
        } else {
            player.play()
        }
        isPlaying = true
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func seek(to time: CMTime, tolerance: CMTime, cancelsPendingSeeks: Bool = true) {
        if cancelsPendingSeeks {
            player?.currentItem?.cancelPendingSeeks()
        }
        player?.seek(to: time, toleranceBefore: tolerance, toleranceAfter: tolerance)
        pause()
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
    }

    func clear() {
        pause()
        tearDownObservers()
        player = nil
        isPlaying = false
    }

    private func installObservers(
        for player: AVPlayer,
        onTimeUpdate: @escaping (TimeInterval, Bool) -> Void,
        onPlaybackEnded: @escaping () -> Void
    ) {
        let interval = PlaybackRefreshClock.observerInterval()
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard let self else { return }
            onTimeUpdate(time.seconds, self.isPlaying)
        }

        playbackEndObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { _ in
            onPlaybackEnded()
        }
    }

    private static func makeLightweightPlayer(for asset: AVAsset) -> AVPlayer {
        let item = AVPlayerItem(asset: asset)
        item.preferredForwardBufferDuration = VideoPreviewPerformancePolicy.preferredForwardBufferDuration
        VideoPreviewPerformancePolicy.applyPreviewTuning(to: item)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.actionAtItemEnd = .pause
        newPlayer.automaticallyWaitsToMinimizeStalling = !VideoPreviewPerformancePolicy.minimizesStartupLatency
        return newPlayer
    }

    private func activatePlaybackAudioSessionIfNeeded() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true, options: [])
        } catch {
            // Leave playback best-effort. AVPlayer can still succeed on some routes even
            // if the shared session rejects reconfiguration momentarily.
        }
        #endif
    }
}
