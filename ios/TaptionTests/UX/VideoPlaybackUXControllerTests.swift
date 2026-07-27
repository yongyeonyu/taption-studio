import AVFoundation
import Foundation
import Testing
@testable import Taption

struct VideoPlaybackUXControllerTests {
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
