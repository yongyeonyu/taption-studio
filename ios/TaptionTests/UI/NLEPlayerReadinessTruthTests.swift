import XCTest
import AVFoundation
@testable import Taption

/// C6: `is_player_ready` must reflect the current item reaching
/// `.readyToPlay`, not mere player/item existence. In the owner project-open
/// log the composition player existed ~21 s before its item reached ready.
@MainActor
final class NLEPlayerReadinessTruthTests: XCTestCase {

    func testReadinessTruthOnlyWhenReadyToPlay() {
        XCTAssertTrue(ContentViewModel.nlePlayerIsReady(.readyToPlay))
        XCTAssertFalse(ContentViewModel.nlePlayerIsReady(.unknown))
        XCTAssertFalse(ContentViewModel.nlePlayerIsReady(.failed))
        XCTAssertFalse(ContentViewModel.nlePlayerIsReady(nil))
    }

    func testItemStatusStringStillMapsAllStates() {
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(.readyToPlay), "ready_to_play")
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(.failed), "failed")
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(.unknown), "unknown")
        XCTAssertEqual(ContentViewModel.nlePlayerItemStatus(nil), "none")
    }

    // C7: the readiness milestone is the real terminal `currentItem.status`,
    // recorded whenever it actually arrives — not a premature 1-second poll.

    func testReadinessRecordsReadyAfter21PointSevenSeconds() {
        // The owner project-open log reached ready ~21.7 s after the player
        // existed; a 1-second window wrongly logged "timeout". Within the bounded
        // 45 s window this is a terminal `ready` at 21.7 s.
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (21.7, .readyToPlay)],
            timeoutSeconds: ContentViewModel.nlePlayerReadinessObservationTimeoutSeconds
        )
        XCTAssertEqual(resolution.outcome, .ready)
        XCTAssertEqual(resolution.elapsedSeconds, 21.7, accuracy: 0.0001)
    }

    func testReadinessDoesNotTimeOutBeforeBoundedWindow() {
        // A still-`.unknown` status never ends observation early; only the real
        // bounded timeout does.
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown)],
            timeoutSeconds: 45
        )
        XCTAssertEqual(resolution.outcome, .timedOut)
        XCTAssertEqual(resolution.elapsedSeconds, 45, accuracy: 0.0001)
    }

    func testReadinessRecordsFailedTerminal() {
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (3.2, .failed)],
            timeoutSeconds: 45
        )
        XCTAssertEqual(resolution.outcome, .failed)
        XCTAssertEqual(resolution.elapsedSeconds, 3.2, accuracy: 0.0001)
    }

    func testReadinessCancelPreemptsBeforeReady() {
        // A project switch / supersede at 5 s preempts a ready that would arrive
        // at 21.7 s.
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (21.7, .readyToPlay)],
            timeoutSeconds: 45,
            cancelledAtSeconds: 5
        )
        XCTAssertEqual(resolution.outcome, .cancelled)
        XCTAssertEqual(resolution.elapsedSeconds, 5, accuracy: 0.0001)
    }

    func testReadinessTerminalAfterTimeoutIsTimeout() {
        // A ready arriving after the bounded window is a timeout, not a false
        // late "ready".
        let resolution = ContentViewModel.resolveNLEPlayerReadiness(
            transitions: [(0, .unknown), (50, .readyToPlay)],
            timeoutSeconds: 45
        )
        XCTAssertEqual(resolution.outcome, .timedOut)
        XCTAssertEqual(resolution.elapsedSeconds, 45, accuracy: 0.0001)
    }
}
