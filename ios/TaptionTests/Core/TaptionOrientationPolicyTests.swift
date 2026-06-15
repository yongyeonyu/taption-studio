import XCTest
@testable import Taption

final class TaptionOrientationPolicyTests: XCTestCase {
    func testPhoneFallbackUsesCurrentIPadOnlyReleaseMask() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .phone, hasHardwareKeyboard: false)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertTrue(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }

    func testPadAllowsLandscapeAndPortraitIntegratedMode() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .pad, hasHardwareKeyboard: false)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertTrue(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }

    func testPadWithHardwareKeyboardStaysLandscapeOnly() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .pad, hasHardwareKeyboard: true)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertFalse(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }
}
