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

    // MARK: - Visibility: one policy, three badges

    /// Owner 2026-07-29 (confirmed): normal mode only, iPad only, both
    /// orientations. Orientation is deliberately absent from the signature — it
    /// is not a gate — so this table IS the full rule.
    @Test func badgesShowOnlyInNormalModeOnIPad() {
        // iPad, normal — both orientations show.
        #expect(
            ContextHelpBadgePolicy.showsBadges(
                editorUIMode: .landscapeNormal,
                isPhoneIdiom: false
            )
        )
        #expect(
            ContextHelpBadgePolicy.showsBadges(
                editorUIMode: .portraitNormal,
                isPhoneIdiom: false
            )
        )
        // iPad, editing — hidden in both orientations.
        #expect(
            !ContextHelpBadgePolicy.showsBadges(
                editorUIMode: .landscapeEditing,
                isPhoneIdiom: false
            )
        )
        #expect(
            !ContextHelpBadgePolicy.showsBadges(
                editorUIMode: .portraitEditing,
                isPhoneIdiom: false
            )
        )
        // iPhone — hidden in every mode.
        #expect(
            !ContextHelpBadgePolicy.showsBadges(
                editorUIMode: .landscapeNormal,
                isPhoneIdiom: true
            )
        )
        #expect(
            !ContextHelpBadgePolicy.showsBadges(
                editorUIMode: .portraitNormal,
                isPhoneIdiom: true
            )
        )
    }

    /// A caller that cannot state its mode gets no badge. The landscape-editing
    /// frame builder passes nothing, and "unknown" must not mean "show it".
    @Test func unknownModeIsFailClosed() {
        #expect(
            !ContextHelpBadgePolicy.showsBadges(editorUIMode: nil, isPhoneIdiom: false)
        )
        #expect(
            !ContextHelpBadgePolicy.showsBadges(editorUIMode: nil, isPhoneIdiom: true)
        )
    }

    /// Orientation must NOT reach the decision. If someone later adds an
    /// orientation gate, landscape and portrait stop agreeing and this fails.
    @Test func orientationIsNotAGate() {
        for isPhone in [true, false] {
            #expect(
                ContextHelpBadgePolicy.showsBadges(
                    editorUIMode: .landscapeNormal,
                    isPhoneIdiom: isPhone
                ) == ContextHelpBadgePolicy.showsBadges(
                    editorUIMode: .portraitNormal,
                    isPhoneIdiom: isPhone
                )
            )
            #expect(
                ContextHelpBadgePolicy.showsBadges(
                    editorUIMode: .landscapeEditing,
                    isPhoneIdiom: isPhone
                ) == ContextHelpBadgePolicy.showsBadges(
                    editorUIMode: .portraitEditing,
                    isPhoneIdiom: isPhone
                )
            )
        }
    }

    /// All three badges read ONE function. A call site that re-derives the rule
    /// (its own `.isEditing` / `userInterfaceIdiom` test around the badge) is how
    /// three copies drift apart, so the sites are scanned for it.
    @Test func visibilityIsDecidedInOnePlace() throws {
        let sites = [
            "Taption/UI/Release/VideoTimelinePanels.swift",
            "Taption/UI/Release/WaveformPanelView.swift",
            "Taption/UI/Release/EditorCanvasView+PrimaryPanelWidgets.swift"
        ]
        for site in sites {
            let source = try Self.source(site)
            #expect(
                source.contains("ContextHelpBadgePolicy.showsBadges("),
                "\(site) does not route through the shared visibility policy"
            )
        }
        // Every badge placement is guarded — no unguarded ContextHelpBadgeOverlay
        // anywhere in the app. The video-player overlay receives the already
        // resolved value from the canvas owner rather than re-running policy.
        let appRoot = Self.iosRoot.appendingPathComponent("Taption")
        let enumerator = try #require(
            FileManager.default.enumerator(at: appRoot, includingPropertiesForKeys: nil)
        )
        var placementFiles: Set<String> = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let source = try String(contentsOf: url, encoding: .utf8)
            guard source.contains("ContextHelpBadgeOverlay(surface:") else { continue }
            let pathComponents = url.pathComponents
            guard let appRootIndex = pathComponents.lastIndex(of: appRoot.lastPathComponent) else {
                continue
            }
            let relative = pathComponents[(appRootIndex + 1)...].joined(separator: "/")
            placementFiles.insert(relative)
            if relative == "UI/Release/VideoPlayerPanelView.swift" {
                #expect(source.contains("if showsContextHelpBadge"))
            } else {
                #expect(
                    source.contains("ContextHelpBadgePolicy.showsBadges("),
                    "\(relative) places a badge without the shared visibility gate"
                )
            }
        }
        #expect(placementFiles == Set([
            "UI/Release/VideoTimelinePanels.swift",
            "UI/Release/WaveformPanelView.swift",
            "UI/Release/VideoPlayerPanelView.swift"
        ]))
    }

    // MARK: - Coverage: every owner-listed item has a slot

    /// Owner's confirmed three-band split. Each badge covers a fixed list of
    /// items, and the authored topic must give each item its own slide slot with
    /// its own screenshot name — that is how the owner sees where to put what.
    @Test func everySurfaceHasOneSlideSlotPerCoveredItem() throws {
        let topics = HelpContent.topics
        for surface in ContextHelpBadgePolicy.Surface.allCases {
            let topic = try #require(
                ContextHelpTopicPolicy.topic(for: surface, in: topics),
                "no topic for \(surface.rawValue)"
            )
            #expect(
                topic.slides.count == surface.coveredItemSlugs.count,
                "\(surface.rawValue) covers \(surface.coveredItemSlugs.count) items but has \(topic.slides.count) slides"
            )
            #expect(topic.slides.compactMap(\.imageName) == surface.expectedSlideImageNames)
        }
    }

    /// The owner's own words for the middle band, verbatim, so a later edit that
    /// silently drops one (notably 빨콩 — the playhead's red knob) fails.
    @Test func rulerBadgeCoversEveryItemTheOwnerListed() {
        #expect(
            ContextHelpBadgePolicy.Surface.timelineSegments.coveredItemSlugs == [
                "playhead",
                "playhead_red_knob",
                "ruler",
                "markers",
                "clip_segments",
                "subtitle_segments",
                "diamond_handles",
                "global_canvas"
            ]
        )
        #expect(
            ContextHelpBadgePolicy.Surface.videoPlayer.coveredItemSlugs == [
                "video_player",
                "top_menu",
                "subtitle_editor"
            ]
        )
        // Owner (build 34) expanded the trackpad badge into a full gesture
        // reference. The three control items the 07-29 list named keep their
        // slots (and their screenshot names); the gesture slots between them
        // are the shipped policies the widget actually runs.
        #expect(
            ContextHelpBadgePolicy.Surface.trackpad.coveredItemSlugs == [
                "touch_widget",
                "precise_scrub",
                "shuttle",
                "two_finger",
                "taps",
                "subtitle_split",
                "keyboard",
                "playback_menu",
                "special_buttons",
                "zoom_buttons",
                "subtitle_slice_down",
                "clip_slice_up",
                "undo_gesture",
                "redo_gesture",
                "split_confirm",
                "split_cancel",
                "playback_search_mode",
                "playback_target_mode",
                "playback_menu_move",
                "special_step_frames",
                "special_play_pause",
                "special_loop_playback",
                "special_align_timing",
                "special_cut_subtitle",
                "special_cut_clip",
                "special_erase_selection",
                "special_lasso_selection",
                "special_spell_correction",
                "special_translate_english",
                "special_edit_mode",
                "special_save_project",
                "special_microphone",
                "special_undo",
                "special_redo"
            ]
        )
    }

    /// Coverage lists must not overlap: exactly one badge owns each item, or the
    /// three-band split stops being a split.
    @Test func coveredItemsAreNotClaimedByTwoBadges() {
        let all = ContextHelpBadgePolicy.Surface.allCases
            .flatMap(\.expectedSlideImageNames)
        #expect(Set(all).count == all.count)
    }

    @Test func videoBadgeClearsTheSourceStatusRow() {
        // The very top-right corner of the video panel belongs to the source
        // status + close ✕ row; the badge must sit below it, not on it.
        #expect(
            ContextHelpBadgePolicy.videoBadgeTopInset
                > ContextHelpBadgePolicy.touchTargetSize
        )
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
    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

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
