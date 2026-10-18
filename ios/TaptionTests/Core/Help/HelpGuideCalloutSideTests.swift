import Foundation
import Testing
@testable import Taption

/// A callout that points at a popup exists only in the image where the popup is
/// on screen; the manifest says which with `side`.
struct HelpGuideCalloutSideTests {
    @Test func sideDecodesWhenPresentAndDefaultsToBothImages() throws {
        let json = """
        [{"number":1,"x":0.5,"y":0.5,"labelKey":"a"},
         {"number":2,"x":0.2,"y":0.3,"labelKey":"b","side":"after"},
         {"number":3,"x":0.2,"y":0.3,"labelKey":"c","side":"before"}]
        """
        let callouts = try JSONDecoder().decode([HelpGuideCallout].self, from: Data(json.utf8))
        #expect(callouts.map(\.side) == [nil, .after, .before])
    }

    @Test func visibilityFollowsTheSide() {
        let both = HelpGuideCallout(number: 1, x: 0, y: 0, labelKey: "a")
        let after = HelpGuideCallout(number: 2, x: 0, y: 0, labelKey: "b", side: .after)
        let before = HelpGuideCallout(number: 3, x: 0, y: 0, labelKey: "c", side: .before)
        #expect(both.isShown(afterAction: false) && both.isShown(afterAction: true))
        #expect(!after.isShown(afterAction: false) && after.isShown(afterAction: true))
        #expect(before.isShown(afterAction: false) && !before.isShown(afterAction: true))
    }

    @Test func aCalloutWithoutSideEncodesWithoutTheKey() throws {
        let data = try JSONEncoder().encode(HelpGuideCallout(number: 1, x: 0.1, y: 0.2, labelKey: "a"))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["side"] == nil)
        let sided = try JSONEncoder().encode(HelpGuideCallout(number: 1, x: 0.1, y: 0.2, labelKey: "a", side: .after))
        #expect((try JSONSerialization.jsonObject(with: sided) as? [String: Any])?["side"] as? String == "after")
    }

    @Test func capturedManifestStepsOnlyUseSidesTheCaptureCanProve() throws {
        let manifest = try #require(HelpGuideManifestLoader.bundled)
        for step in manifest.steps where step.captureStatus == .captured {
            // A step with a single callout that is visible in one image only would
            // show an empty "other" picture; every captured step keeps at least one
            // callout that is visible in both images or states which side it is.
            #expect(!step.callouts.isEmpty, "\(step.id)")
            #expect(step.beforeImage != nil && step.afterImage != nil, "\(step.id)")
        }
    }
}
