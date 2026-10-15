import Foundation
import XCTest
import TaptionCoreEngine

final class TaptionCaptionQueuePolicyTests: XCTestCase {
    func testPersistedPhaseNamesAndColdRecovery() throws {
        let jobs: [TaptionCaptionQueuePhase] = [.draft, .running, .paused, .stopped, .completed]
        for (phase, raw) in zip(jobs, ["draft", "running", "paused", "stopped", "completed"]) {
            XCTAssertEqual(phase.rawValue, raw)
            XCTAssertEqual(try JSONEncoder().encode(phase), Data("\"\(raw)\"".utf8))
            XCTAssertEqual(try JSONDecoder().decode(TaptionCaptionQueuePhase.self, from: Data("\"\(phase.rawValue)\"".utf8)), phase)
            XCTAssertEqual(TaptionCaptionQueuePolicy.recovered(phase, panelDismissed: true), .stopped)
            XCTAssertEqual(TaptionCaptionQueuePolicy.recovered(phase, panelDismissed: false), phase == .running ? .paused : phase)
        }
        let raws = ["ready", "preparing", "analyzing", "snapshotting", "exporting", "saving", "completed", "failed", "paused", "noSpeech"]
        for (index, raw) in raws.enumerated() {
            let phase = try XCTUnwrap(TaptionCaptionQueueItemPhase(rawValue: raw))
            XCTAssertEqual(try JSONEncoder().encode(phase), Data("\"\(raw)\"".utf8))
            XCTAssertEqual(try JSONDecoder().decode(TaptionCaptionQueueItemPhase.self, from: Data("\"\(raw)\"".utf8)), phase)
            XCTAssertEqual(TaptionCaptionQueuePolicy.recovered(phase), (1...5).contains(index) ? .paused : phase)
            XCTAssertEqual(phase.isSuccessful, index == 6 || index == 9)
        }
    }

    func testRetrySelectionAndFiniteElapsed() {
        XCTAssertTrue(TaptionCaptionQueuePolicy.permitsAutomaticRetry(spent: nil))
        XCTAssertTrue(TaptionCaptionQueuePolicy.permitsAutomaticRetry(spent: -1))
        XCTAssertFalse(TaptionCaptionQueuePolicy.permitsAutomaticRetry(spent: 1))
        XCTAssertFalse(TaptionCaptionQueuePolicy.permitsAutomaticRetry(spent: Int.max))
        XCTAssertTrue(TaptionCaptionQueuePolicy.isSelected(.ready, retryFailed: false, requested: true))
        XCTAssertFalse(TaptionCaptionQueuePolicy.isSelected(.failed, retryFailed: false, requested: true))
        XCTAssertTrue(TaptionCaptionQueuePolicy.isSelected(.failed, retryFailed: true, requested: true))
        XCTAssertFalse(TaptionCaptionQueuePolicy.isSelected(.failed, retryFailed: true, requested: false))
        XCTAssertFalse(TaptionCaptionQueuePolicy.isSelected(.completed, retryFailed: false, requested: true))
        XCTAssertEqual(TaptionCaptionQueuePolicy.elapsed(since: 10, at: 15), 5)
        XCTAssertEqual(TaptionCaptionQueuePolicy.elapsed(since: 10, at: 9), 0)
        XCTAssertEqual(TaptionCaptionQueuePolicy.elapsed(since: .nan, at: 1), 0)
        XCTAssertEqual(TaptionCaptionQueuePolicy.elapsed(since: -.greatestFiniteMagnitude, at: .greatestFiniteMagnitude), 0)
    }

    func testProgressIsFiniteMonotonicAndCompleteOnlyOnSuccess() {
        XCTAssertEqual(TaptionOutputProgressPolicy.active(candidate: .nan, previous: 0.4), 0.4)
        XCTAssertEqual(TaptionOutputProgressPolicy.active(candidate: -1, previous: .nan), 0)
        XCTAssertEqual(TaptionOutputProgressPolicy.active(candidate: 0.2, previous: 0.4), 0.4)
        XCTAssertEqual(TaptionOutputProgressPolicy.active(candidate: 1.5, previous: 0.4), 0.99)
        XCTAssertEqual(TaptionOutputProgressPolicy.terminal(previous: 1, succeeded: false), 0.99)
        XCTAssertEqual(TaptionOutputProgressPolicy.terminal(previous: 0.3, succeeded: true), 1)
    }
}
