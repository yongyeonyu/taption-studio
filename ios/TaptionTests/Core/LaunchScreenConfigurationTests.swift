import Testing
import UIKit
@testable import Taption

/// The native launch screen is COLOR-ONLY (owner, 2026-07-17): a static
/// pre-splash logo image made the logo appear once and then "fall again" when
/// the animated in-app splash started. The warm LaunchBackground color keeps
/// the pre-app frame seamless with the splash; the drop animation is the
/// launch visual.
struct LaunchScreenConfigurationTests {
    @MainActor
    @Test func launchScreenIsColorOnlyWithoutStaticMark() throws {
        let launch = try #require(
            Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any]
        )
        #expect(launch["UIImageName"] == nil)
        #expect(launch["UIColorName"] as? String == "LaunchBackground")
    }

    @MainActor
    @Test func launchBackgroundColorIsBundled() {
        #expect(UIColor(named: "LaunchBackground") != nil)
    }
}
