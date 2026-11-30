import AVFoundation
import Testing
@testable import Taption

/// PLYSTT1129: after speech recognition the app prerolls the player; a later
/// play request must still advance the player's time.
@MainActor
@Suite(.serialized) struct VideoPlaybackPrerollThenPlayTests {
    private final class DiagnosticBox: @unchecked Sendable {
        var events: [VideoPlaybackDiagnosticEvent] = []
    }

    private func preparedController(
        diagnostics: DiagnosticBox? = nil
    ) async throws -> (VideoPlaybackUXController, AVPlayer) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PLYSTT1129-\(UUID().uuidString).mp4")
        try await makeTinyNLEVideo(at: url, frameCount: 300)
        let controller = VideoPlaybackUXController()
        let player = try #require(controller.preparePlayer(
            for: url,
            disablePlayer: false,
            sourceFPS: 30,
            onTimeUpdate: { _, _ in },
            onPlaybackDiagnostic: { diagnostics?.events.append($0) },
            onPlaybackEnded: {}
        ))
        for _ in 0..<100 where player.currentItem?.status != .readyToPlay {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        #expect(player.currentItem?.status == .readyToPlay)
        return (controller, player)
    }

    private func advance(_ controller: VideoPlaybackUXController, _ player: AVPlayer) async throws -> Double {
        let before = player.currentTime().seconds
        controller.play()
        try await Task.sleep(nanoseconds: 1_500_000_000)
        let after = player.currentTime().seconds
        print("PLYSTT1129 advance=\(after - before) status=\(player.timeControlStatus.rawValue) "
            + "reason=\(player.reasonForWaitingToPlay?.rawValue ?? "none") rate=\(player.rate) "
            + "waits=\(player.automaticallyWaitsToMinimizeStalling) error=\(String(describing: player.currentItem?.error))")
        controller.pause()
        return after - before
    }

    @Test func playAdvancesWithoutPreroll() async throws {
        let (controller, player) = try await preparedController()
        #expect(try await advance(controller, player) > 0.5)
    }

    @Test func playAdvancesAfterPreroll() async throws {
        let (controller, player) = try await preparedController()
        #expect(controller.prerollForImmediatePlayback())
        try await Task.sleep(nanoseconds: 1_000_000_000)
        #expect(try await advance(controller, player) > 0.5)
    }

    @Test func playAdvancesAfterPrerollAndPausedSeeks() async throws {
        let (controller, player) = try await preparedController()
        #expect(controller.prerollForImmediatePlayback())
        for frame in [60, 120, 90] {
            controller.seek(to: CMTime(value: CMTimeValue(frame), timescale: 30), tolerance: .zero)
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        #expect(try await advance(controller, player) > 0.5)
    }

    @Test func playAdvancesWhenPrerollIsStillPending() async throws {
        let (controller, player) = try await preparedController()
        #expect(controller.prerollForImmediatePlayback())
        #expect(try await advance(controller, player) > 0.5)
    }

    @Test func playReportsWhatThePlayerDidAfterTheRequest() async throws {
        let box = DiagnosticBox()
        let (controller, _) = try await preparedController(diagnostics: box)
        controller.playProgressCheckDelay = 0.5
        controller.play()
        try await Task.sleep(nanoseconds: 1_000_000_000)
        controller.pause()
        let checks = box.events.filter { $0.reason == "play_progress_check" }
        #expect(checks.count == 1)
        let progress = try #require(checks.first?.progress)
        #expect(progress.playerAdvanceSeconds > 0.2)
        #expect(progress.itemStatus == "ready_to_play")
        #expect(progress.verdict != .playerNotAdvancing)
    }

    @Test func pausedPlayReportsNoProgressCheck() async throws {
        let box = DiagnosticBox()
        let (controller, _) = try await preparedController(diagnostics: box)
        controller.playProgressCheckDelay = 0.5
        controller.play()
        controller.pause()
        try await Task.sleep(nanoseconds: 900_000_000)
        #expect(box.events.allSatisfy { $0.reason != "play_progress_check" })
    }

    /// A seek back during the window would read as "not advancing".
    @Test func seekAfterPlayDropsTheProgressCheck() async throws {
        let box = DiagnosticBox()
        let (controller, _) = try await preparedController(diagnostics: box)
        controller.playProgressCheckDelay = 0.5
        controller.play()
        try await Task.sleep(nanoseconds: 200_000_000)
        controller.seek(to: .zero, tolerance: .zero)
        try await Task.sleep(nanoseconds: 900_000_000)
        controller.pause()
        #expect(box.events.allSatisfy { $0.reason != "play_progress_check" })
    }

    @Test func verdictSeparatesAStuckPlayerFromUndeliveredTimeUpdates() {
        func check(advance: Double, delivered: Int, rate: Float = 1) -> VideoPlaybackProgressCheck.Verdict {
            VideoPlaybackProgressCheck(
                elapsedSeconds: 1, playerAdvanceSeconds: advance, rate: rate,
                itemStatus: "ready_to_play", itemError: "none",
                waitsToMinimizeStalling: true, deliveredTimeUpdateCount: delivered,
                hasRefreshLease: true
            ).verdict
        }
        // iPad log 2026-11-29: frame 498 before and after 3.3 s of "playing".
        #expect(check(advance: 0, delivered: 0) == .playerNotAdvancing)
        #expect(check(advance: 0.1, delivered: 3) == .playerNotAdvancing)
        #expect(check(advance: 0.95, delivered: 0) == .timeUpdatesNotDelivered)
        #expect(check(advance: 0.95, delivered: 40) == .advancing)
        #expect(check(advance: 0.5, delivered: 20, rate: 0.5) == .advancing)
        #expect(check(advance: 0.4, delivered: 20, rate: 2) == .playerNotAdvancing)
    }
}
