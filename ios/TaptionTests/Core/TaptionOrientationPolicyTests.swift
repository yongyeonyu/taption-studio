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

    func testPadWithHardwareKeyboardKeepsNormalOrientationOptions() {
        let mask = TaptionOrientationPolicy.supportedMask(for: .pad, hasHardwareKeyboard: true)

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertTrue(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }

    func testAutomationCanForceSoftwareKeyboardOrientationMask() {
        let mask = TaptionOrientationPolicy.supportedMask(
            for: .pad,
            hasHardwareKeyboard: true,
            forcesSoftwareKeyboardOrientation: true
        )

        XCTAssertTrue(mask.contains(.landscapeLeft))
        XCTAssertTrue(mask.contains(.landscapeRight))
        XCTAssertTrue(mask.contains(.portrait))
        XCTAssertFalse(mask.contains(.portraitUpsideDown))
    }

    func testBundledIPadOrientationMetadataAllowsPortraitStartup() throws {
        let orientations = try XCTUnwrap(
            Bundle.main.object(forInfoDictionaryKey: "UISupportedInterfaceOrientations~ipad") as? [String]
        )

        XCTAssertTrue(orientations.contains("UIInterfaceOrientationLandscapeLeft"))
        XCTAssertTrue(orientations.contains("UIInterfaceOrientationLandscapeRight"))
        XCTAssertTrue(orientations.contains("UIInterfaceOrientationPortrait"))
        XCTAssertFalse(orientations.contains("UIInterfaceOrientationPortraitUpsideDown"))
    }
}
