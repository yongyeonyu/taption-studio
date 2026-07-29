import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner 2026-07-29: the trackpad `?` sits in the bottom corner OPPOSITE the
/// special-button column, and the ruler `?` must not be swallowed by the scrub
/// overlay it is drawn on top of.
@Suite struct ContextHelpBadgePolicyTests {

    // MARK: - The left/right invariant

    /// The whole point of the feature: whichever way the tool column is flipped,
    /// the badge is on the other side. Stated as "never equal" rather than as two
    /// pinned constants so a future re-derivation that happens to agree still
    /// fails.
    @Test func badgeIsNeverOnTheSameSideAsTheSpecialButtonColumn() {
        for side in EditorInterfaceSettings.TrackpadToolColumnSide.allCases {
            let columnSide = ContextHelpBadgePolicy.specialColumnSide(toolColumnSide: side)
            let badgeSide = ContextHelpBadgePolicy.trackpadBadgeSide(toolColumnSide: side)
            #expect(
                columnSide != badgeSide,
                "tool column \(side) put both the special column and the ? on \(badgeSide)"
            )
        }
    }

    @Test func toolColumnOnRightPutsBadgeOnTheLeft() {
        #expect(
            ContextHelpBadgePolicy.specialColumnSide(toolColumnSide: .right) == .trailing
        )
        #expect(
            ContextHelpBadgePolicy.trackpadBadgeSide(toolColumnSide: .right) == .leading
        )
    }

    @Test func toolColumnOnLeftPutsBadgeOnTheRight() {
        #expect(
            ContextHelpBadgePolicy.specialColumnSide(toolColumnSide: .left) == .leading
        )
        #expect(
            ContextHelpBadgePolicy.trackpadBadgeSide(toolColumnSide: .left) == .trailing
        )
    }

    /// Landscape text editing force-pins the column to the right; the badge has
    /// to follow that override, not the raw setting.
    @Test func landscapeTextEditingOverrideStillKeepsTheSidesOpposite() {
        for side in EditorInterfaceSettings.TrackpadToolColumnSide.allCases {
            let columnSide = ContextHelpBadgePolicy.specialColumnSide(
                toolColumnSide: side,
                forceRightForLandscapeTextEditing: true
            )
            let badgeSide = ContextHelpBadgePolicy.trackpadBadgeSide(
                toolColumnSide: side,
                forceRightForLandscapeTextEditing: true
            )
            #expect(columnSide == .trailing)
            #expect(badgeSide == .leading)
        }
    }

    /// The badge side is DERIVED from the column policy, not re-decided. If the
    /// two ever stop agreeing this catches it.
    @Test func badgeSideTracksTheExistingControlColumnPolicy() {
        for side in EditorInterfaceSettings.TrackpadToolColumnSide.allCases {
            let columnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
                toolColumnSide: side
            )
            let badgeSide = ContextHelpBadgePolicy.trackpadBadgeSide(toolColumnSide: side)
            #expect(badgeSide == (columnOnLeft ? .trailing : .leading))
        }
    }

    // MARK: - Ruler badge geometry / scrub pass-through

    @Test func rulerBadgeSitsInTheBottomRightOfTheRulerBand() throws {
        let rect = try #require(
            ContextHelpBadgePolicy.timelineSegmentsBadgeRect(
                viewportWidth: 800,
                rulerHeight: 48
            )
        )
        let inset = ContextHelpBadgePolicy.edgeInset
        let size = ContextHelpBadgePolicy.touchTargetSize
        #expect(rect.size == CGSize(width: size, height: size))
        #expect(rect.maxX == 800 - inset)
        #expect(rect.maxY == 48 - inset)
        #expect(ContextHelpBadgePolicy.timelineSegmentsBadgeSide == .trailing)
    }

    /// ⚠️ The scrub recognizer is a blocking `.highPriority` overlay across the
    /// whole lane. A badge drawn on top is dead unless its rect is registered as
    /// an exclusion — the `nleClipTrimHandleScrubExclusionRects` trap. This is the
    /// guard that the two agree.
    @Test func rulerBadgeRegistersItsExactGeometryAsAScrubExclusion() throws {
        let viewportWidth: CGFloat = 640
        let rulerHeight: CGFloat = 44
        let canvasSize = CGSize(width: viewportWidth, height: 220)
        let drawnRect = try #require(
            ContextHelpBadgePolicy.timelineSegmentsBadgeRect(
                viewportWidth: viewportWidth,
                rulerHeight: rulerHeight
            )
        )
        let exclusions = ContextHelpBadgePolicy.timelineSegmentsBadgeScrubExclusionRects(
            viewportWidth: viewportWidth,
            rulerHeight: rulerHeight,
            canvasSize: canvasSize
        )
        #expect(exclusions == [drawnRect])
    }

    /// The tap target must actually be inside the exclusion, otherwise the badge
    /// renders but never fires.
    @Test func badgeCenterIsInsideTheScrubExclusion() throws {
        let exclusions = ContextHelpBadgePolicy.timelineSegmentsBadgeScrubExclusionRects(
            viewportWidth: 500,
            rulerHeight: 40,
            canvasSize: CGSize(width: 500, height: 180)
        )
        let rect = try #require(exclusions.first)
        #expect(rect.contains(CGPoint(x: rect.midX, y: rect.midY)))
    }

    /// Everything outside the badge stays a scrub surface — the badge must not
    /// carve a band out of the ruler.
    @Test func scrubExclusionDoesNotCoverTheRestOfTheRuler() throws {
        let rect = try #require(
            ContextHelpBadgePolicy.timelineSegmentsBadgeRect(
                viewportWidth: 900,
                rulerHeight: 48
            )
        )
        // A touch in the middle of the ruler still scrubs.
        #expect(!rect.contains(CGPoint(x: 450, y: 24)))
        // …and so does one at the left edge.
        #expect(!rect.contains(CGPoint(x: 4, y: 24)))
        #expect(rect.width <= ContextHelpBadgePolicy.touchTargetSize)
    }

    @Test func collapsedRulerHostsNoBadgeAndNoExclusion() {
        #expect(
            ContextHelpBadgePolicy.timelineSegmentsBadgeRect(
                viewportWidth: 800,
                rulerHeight: 8
            ) == nil
        )
        #expect(
            ContextHelpBadgePolicy.timelineSegmentsBadgeScrubExclusionRects(
                viewportWidth: 800,
                rulerHeight: 8,
                canvasSize: CGSize(width: 800, height: 200)
            ).isEmpty
        )
        #expect(
            ContextHelpBadgePolicy.timelineSegmentsBadgeRect(
                viewportWidth: 20,
                rulerHeight: 48
            ) == nil
        )
    }

    @Test func touchTargetIsLargerThanTheDrawnGlyph() {
        #expect(
            ContextHelpBadgePolicy.touchTargetSize > ContextHelpBadgePolicy.badgeSize
        )
    }

    // MARK: - Topic routing

    @Test func everySurfaceHasADistinctTopicAndIdentifiers() {
        let surfaces = ContextHelpBadgePolicy.Surface.allCases
        #expect(Set(surfaces.map(\.topicID)).count == surfaces.count)
        #expect(Set(surfaces.map(\.accessibilityIdentifier)).count == surfaces.count)
        #expect(Set(surfaces.map(\.popupAccessibilityIdentifier)).count == surfaces.count)
        for surface in surfaces {
            #expect(surface.accessibilityIdentifier.hasPrefix("button.context_help."))
            #expect(surface.popupAccessibilityIdentifier.hasPrefix("popup.context_help."))
            #expect(!surface.accessibilityLabelFallback.isEmpty)
        }
    }

    /// The badge topics are authored in `Language/screens/help.json` like every
    /// other topic, so the owner can drop screenshots and edit copy without a
    /// Swift change. A missing topic here means the popup would open empty.
    @Test func badgeTopicsExistInTheHelpCatalog() {
        let topics = HelpContent.topics
        for surface in ContextHelpBadgePolicy.Surface.allCases {
            let topic = ContextHelpTopicPolicy.topic(for: surface, in: topics)
            #expect(topic != nil, "no help topic for \(surface.rawValue)")
            #expect(topic?.slides.isEmpty == false)
            // Every slide carries an imageName so a PNG dropped into
            // Assets.xcassets renders with no further edit.
            for slide in topic?.slides ?? [] {
                #expect(slide.imageName?.isEmpty == false)
                #expect(!slide.description.isEmpty)
            }
        }
    }

    @Test func badgeTopicsAreHiddenFromTheMainHelpTopicList() {
        let topics = HelpContent.topics
        let mainTopics = ContextHelpTopicPolicy.mainScreenTopics(topics)
        for surface in ContextHelpBadgePolicy.Surface.allCases {
            let mainTopicIDs = mainTopics.map(\.id)
            #expect(!mainTopicIDs.contains(surface.topicID))
        }
        // …and hiding them removed nothing else.
        #expect(
            mainTopics.count
                == topics.count - ContextHelpBadgePolicy.Surface.allCases.count
        )
    }

    /// Korean help must not fall back to English just because the caller passed a
    /// subset of the catalog (the main list hides two topics, the popups pass one).
    @Test func koreanLocalizationSurvivesASubsetOfTopics() throws {
        let topics = HelpContent.topics
        let subset = Array(ContextHelpTopicPolicy.mainScreenTopics(topics).prefix(2))
        try #require(!subset.isEmpty)
        let korean = HelpLanguage.korean.immediateLocalizedTopics(from: subset)
        #expect(korean.map(\.id) == subset.map(\.id))
        #expect(korean.map(\.title) != subset.map(\.title))

        let single = try #require(
            ContextHelpTopicPolicy.topic(for: .trackpad, in: topics)
        )
        let koreanSingle = HelpLanguage.korean.immediateLocalizedTopics(from: [single])
        #expect(koreanSingle.count == 1)
        #expect(koreanSingle[0].id == single.id)
    }
}
