import XCTest
@testable import Taption

final class TaptionOrientationPolicyTests: XCTestCase {
    func testPhoneFallbackUsesLandscapeOnlyMask() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .phone)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertFalse(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }

    func testPadUsesLandscapeOnlyMask() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .pad)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertFalse(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }
}
