import Foundation
import Testing
@testable import iPadSubtitleEditor

struct SubtitleMagneticPauseLockTests {
    @Test func magneticPauseLockHoldsSnappedFrameDuringPauseWindow() {
        var lock = SubtitleMagneticPauseLock()
        let start = Date(timeIntervalSinceReferenceDate: 100)

        let firstResolved = lock.resolvedFrame(
            requestedFrame: 118,
            pauseSignature: "segment|start|120",
            snappedFrame: 120,
            now: start,
            pauseDuration: 0.3,
            snapDistance: 2
        )

        let secondResolved = lock.resolvedFrame(
            requestedFrame: 121,
            pauseSignature: "segment|start|120",
            snappedFrame: 120,
            now: start.addingTimeInterval(0.05),
            pauseDuration: 0.3,
            snapDistance: 2
        )

        #expect(firstResolved == 120)
        #expect(secondResolved == 120)
    }

    @Test func magneticPauseLockReleasesWhenDragMovesPastSnapDistanceAfterPause() {
        var lock = SubtitleMagneticPauseLock()
        let start = Date(timeIntervalSinceReferenceDate: 200)

        _ = lock.resolvedFrame(
            requestedFrame: 118,
            pauseSignature: "segment|start|120",
            snappedFrame: 120,
            now: start,
            pauseDuration: 0.3,
            snapDistance: 2
        )

        let resolved = lock.resolvedFrame(
            requestedFrame: 126,
            pauseSignature: "segment|start|126",
            snappedFrame: 126,
            now: start.addingTimeInterval(0.4),
            pauseDuration: 0.3,
            snapDistance: 2
        )

        #expect(resolved == 126)
    }

    @Test func magneticPauseLockResetsWhenNoSnapSignatureExists() {
        var lock = SubtitleMagneticPauseLock()

        _ = lock.resolvedFrame(
            requestedFrame: 118,
            pauseSignature: "segment|start|120",
            snappedFrame: 120,
            now: Date(timeIntervalSinceReferenceDate: 300),
            pauseDuration: 0.3,
            snapDistance: 2
        )

        let resolved = lock.resolvedFrame(
            requestedFrame: 130,
            pauseSignature: nil,
            snappedFrame: nil,
            now: Date(timeIntervalSinceReferenceDate: 301),
            pauseDuration: 0.3,
            snapDistance: 2
        )

        #expect(resolved == 130)
        #expect(lock.signature == nil)
        #expect(lock.pausedFrame == nil)
        #expect(lock.pauseUntil == nil)
    }
}
