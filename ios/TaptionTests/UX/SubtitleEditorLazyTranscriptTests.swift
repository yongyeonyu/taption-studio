import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
struct SubtitleEditorLazyTranscriptTests {
    private static func makeSegments(count: Int) -> [SubtitleSegment] {
        (0..<count).map { index in
            SubtitleSegment(
                index: index,
                start: Double(index),
                end: Double(index) + 0.9,
                text: "Subtitle line \(index) with representative Korean & English 자막 텍스트"
            )
        }
    }

    private static func makeLayoutKey(revision: Int) -> SubtitleEditorScrubTranscriptLayoutKey {
        SubtitleEditorScrubTranscriptLayoutKey(
            subtitlesRevision: revision,
            projectionKey: .all,
            panelWidthPixels: 720,
            textSizeStep: 0,
            hidesTimeTags: false,
            usesEditModeRowPresentation: false,
            viewportIndexGeneration: 0,
            visualState: SubtitleEditorScrubTranscriptVisualStateKey(
                overlappingSubtitleIDs: [],
                subtitleLintFindings: [:],
                lowConfidenceSubtitleIDs: [],
                unsavedSubtitleChanges: .empty,
                timelineMarkerFrames: [],
                timelineMarkersFPS: 30,
                interfaceSettings: EditorInterfaceSettings(),
                showsSpeakerIcon: false
            )
        )
    }

    private static func makePacket(
        for segment: SubtitleSegment,
        height: CGFloat = 44
    ) -> SubtitleEditorScrubTranscriptRowPresentation {
        SubtitleEditorScrubTranscriptRowPresentation(
            id: segment.id,
            rowHeight: height,
            drawsSelectionChrome: true,
            panelBackgroundColor: .black,
            rowOverlayColor: nil,
            selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance(
                fillColor: nil,
                strokeColor: .white,
                usesLeadingAccent: true
            ),
            unselectedOverlapStrokeColor: nil,
            startTimeText: String(format: "%.2f", segment.start),
            endTimeText: nil,
            showsTimeDivider: false,
            timeColumnWidth: 60,
            timeTextColor: .white,
            timeBorderColor: .gray,
            timeDividerColor: .gray,
            textLines: [segment.text],
            textColor: .white,
            fontSize: 15,
            lineHeight: 20,
            showsLowConfidenceUnderline: false,
            speakerBadges: [],
            speakerLaneWidth: 0,
            warningColor: nil,
            markerColor: nil,
            markerBadgeText: nil,
            deleteFillColor: .darkGray,
            deleteBorderColor: .gray,
            deleteSymbolColor: .white,
            gapPrimaryActionText: nil,
            gapSecondaryActionText: nil,
            gapActionTextColor: .white
        )
    }

    private static func makeToken(for segment: SubtitleSegment) -> SubtitleEditorScrubTranscriptRowReuseToken {
        SubtitleEditorScrubTranscriptRowReuseToken(
            rowHeight: 44,
            displayIndexIsOdd: !segment.index.isMultiple(of: 2),
            isOverlapping: false,
            isLowConfidence: false,
            hasUnsavedTimingChange: false,
            hasUnsavedTextChange: false,
            hasLintFindings: false
        )
    }

    @Test func focusedTimeInkChangesWithoutRebuildingTheRowAndKeepsWarningInk() {
        var row = Self.makePacket(for: Self.makeSegments(count: 1)[0])
        #expect(row.timeInk(focused: true) == row.timeTextColor)
        row.selectedTimeTextColor = .systemOrange
        #expect(row.timeInk(focused: true) == UIColor.systemOrange)
        #expect(row.timeInk(focused: false) == row.timeTextColor)
        // Overlap and unsaved times have no selected override.
        row.selectedTimeTextColor = nil
        #expect(row.timeInk(focused: true) == row.timeTextColor)
    }

