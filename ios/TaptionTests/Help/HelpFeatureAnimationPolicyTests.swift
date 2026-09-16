import Testing
@testable import Taption

/// Owner 2026-09-16: the core Help slides are animated rather than described.
///
/// These guards exist because the mapping is a slide-id → scene dictionary —
/// a slide id that is renamed in `Language/screens/help.json` silently loses
/// its animation and falls back to the old text-only card, which is exactly the
/// regression that made the Help unreadable in the first place.
@Suite struct HelpFeatureAnimationPolicyTests {

    @Test func everyMappedSlideExistsInTheHelpCatalog() {
        let slideIDs = Set(HelpContent.topics.flatMap(\.slides).map(\.id))
        for slideID in HelpFeatureAnimationPolicy.slideScenes.keys {
            #expect(
                slideIDs.contains(slideID),
                "\(slideID) is animated but no longer exists in the catalog"
            )
        }
    }

    @Test func everySceneIsUsedByAtLeastOneSlide() {
        let used = Set(HelpFeatureAnimationPolicy.slideScenes.values.map(\.rawValue))
        for scene in HelpFeatureScene.allCases {
            #expect(used.contains(scene.rawValue), "\(scene.rawValue) is drawn but never shown")
        }
    }

    /// The touch-widget slides already own a gesture illustration; doubling them
    /// up with a second animation would be two pictures for one slide.
    @Test func noSlideIsAnimatedTwice() {
        for slideID in HelpFeatureAnimationPolicy.slideScenes.keys {
            #expect(
                !HelpFeatureAnimationPolicy.usesLegacyGestureIllustration(slideID: slideID),
                "\(slideID) would render two animations"
            )
        }
    }

    @Test func durationsStayInsideTheReadableWindow() {
        for scene in HelpFeatureScene.allCases {
            let duration = HelpFeatureAnimationPolicy.duration(for: scene)
            #expect(
                duration >= HelpGestureAnimationPolicy.minimumDuration
                    && duration <= HelpGestureAnimationPolicy.maximumDuration,
                "\(scene.rawValue) runs \(duration)s, outside 1…3s"
            )
        }
    }
}
