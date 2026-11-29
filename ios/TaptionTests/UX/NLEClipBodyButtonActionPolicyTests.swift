import Foundation
import Testing
@testable import Taption

/// WAVJMP1129: releasing a drag over a clip body must not seek the playhead
/// to the clip start (frame 0 for the first clip).
@Suite struct NLEClipBodyButtonActionPolicyTests {
    @Test func buttonActionDuringAMovedPanDoesNotSeekToClipStart() {
        #expect(!NLEClipBodyButtonActionPolicy.runsClipStartSeek(
            isBodyPanActive: true,
            lastBodyPanEndedAt: nil,
            now: 100
        ))
    }

    @Test func buttonActionRightAfterAPanReleaseDoesNotSeekToClipStart() {
        #expect(!NLEClipBodyButtonActionPolicy.runsClipStartSeek(
            isBodyPanActive: false,
            lastBodyPanEndedAt: 100,
            now: 100.05
        ))
    }

    @Test func activationWithoutAPanKeepsTheClipStartSeek() {
        #expect(NLEClipBodyButtonActionPolicy.runsClipStartSeek(
            isBodyPanActive: false,
            lastBodyPanEndedAt: nil,
            now: 100
        ))
    }

    @Test func activationWellAfterAnEarlierPanKeepsTheClipStartSeek() {
        #expect(NLEClipBodyButtonActionPolicy.runsClipStartSeek(
            isBodyPanActive: false,
            lastBodyPanEndedAt: 100,
            now: 100 + NLEClipBodyButtonActionPolicy.panReleaseWindow + 0.1
        ))
    }
}