    @Test func lazyTranscriptConfigureBuildsOnlyVisibleWindowOutOf1000Rows() {
        let segments = Self.makeSegments(count: 1_000)
        var builtIDs: [UUID] = []
        let host = SubtitleEditorScrubTranscriptHostView()
        host.frame = CGRect(x: 0, y: 0, width: 360, height: 700)
        host.layoutIfNeeded()
        host.configurePromotion(
            SubtitleEditorScrubTranscriptPromotionState(
                isPromoted: true,
                usesEditModeRowPresentation: false,
                isPlaybackFollowActive: false,
                mirroredActiveSubtitleID: segments[0].id,
                exposedRowID: nil,
                exposedRowExtensionHeight: 0
            ),
            scrollDriver: nil
        )

        let lazyStarted = ProcessInfo.processInfo.systemUptime
        host.configure(
            sourceName: "lazy-1000",
            subtitles: segments,
            layoutKey: Self.makeLayoutKey(revision: 1),
            panelBackground: .black,
            rowPresentation: { segment in
                builtIDs.append(segment.id)
                _ = SubtitleEditorLineWrappingPolicy.displayLines(
                    for: segment.text,
                    width: 240,
                    fontSize: 15,
                    maxLines: 2
                )
                return Self.makePacket(for: segment)
            },
            rowReuseToken: { Self.makeToken(for: $0) },
            rowHeightProvider: { _ in 44 }
        )
        host.layoutIfNeeded()
        let lazyElapsedMs = (ProcessInfo.processInfo.systemUptime - lazyStarted) * 1_000
        let lazyBuildCount = builtIDs.count

        // Side-by-side eager comparison
        var eagerBuildCount = 0
        let eagerHost = SubtitleEditorScrubTranscriptHostView()
        eagerHost.frame = CGRect(x: 0, y: 0, width: 360, height: 700)
        eagerHost.layoutIfNeeded()
        let eagerStarted = ProcessInfo.processInfo.systemUptime
        eagerHost.configure(
            sourceName: "eager-1000",
            subtitles: segments,
            layoutKey: Self.makeLayoutKey(revision: 1),
            panelBackground: .black,
            rowPresentation: { segment in
                eagerBuildCount += 1
                _ = SubtitleEditorLineWrappingPolicy.displayLines(
                    for: segment.text,
                    width: 240,
                    fontSize: 15,
                    maxLines: 2
                )
                return Self.makePacket(for: segment)
            },
            rowReuseToken: { Self.makeToken(for: $0) },
            rowHeightProvider: nil
        )
        eagerHost.layoutIfNeeded()
        let eagerElapsedMs = (ProcessInfo.processInfo.systemUptime - eagerStarted) * 1_000
        let speedup = eagerElapsedMs / max(0.001, lazyElapsedMs)
        print(
            String(
                format: "[PERF20X1226-W4-BENCH] scrub_configure_1000_eager_ms=%.3f lazy_ms=%.3f speedup=%.2fx eager_builds=%d lazy_builds=%d",
                eagerElapsedMs,
                lazyElapsedMs,
                speedup,
                eagerBuildCount,
                lazyBuildCount
            )
        )

        #expect(host.packetRebuildCount == 1)
        #expect(lazyBuildCount > 0)
        #expect(lazyBuildCount <= 60)
        #expect(host.renderedSubtitleIDsForTesting.count == 1_000)
        #expect(host.startTimeTextForTesting(id: segments[0].id) == "0.00")
    }

    @Test func lazyTranscriptIncrementalSingleRowEditAvoidsOffscreenTokenAndPresentationWork() {
        var segments = Self.makeSegments(count: 1_000)
        var builtPresentationCount = 0
        var reuseTokenCallCount = 0
        let host = SubtitleEditorScrubTranscriptHostView()
        host.frame = CGRect(x: 0, y: 0, width: 360, height: 700)
        host.layoutIfNeeded()
        host.configurePromotion(
            SubtitleEditorScrubTranscriptPromotionState(
                isPromoted: true,
                usesEditModeRowPresentation: false,
                isPlaybackFollowActive: false,
                mirroredActiveSubtitleID: segments[0].id,
                exposedRowID: nil,
                exposedRowExtensionHeight: 0
            ),
            scrollDriver: nil
        )

        host.configure(
            sourceName: "lazy-inc-1000",
            subtitles: segments,
            layoutKey: Self.makeLayoutKey(revision: 1),
            panelBackground: .black,
            rowPresentation: { segment in
                builtPresentationCount += 1
                return Self.makePacket(for: segment)
            },
            rowReuseToken: { segment in
                reuseTokenCallCount += 1
                return Self.makeToken(for: segment)
            },
            rowHeightProvider: { _ in 44 }
        )
        host.layoutIfNeeded()

        builtPresentationCount = 0
        reuseTokenCallCount = 0
        segments[3] = segments[3].updatingText("Edited row 3")
        host.configure(
            sourceName: "lazy-inc-1000",
            subtitles: segments,
            layoutKey: Self.makeLayoutKey(revision: 2),
            panelBackground: .black,
            rowPresentation: { segment in
                builtPresentationCount += 1
                return Self.makePacket(for: segment)
            },
            rowReuseToken: { segment in
                reuseTokenCallCount += 1
                return Self.makeToken(for: segment)
            },
            rowHeightProvider: { _ in 44 }
        )
        host.layoutIfNeeded()

        #expect(host.packetRebuildCount == 1)
        #expect(builtPresentationCount == 1)
        #expect(reuseTokenCallCount <= 60)
    }

    @Test func lazyTranscriptMaterializesRowsOnDemandWhenScrolledToRow500() {
        let segments = Self.makeSegments(count: 1_000)
        var builtIDs = Set<UUID>()
        let host = SubtitleEditorScrubTranscriptHostView()
        host.frame = CGRect(x: 0, y: 0, width: 360, height: 700)
        host.layoutIfNeeded()
        let driver = SubtitleEditorScrollDriver()
        host.configurePromotion(
            SubtitleEditorScrubTranscriptPromotionState(
                isPromoted: true,
                usesEditModeRowPresentation: false,
                isPlaybackFollowActive: false,
                mirroredActiveSubtitleID: segments[0].id,
                exposedRowID: nil,
                exposedRowExtensionHeight: 0
            ),
            scrollDriver: driver
        )
        host.configure(
            sourceName: "lazy-scroll-1000",
            subtitles: segments,
            layoutKey: Self.makeLayoutKey(revision: 1),
            panelBackground: .black,
            rowPresentation: { segment in
                builtIDs.insert(segment.id)
                return Self.makePacket(for: segment)
            },
            rowReuseToken: { Self.makeToken(for: $0) },
            rowHeightProvider: { _ in 44 }
        )
        host.layoutIfNeeded()

        #expect(!builtIDs.contains(segments[500].id))
        #expect(!builtIDs.contains(segments[999].id))

        // Scroll via the mirror scroll driver to row 500.
        driver.onScrollOffsetChangedForScrubMirror?(500 * 44)
        host.layoutIfNeeded()
        #expect(builtIDs.contains(segments[500].id))
        #expect(!builtIDs.contains(segments[999].id))
    }
}
