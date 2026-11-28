import Foundation
import Testing
@testable import Taption

/// TYPEFX1128: the subtitle lane is drawn in a retained UIKit page that is
/// re-hosted only when its materialization identity changes. Turning the
/// typing effect on or off must change that identity, or the segment's
/// typewriter badge never appears (owner 2026-11-28, 378 on the iPad).
struct SubtitleTypingEffectTimelineRefreshTests {
    private func identity(_ settings: SubtitleTypingEffectSettings) -> TimelineLiveSurfaceMaterializationIdentity {
        TimelineLiveSurfaceMaterializationIdentity(
            materializationFrame: 10,
            committedFrame: 10,
            totalFrames: 100,
            ownerIdentity: AnyHashable("subtitle_frame_track"),
            contentInvalidationID:
                SubtitleTypingEffectTimelineBadgeMetrics.retainedContentInvalidationID(settings),
            activeSubtitleText: "",
            documentVersion: 1
        )
    }

    @Test func turningTheEffectOnReHostsTheSubtitlePage() {
        let line = UUID()
        let off = SubtitleTypingEffectSettings.empty
        let on = off.setting(line, enabled: true)
        #expect(!identity(off).hasSameMaterializedContent(as: identity(on)))
        #expect(!identity(on).hasSameMaterializedContent(as: identity(on.setting(line, enabled: false))))
    }

    /// Owner's 378 case: the segment starts minutes before the viewport, so an
    /// icon pinned to the block's own start was never on screen.
    @Test func theIconFollowsTheVisibleLeftEdgeOfALongSegment() {
        // Block from content X 100, 50 000 wide; viewport left edge at 20 000.
        let offset = SubtitleTypingEffectTimelineBadgeMetrics.leadingOffset(
            blockStartX: 100, blockWidth: 50_000, viewportOffsetX: -20_000
        )
        #expect(offset == 19_900)
        // Block start on screen: the icon stays at the start.
        #expect(SubtitleTypingEffectTimelineBadgeMetrics.leadingOffset(
            blockStartX: 300, blockWidth: 500, viewportOffsetX: -100
        ) == 0)
        // Only the block's tail is on screen: the icon stops inside the block.
        let hit = SubtitleTypingEffectTimelineBadgeMetrics.hitSize
        #expect(SubtitleTypingEffectTimelineBadgeMetrics.leadingOffset(
            blockStartX: 0, blockWidth: 500, viewportOffsetX: -490
        ) == 500 - hit)
    }

    /// Owner's 378 case: the editor row turned green only after some other
    /// change. Turning the effect on must move the transcript surface's key
    /// (so it re-installs) and the row's reuse token (so that row rebuilds),
    /// while keeping the shared reuse scope (so other rows are reused).
    @Test func turningTheEffectOnRebuildsTheEditorRow() {
        let line = UUID()
        func key(_ ids: [UUID]) -> SubtitleEditorScrubTranscriptVisualStateKey {
            SubtitleEditorScrubTranscriptVisualStateKey(
                overlappingSubtitleIDs: [],
                subtitleLintFindings: [:],
                lowConfidenceSubtitleIDs: [],
                unsavedSubtitleChanges: .empty,
                timelineMarkerFrames: [],
                timelineMarkersFPS: 60,
                interfaceSettings: EditorInterfaceSettings(),
                showsSpeakerIcon: true,
                typingEffectLineIDs: ids
            )
        }
        #expect(key([]) != key([line]))
        func layoutKey(_ ids: [UUID]) -> SubtitleEditorScrubTranscriptLayoutKey {
            SubtitleEditorScrubTranscriptLayoutKey(
                subtitlesRevision: 1,
                projectionKey: .all,
                panelWidthPixels: 1000,
                textSizeStep: 0,
                hidesTimeTags: false,
                usesEditModeRowPresentation: false,
                viewportIndexGeneration: 1,
                visualState: key(ids)
            )
        }
        #expect(layoutKey([]) != layoutKey([line]))
        #expect(layoutKey([]).sharesRowReuseScope(with: layoutKey([line])))

        func token(_ typing: Bool) -> SubtitleEditorScrubTranscriptRowReuseToken {
            SubtitleEditorScrubTranscriptRowReuseToken(
                rowHeight: 44,
                displayIndexIsOdd: false,
                isOverlapping: false,
                isLowConfidence: false,
                hasUnsavedTimingChange: false,
                hasUnsavedTextChange: false,
                hasLintFindings: false,
                hasTypingEffect: typing
            )
        }
        #expect(!token(false).matchesIgnoringParity(token(true)))
    }

    /// Owner 2026-11-28: the four speeds are one slider, slow at the left.
    @Test func theSpeedSliderStepsThroughTheFourPresets() {
        let policy = SubtitleTypingEffectSpeedSliderPolicy.self
        #expect((0...3).map { policy.preset(atSliderValue: Double($0)) }
            == [.slow, .normal, .fast, .veryFast])
        #expect(policy.preset(atSliderValue: 2.4) == .fast)
        #expect(policy.preset(atSliderValue: -1) == .slow)
        #expect(policy.preset(atSliderValue: 9) == .veryFast)
        #expect(policy.index(forSpeed: 1) == 1)
        // A speed between presets shows at the nearest one.
        #expect(policy.index(forSpeed: 1.6) == 2)
    }

    /// Owner's 378 case at 17 % zoom: below the editing zoom no line has a
    /// block view, so every visible line gets its badge from the badge layer.
    /// A line with a block view draws its own badge and is left out.
    @Test func linesWithoutABlockViewGetTheirBadgeFromTheLayer() {
        let a = UUID(), b = UUID()
        let visible = [(a, CGFloat(388), CGFloat(1370)), (b, CGFloat(1760), CGFloat(900))]
        let zoomedOut = SubtitleTypingEffectTimelineBadgeMetrics.blocksWithoutView(
            visible: visible, interactiveIDs: []
        )
        #expect(zoomedOut.map(\.id) == [a, b])
        #expect(zoomedOut.first?.x == 388)
        let editing = SubtitleTypingEffectTimelineBadgeMetrics.blocksWithoutView(
            visible: visible, interactiveIDs: [a]
        )
        #expect(editing.map(\.id) == [b])
    }

    @Test func aSpeedChangeKeepsTheSubtitlePage() {
        let on = SubtitleTypingEffectSettings.empty.setting(UUID(), enabled: true)
        #expect(identity(on).hasSameMaterializedContent(as: identity(on.withSpeed(2))))
    }
}
