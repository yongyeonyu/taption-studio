import Testing
import UIKit
@testable import Taption

/// F1 — the branded launch screen is driven entirely by the `UILaunchScreen`
/// Info.plist dictionary (no storyboard). These guard the two failure modes a
/// static launch config can silently regress into: a renamed asset leaving a
/// blank launch, or the plist keys drifting from the asset-catalog names.
struct LaunchScreenConfigurationTests {
    @MainActor
    @Test func launchScreenReferencesBrandedMarkAndBackground() throws {
        let launch = try #require(
            Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any]
        )
        #expect(launch["UIImageName"] as? String == "LaunchMark")
        #expect(launch["UIColorName"] as? String == "LaunchBackground")
    }

    @MainActor
    @Test func launchMarkVectorImageIsBundled() {
        #expect(UIImage(named: "LaunchMark") != nil)
    }

    @MainActor
    @Test func launchBackgroundColorIsBundled() {
        #expect(UIColor(named: "LaunchBackground") != nil)
    }
}
