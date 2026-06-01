import XCTest
@testable import iPadSubtitleEditor

final class TaptionOrientationPolicyTests: XCTestCase {
    func testPhoneUsesPortraitOnlyMask() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .phone)

        XCTAssertEqual(mask, .portrait)
    }

    func testPadUsesLandscapeOnlyMask() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .pad)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertFalse(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }
}
