import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner 2026-09-16: ALL `?` badges are retired.
///
/// The 2026-07-29 three-band design and the single-badge design are both gone.
/// Every help topic now lives on the main Help screen only.
@Suite struct ContextHelpBadgePolicyTests {

    @Test func allBadgesAreRetired() {
        #expect(ContextHelpBadgePolicy.badgesAreRetired)
    }

    /// The touch-widget and video-player topics used to be badge-only.
    /// Their badges were deleted first; now the ruler badge is gone too.
    /// All three topics must still be reachable from the main Help list.
    @Test func retiredBadgeTopicsAreStillInTheCatalog() {
        let topics = HelpContent.topics
        for topicID in ["help-touch-widget", "help-video-and-editor", "help-timeline-segments"] {
            let topic = topics.first(where: { $0.id == topicID })
            #expect(topic != nil, "\(topicID) vanished from the help catalog")
            #expect(topic?.slides.isEmpty == false)
        }
    }

    @Test func noTopicIsContextOnlyAnymore() {
        let topics = HelpContent.topics
        for topic in topics {
            #expect(
                !ContextHelpTopicPolicy.isContextOnly(topicID: topic.id),
                "\(topic.id) is still hidden from the main list"
            )
        }
    }

    @Test func everyTopicAppearsInTheMainHelpList() {
        let topics = HelpContent.topics
        let main = ContextHelpTopicPolicy.mainScreenTopics(topics)
        #expect(main.count == topics.count)
        #expect(Set(main.map(\.id)) == Set(topics.map(\.id)))
    }

    /// Korean help must not fall back to English just because the caller passed a
    /// subset of the catalog.
    @Test func koreanLocalizationSurvivesASubsetOfTopics() throws {
        let topics = HelpContent.topics
        let subset = Array(ContextHelpTopicPolicy.mainScreenTopics(topics).prefix(2))
        try #require(!subset.isEmpty)
        let korean = HelpLanguage.korean.immediateLocalizedTopics(from: subset)
        #expect(korean.map(\.id) == subset.map(\.id))
        #expect(korean.map(\.title) != subset.map(\.title))
    }
}
