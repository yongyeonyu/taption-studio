import AVFoundation
import Foundation
import Testing
@testable import Taption

/// Seek completions arrive on AVFoundation's callback context, so the test's
/// observation has to be as thread safe as the production handler.
private final class ScrubSeekCompletionRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Bool] = []

    var values: [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func record(_ completed: Bool) {
        lock.lock()
        storage.append(completed)
        lock.unlock()
    }
}

struct VideoPlaybackUXControllerTests {
    @MainActor
    @Test func playbackMailboxDrainUsesSharedSceneLeaseAndParksOnStop() {
        let coordinator = SceneDisplayRefreshCoordinator(
            sceneID: .init(rawValue: "video-playback-mailbox")
        )
        let controller = VideoPlaybackUXController(
            refreshCoordinator: coordinator
        )

        controller.syncPlaybackActive(true)
        #expect(coordinator.activeClientCount == 1)
        #expect(coordinator.displayLinkMountCount == 1)

        coordinator.displayLinkTickForTesting(timestamp: 1, targetTimestamp: 2)
        controller.syncPlaybackActive(false)
        #expect(coordinator.activeClientCount == 0)
        #expect(!coordinator.isDisplayLinkActive)
    }

    @Test func scrubEntrySkipsRedundantPauseForAnAlreadyPausedPlayer() {
        #expect(!ScrubSeekPlayerPausePolicy.requiresPause(
            controllerIsPlaying: false,
            playerRate: 0,
            timeControlStatus: .paused
        ))
        #expect(ScrubSeekPlayerPausePolicy.requiresPause(
            controllerIsPlaying: true,
            playerRate: 1,
            timeControlStatus: .playing
        ))
        #expect(ScrubSeekPlayerPausePolicy.requiresPause(
            controllerIsPlaying: false,
            playerRate: 0,
            timeControlStatus: .waitingToPlayAtSpecifiedRate
        ))
    }

    @Test func disabledPrepareKeepsPlayerNilForSnapshotAndUITestRuns() {
        let controller = VideoPlaybackUXController()
        let url = URL(fileURLWithPath: "/tmp/missing-fixture.mp4")

        let player = controller.preparePlayer(
            for: url,
            disablePlayer: true,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )

        #expect(player == nil)
        #expect(controller.player == nil)
        #expect(controller.isPlaying == false)
    }

    @Test func prepareOwnsLightweightPlayerRuntimeState() {
        let controller = VideoPlaybackUXController()
        let url = URL(fileURLWithPath: "/tmp/missing-fixture.mp4")

        let player = controller.preparePlayer(
            for: url,
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )

        #expect(player != nil)
        #expect(controller.player === player)
        #expect(player?.automaticallyWaitsToMinimizeStalling == VideoPreviewPerformancePolicy.waitsToMinimizeStalling)
        #expect(player?.currentItem?.preferredForwardBufferDuration == VideoPreviewPerformancePolicy.preferredForwardBufferDuration)
        #expect(player?.currentItem?.preferredMaximumResolution == .zero)
        #expect(player?.currentItem?.preferredPeakBitRate == 0)
        #expect(player?.actionAtItemEnd == .pause)

        controller.clear()
        #expect(controller.player == nil)
        #expect(controller.isPlaying == false)
    }

    @Test func prepareCanUsePhotoLibraryAssetWithoutFileURLImportPath() {
        let controller = VideoPlaybackUXController()
        let asset = AVURLAsset(url: URL(fileURLWithPath: "/tmp/photo-library-proxy.mov"))

        let player = controller.preparePlayer(
            for: asset,
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )

        #expect(player != nil)
        #expect(player?.currentItem?.asset === asset)
        #expect(controller.player === player)
        #expect(player?.currentItem?.preferredForwardBufferDuration == VideoPreviewPerformancePolicy.preferredForwardBufferDuration)
        #expect(player?.currentItem?.preferredMaximumResolution == .zero)
        #expect(player?.currentItem?.preferredPeakBitRate == 0)
    }

    @Test func seekPausesPlaybackAndKeepsFrameControlInUXLayer() {
        let controller = VideoPlaybackUXController()
        let url = URL(fileURLWithPath: "/tmp/missing-fixture.mp4")
        _ = controller.preparePlayer(
            for: url,
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )
        controller.syncPlaybackActive(true)

        controller.seek(to: CMTime(seconds: 1, preferredTimescale: 600), tolerance: .zero)

        #expect(controller.isPlaying == false)
    }

    /// Every finger-up must leave a readable stage record, including the paths
    /// that answer inline. Without one the release reader has nothing to fall
    /// back on but the conflated wall measurement.
    @Test func terminalScrubSeekWithoutPlayerIsAnsweredInlineAndStillRecorded() {
        let controller = VideoPlaybackUXController()
        let completions = ScrubSeekCompletionRecorder()

        controller.finishScrubSeek(
            to: CMTime(seconds: 1, preferredTimescale: 600),
            tolerance: .zero,
            completionHandler: { completed in completions.record(completed) }
        )

        let settle = controller.terminalScrubSeekSettleSnapshot()

        #expect(completions.values == [false])
        #expect(settle.route == .playerUnavailable)
        #expect(settle.route.deliversInline)
        #expect(settle.hasObservation)
        #expect(settle.completed == false)
        #expect(!settle.issuedDecoderSeek)
        #expect(settle.decoderSettleMilliseconds >= 0)
        #expect(settle.handlerLatencyMilliseconds < 100)
    }

    /// Resetting the decoder counters must also drop the previous release's
    /// stage record; a stale record read as the current one would report a
    /// settle that belongs to another gesture.
    @Test func decoderDebugResetClearsThePreviousTerminalSettleRecord() {
        let controller = VideoPlaybackUXController()
        controller.finishScrubSeek(
            to: CMTime(seconds: 1, preferredTimescale: 600),
            tolerance: .zero,
            completionHandler: { _ in }
        )

        #expect(controller.terminalScrubSeekSettleSnapshot().hasObservation)

        controller.resetScrubSeekDecoderDebugSnapshot()
        let cleared = controller.terminalScrubSeekSettleSnapshot()

        #expect(cleared.route == .none)
        #expect(!cleared.hasRequest)
        #expect(!cleared.hasObservation)
    }

    /// Fail-closed: a release-seek prime is a decoder request, so without an
    /// attached player it must record nothing at all, and the release keeps its
    /// existing inline route instead of claiming a prediction.
    @Test func releaseSeekPrimingWithoutPlayerRecordsNothingAndLeavesTheRouteAlone() {
        let controller = VideoPlaybackUXController()
        controller.resetScrubSeekDecoderDebugSnapshot()

        controller.scrubSeek(
            to: CMTime(value: 240, timescale: 60),
            tolerance: .zero,
            primesTerminalSeek: true
        )
        let afterPrime = controller.scrubSeekDecoderDebugSnapshot()

        #expect(afterPrime.primingIssuedCount == 0)
        #expect(afterPrime.primingHitCount == 0)
        #expect(afterPrime.primingWastedCount == 0)
        #expect(afterPrime.primingPreemptedActiveCount == 0)
        #expect(afterPrime.issuedCount == 0)

        controller.finishScrubSeek(
            to: CMTime(value: 240, timescale: 60),
            tolerance: .zero,
            completionHandler: { _ in }
        )
        let settle = controller.terminalScrubSeekSettleSnapshot()
        let afterRelease = controller.scrubSeekDecoderDebugSnapshot()

        #expect(settle.route == .playerUnavailable)
        #expect(afterRelease.primingHitCount == 0)
        #expect(afterRelease.primingWastedCount == 0)
    }

    @Test func prerollForImmediatePlaybackRequiresPreparedPlayer() {
        let controller = VideoPlaybackUXController()

        #expect(controller.prerollForImmediatePlayback() == false)

        _ = controller.preparePlayer(
            for: URL(fileURLWithPath: "/tmp/missing-fixture.mp4"),
            disablePlayer: true,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )

        #expect(controller.prerollForImmediatePlayback() == false)
        #expect(controller.isPlaying == false)
    }

    @Test func externalPresentationRecoveryRefreshesObserverAndClearsPausedPlaybackIntent() {
        let controller = VideoPlaybackUXController()
        let url = URL(fileURLWithPath: "/tmp/missing-fixture.mp4")
        _ = controller.preparePlayer(
            for: url,
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )
        controller.syncPlaybackActive(true)

        let recoveredPlaying = controller.refreshPlaybackObservationAfterExternalPresentation()

        #expect(recoveredPlaying == false)
        #expect(controller.isPlaying == false)
    }

    @Test func playRestoresPlaybackAudioSessionAfterVoiceCaptureCategory() throws {
        #if os(iOS)
        let controller = VideoPlaybackUXController()
        let url = URL(fileURLWithPath: "/tmp/missing-fixture.mp4")
        _ = controller.preparePlayer(
            for: url,
            disablePlayer: false,
            onTimeUpdate: { _, _ in },
            onPlaybackEnded: {}
        )

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
        try session.setActive(false, options: .notifyOthersOnDeactivation)

        controller.play()

        #expect(controller.isPlaying == true)
        #expect(session.category == .playback)
        #expect(session.mode == .moviePlayback)
        #endif
    }
}
