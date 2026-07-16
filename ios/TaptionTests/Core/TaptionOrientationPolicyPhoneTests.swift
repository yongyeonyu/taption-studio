import Testing
import UIKit
@testable import Taption

/// Explicit iPhone orientation contract for the iPhone-support slice
/// (`ipad-portrait-refinement-and-iphone-support`). The public Release device
/// family stays iPad-only under the owner HOLD; these lock the `.phone` idiom
/// behavior for Debug/internal builds and for the eventual hold lift.
struct TaptionOrientationPolicyPhoneTests {
    @Test func phoneSoftwareKeyboardAllowsPortraitAndLandscape() {
        let mask = TaptionOrientationPolicy.supportedMask(
            for: .phone,
            hasHardwareKeyboard: false,
            forcesSoftwareKeyboardOrientation: false
        )

        #expect(mask.contains(.portrait))
        #expect(mask.contains(.landscapeLeft))
        #expect(mask.contains(.landscapeRight))
        #expect(!mask.contains(.portraitUpsideDown))
    }

    @Test func phoneHardwareKeyboardKeepsNormalOrientationOptions() {
        let mask = TaptionOrientationPolicy.supportedMask(
            for: .phone,
            hasHardwareKeyboard: true,
            forcesSoftwareKeyboardOrientation: false
        )

        #expect(mask == TaptionOrientationPolicy.releaseHardwareKeyboardMask)
        #expect(mask.contains(.portrait))
    }

    @Test func phoneAndPadKeepIdiomSpecificUpsideDownPolicy() {
        for hasHardwareKeyboard in [false, true] {
            let phone = TaptionOrientationPolicy.supportedMask(
                for: .phone,
                hasHardwareKeyboard: hasHardwareKeyboard,
                forcesSoftwareKeyboardOrientation: false
            )
            let pad = TaptionOrientationPolicy.supportedMask(
                for: .pad,
                hasHardwareKeyboard: hasHardwareKeyboard,
                forcesSoftwareKeyboardOrientation: false
            )
            #expect(!phone.contains(.portraitUpsideDown))
            #expect(pad.contains(.portraitUpsideDown))
            #expect(phone != pad)
        }
    }

    @Test func bundledBaseOrientationMetadataCoversPhonePortraitAndLandscape() throws {
        let infoDictionary = try #require(
            NSDictionary(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Info.plist"))
        )
        let orientations = try #require(
            infoDictionary["UISupportedInterfaceOrientations"] as? [String]
        )

        #expect(orientations.contains("UIInterfaceOrientationPortrait"))
        #expect(orientations.contains("UIInterfaceOrientationLandscapeLeft"))
        #expect(orientations.contains("UIInterfaceOrientationLandscapeRight"))
        #expect(!orientations.contains("UIInterfaceOrientationPortraitUpsideDown"))
    }
}
