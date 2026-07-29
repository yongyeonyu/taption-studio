import AVFoundation
import Foundation

/// The shuttle's audio surface, kept behind a protocol so the controller can be
/// driven and asserted in tests without AVFoundation.
@MainActor
protocol TrackpadShuttleAudioDriving: AnyObject {
    /// One audible state for the shuttle. `rate <= 0` parks the audio.
    ///
    /// `frame`/`fps` are the shuttle's own project frame, so the sound is
    /// re-anchored to the picture whenever the speed step changes.
    func setShuttleAudio(rate: Double, frame: Int, fps: Double)
    /// Finger up (or a forced park). Audio must stop before anything else.
    func endShuttleAudio()
}

/// Dedicated, editor-player-free audio source for the trackpad shuttle.
///
/// IMPORTANT!! This deliberately does NOT touch `VideoPlaybackUXController`.
/// That controller's player is being frame-scrubbed (`scrubSeek`) on every
/// shuttle tick and its `seek(...)` calls `pause()`; putting a rate on it would
/// fight the scrub, publish playback-state changes, and re-open exactly the
/// "discrete seek never reached the live position bus" class of bug. The
/// editor's player therefore stays paused and frame-exact, and this second
/// player only makes sound.
///
/// Consequences that are load-bearing:
/// - the app's `isPlaying` never changes because of a shuttle;
/// - release needs no correction seek — the picture never left the shuttle's
///   frame, so the shipped "stop + frame snap" is untouched;
/// - if anything here fails (no registered asset, item not ready) the shuttle
///   is simply silent, which is the behaviour it shipped with.
@MainActor
final class TrackpadShuttleAudioPlayer: TrackpadShuttleAudioDriving {
    static let shared = TrackpadShuttleAudioPlayer()

    /// The editor's current media. Registered from the single media-attach
    /// choke point; `nil` means "no audio", never "guess".
    private var registeredAsset: AVAsset?
    private var player: AVPlayer?
    private var hasDisabledVideoTracks = false
    private(set) var activationCount = 0
    private(set) var parkCount = 0

    private init() {}

    /// Media attach. Any previously built shuttle player belongs to the old
    /// asset and is dropped here rather than surviving into another project.
    func register(asset: AVAsset?) {
        teardown()
        registeredAsset = asset
    }

    func setShuttleAudio(rate: Double, frame: Int, fps: Double) {
        let playerRate = TrackpadShuttleAudioPolicy.playerRate(forShuttleRate: rate)
        guard playerRate > 0 else {
            park()
            return
        }
        guard let player = preparedPlayer() else { return }
        // Crash 670 (double-tap SIGABRT): `-[AVPlayer setRate:time:atHostTime:]`
        // throws an uncatchable ObjC `NSInvalidArgumentException` — not a Swift
        // error — unless every one of these holds:
        //  1. `automaticallyWaitsToMinimizeStalling == false` (set once, in
        //     `preparedPlayer()`, on the player itself);
        //  2. the current item has reached `.readyToPlay` (a freshly built
        //     item from `preparedPlayer()` is still `.unknown` while its
        //     `FigPlayer` spins up asynchronously — exactly what a fast
        //     double-tap engagement can race);
        //  3. the seek time is valid AND finite.
        // Any of these missing is fail-closed silence, never a crash: the
        // shuttle's own frame advance (`TrackpadShuttleController.tick`) is
        // driven independently of this audio path and must keep moving the
        // picture even when the sound cannot start yet.
        guard let item = player.currentItem, item.status == .readyToPlay else {
            return
        }
        let seekTime = FrameClockSync.cmTime(for: frame, fps: fps)
        guard seekTime.isValid, seekTime.isNumeric else {
            return
        }
        // Only an actually audible shuttle touches the shared audio session, so
        // a silent (reverse or clamped) shuttle can never steal a record-mode
        // session from speech capture.
        AudioSessionManager.activatePlaybackSession()
        item.audioTimePitchAlgorithm = TrackpadShuttleAudioPolicy.pitchAlgorithm
        disableVideoTracksIfPossible(on: player)
        // Seek and rate in ONE call: the sound is re-anchored to the shuttle's
        // own project frame at every speed change instead of free-running.
        player.setRate(playerRate, time: seekTime, atHostTime: .invalid)
        activationCount += 1
    }

    func endShuttleAudio() {
        park()
    }

    /// Silences the shuttle without discarding the prepared item: the next
    /// engagement must not pay item-readiness latency again.
    private func park() {
        guard let player, player.rate != 0 else { return }
        player.rate = 0
        parkCount += 1
    }

    private func teardown() {
        player?.rate = 0
        player = nil
        hasDisabledVideoTracks = false
    }

    private func preparedPlayer() -> AVPlayer? {
        if let player { return player }
        guard let registeredAsset else { return nil }
        // A second player item must not share the editor player's asset
        // instance; `AVAsset` is `NSCopying` exactly for this.
        let audioAsset = (registeredAsset.copy() as? AVAsset) ?? registeredAsset
        let item = AVPlayerItem(asset: audioAsset)
        item.audioTimePitchAlgorithm = TrackpadShuttleAudioPolicy.pitchAlgorithm
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.actionAtItemEnd = .pause
        newPlayer.automaticallyWaitsToMinimizeStalling = false
        newPlayer.volume = VideoVolumeSynchronizationPolicy.normalizedPlayerVolume
        newPlayer.isMuted = false
        player = newPlayer
        hasDisabledVideoTracks = false
        return newPlayer
    }

    /// Audio-only by intent: once the item is ready its video tracks are turned
    /// off so the shuttle never runs a second video decoder next to the
    /// editor's frame scrub. Best effort — a failure here only costs work.
    private func disableVideoTracksIfPossible(on player: AVPlayer) {
        guard !hasDisabledVideoTracks,
              let item = player.currentItem,
              item.status == .readyToPlay else {
            return
        }
        for track in item.tracks where track.assetTrack?.mediaType == .video {
            track.isEnabled = false
        }
        hasDisabledVideoTracks = true
    }
}
