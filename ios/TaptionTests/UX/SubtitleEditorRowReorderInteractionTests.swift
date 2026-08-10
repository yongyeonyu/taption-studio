import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
struct SubtitleEditorRowReorderInteractionTests {
    @Test func ReorderGestureAttachesOnlyToTheSubtitleTextLane() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Taption/UI/Release/SubtitleEditorRowComponents.swift"),
            encoding: .utf8
        )
        let textLaneStart = try #require(source.range(of: "subtitleEditorDisplayText"))
        let textLaneEnd = try #require(
            source.range(
                of: "Spacer(minLength: 8)",
                range: textLaneStart.upperBound..<source.endIndex
            )
        )
        let textLane = source[textLaneStart.lowerBound..<textLaneEnd.lowerBound]

        #expect(textLane.contains("SubtitleEditorRowReorderAttachmentModifier("))
        #expect(
            source.components(
                separatedBy: "SubtitleEditorRowReorderAttachmentModifier("
            ).count - 1 == 1
        )
        let timeTagStart = try #require(source.range(of: "func timeTagTextCell("))
        let timeTagEnd = try #require(
            source.range(
                of: "var timeTagPairView:",
                range: timeTagStart.upperBound..<source.endIndex
            )
        )
        #expect(
            !source[timeTagStart.lowerBound..<timeTagEnd.lowerBound]
                .contains("SubtitleEditorRowReorderAttachmentModifier(")
        )
    }

    @Test func PreviewRetimesRowsAndRegeneratesSyntheticSilenceWithoutCanonicalMutation() throws {
        let first = SubtitleSegment(index: 1, start: 1, end: 2, text: "First")
        let second = SubtitleSegment(index: 2, start: 3, end: 5, text: "Second")
        let third = SubtitleSegment(index: 3, start: 6, end: 6.5, text: "Third")
        let canonical = [first, second, third]
        let allRows = SubtitleTimelineRows.rows(
            for: canonical,
            duration: 8,
            fps: 30,
            includeLeading: true,
            includeTrailing: true
        )

        let preview = try #require(
            SubtitleEditorRowReorderPreviewPolicy.resolve(
                allRows: allRows,
                visibleRowIDs: Set(allRows.map(\.id)),
                movingID: third.id,
                targetID: first.id,
                fps: 30
            )
        )

        #expect(canonical == [first, second, third])
        #expect(preview.allRows.filter { !$0.isGap }.map(\.id) == [third.id, first.id, second.id])
        #expect(preview.visibleRows.map(\.id) == preview.allRows.map(\.id))
        #expect(preview.allRows.filter(\.isGap).count == 4)
        #expect(preview.affectedIDs == [first.id, second.id, third.id])
        #expect(
            preview.allRows.filter { !$0.isGap }.map {
                FrameClockSync.segmentFrameRange(for: $0, fps: 30)
            } == [30...45, 75...105, 135...195]
        )
        #expect(preview.allRows.first?.isGap == true)
        #expect(preview.allRows.last?.isGap == true)
    }

    @Test func FilteredPreviewKeepsOnlyVisibleRealRowsAndNeverLeaksSyntheticRows() throws {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
        let allRows = SubtitleTimelineRows.rows(
            for: [first, second, third],
            duration: 6,
            fps: 30,
            includeLeading: true,
            includeTrailing: true
        )

        let preview = try #require(
            SubtitleEditorRowReorderPreviewPolicy.resolve(
                allRows: allRows,
                visibleRowIDs: [first.id, third.id],
                movingID: third.id,
                targetID: first.id,
                fps: 30
            )
        )

        #expect(preview.visibleRows.map(\.id) == [third.id, first.id])
        #expect(preview.visibleRows.allSatisfy { !$0.isGap })
    }

    @Test func EdgeAutoScrollIsZeroInTheInteriorAndDirectionalOnlyAtEdges() {
        #expect(
            SubtitleEditorRowReorderEdgeScrollPolicy.velocity(
                viewportY: 150,
                viewportHeight: 300
            ) == 0
        )
        #expect(
            SubtitleEditorRowReorderEdgeScrollPolicy.velocity(
                viewportY: 0,
                viewportHeight: 300
            ) == -SubtitleEditorRowReorderEdgeScrollPolicy.maximumPointsPerSecond
        )
        #expect(
            SubtitleEditorRowReorderEdgeScrollPolicy.velocity(
                viewportY: 300,
                viewportHeight: 300
            ) == SubtitleEditorRowReorderEdgeScrollPolicy.maximumPointsPerSecond
        )
        #expect(
            SubtitleEditorRowReorderEdgeScrollPolicy.velocity(
                viewportY: SubtitleEditorRowReorderEdgeScrollPolicy.activationInset,
                viewportHeight: 300
            ) == 0
        )
    }

    @Test func ReorderedVisualSlotsStillMapBackToOriginalTargets() {
        let firstID = UUID()
        let movingID = UUID()
        let thirdID = UUID()

        let targets = SubtitleEditorRowReorderSlotProjection.sourceTargetIDs(
            rowIsGap: [true, false, false, false, true],
            sourceTargetIDs: [firstID, movingID, thirdID]
        )

        #expect(targets[0] == nil)
        #expect(targets[1] == firstID)
        #expect(targets[2] == movingID)
        #expect(targets[3] == thirdID)
        #expect(targets[4] == nil)
    }

    @Test func AccessibilityMovesOnlyBetweenVisibleRealRows() throws {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let gap = SubtitleSegment(
            index: 0,
            start: 1,
            end: 2,
            text: "",
            isGap: true
        )
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")

        let down = try #require(
            SubtitleEditorRowReorderAccessibilityPolicy.destination(
                visibleRows: [first, gap, second, third],
                movingID: second.id,
                offset: 1
            )
        )
        let up = try #require(
            SubtitleEditorRowReorderAccessibilityPolicy.destination(
                visibleRows: [first, gap, second, third],
                movingID: second.id,
                offset: -1
            )
        )

        #expect(down.targetID == third.id)
        #expect(down.position == 3)
        #expect(down.count == 3)
        #expect(up.targetID == first.id)
        #expect(up.position == 1)
        #expect(up.count == 3)
        #expect(
            SubtitleEditorRowReorderAccessibilityPolicy.destination(
                visibleRows: [first, gap, second, third],
                movingID: first.id,
                offset: -1
            ) == nil
        )
    }

    @Test func RemountedRetainedHostKeepsTheImmutableOriginalSlotMapping() throws {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let moving = SubtitleSegment(index: 2, start: 2, end: 3, text: "Moving")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
        let canonical = [first, moving, third]
        let firstHost = Self.makeHost(subtitles: canonical, revision: 1)
        let secondHost = Self.makeHost(subtitles: canonical, revision: 1)
        let scrollView = UIScrollView()
        let scrollDriver = SubtitleEditorScrollDriver()
        scrollDriver.attach(scrollView: scrollView)
        let coordinator = SubtitleEditorRowReorderCoordinator()
        coordinator.register(host: firstHost)

        #expect(
            coordinator.begin(
                movingID: moving.id,
                allRows: canonical,
                visibleRows: canonical,
                fps: 30,
                scrollDriver: scrollDriver
            )
        )
        coordinator.update(viewportY: 22)
        #expect(coordinator.preview?.visibleRows.map(\.id) == [moving.id, first.id, third.id])

        coordinator.register(host: secondHost)
        #expect(secondHost.renderedSubtitleIDsForTesting == [moving.id, first.id, third.id])
        #expect(
            secondHost.subtitleEditorRowReorderTargetID(atViewportY: 66)
                == moving.id
        )

        coordinator.update(viewportY: 66)
        #expect(coordinator.preview?.targetID == moving.id)
        #expect(coordinator.preview?.visibleRows.map(\.id) == canonical.map(\.id))
        coordinator.cancel(canonicalRows: canonical)
    }

    @Test func RetainedReorderPatches1288RowsInsideThe240HzBudgetWithoutFullRebuild() throws {
        let subtitles = (0..<1_288).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index),
                end: Double(index) + 0.8,
                text: "Row \(index)"
            )
        }
        let moving = subtitles[644]
        let target = subtitles[643]
        let resolution = try #require(
            SubtitleEditorRowReorderPolicy.resolve(
                subtitles: subtitles,
                movingID: moving.id,
                targetID: target.id,
                fps: 30
            )
        )
        let reordered = resolution.subtitles
        let affected = Set(reordered[resolution.affectedRange].map(\.id))
        let sourceTargetIDs = subtitles.map(\.id)
        let host = Self.makeHost(subtitles: subtitles, revision: 1)
        let baselinePacketRebuildCount = host.packetRebuildCount

        host.presentSubtitleEditorRowReorder(
            rows: subtitles,
            sourceTargetIDs: sourceTargetIDs,
            movingID: moving.id,
            targetID: moving.id,
            affectedIDs: [moving.id]
        )
        host.presentSubtitleEditorRowReorder(
            rows: reordered,
            sourceTargetIDs: sourceTargetIDs,
            movingID: moving.id,
            targetID: target.id,
            affectedIDs: affected
        )

        var samples: [Double] = []
        samples.reserveCapacity(100)
        for sampleIndex in 0..<100 {
            let usesCanonicalOrder = sampleIndex.isMultiple(of: 2)
            let started = ProcessInfo.processInfo.systemUptime
            host.presentSubtitleEditorRowReorder(
                rows: usesCanonicalOrder ? subtitles : reordered,
                sourceTargetIDs: sourceTargetIDs,
                movingID: moving.id,
                targetID: usesCanonicalOrder ? moving.id : target.id,
                affectedIDs: usesCanonicalOrder ? [moving.id] : affected
            )
            samples.append(
                max(0, ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
        }

        let ordered = samples.sorted()
        let p95 = ordered[min(ordered.count - 1, Int(Double(ordered.count) * 0.95))]
        let maximum = ordered.last ?? .infinity
        print(
            "subtitle_editor_reorder_1288_rows "
                + "p95_ms=\(p95) max_ms=\(maximum) budget_ms=\(1_000.0 / 240.0)"
        )
        #expect(p95 <= 1_000.0 / 240.0)
        #expect(maximum <= 1_000.0 / 240.0)
        #expect(host.packetRebuildCount == baselinePacketRebuildCount)
        #expect(host.rowReorderSynchronousFullLayoutCount == 0)
        #expect(host.rowReorderIncrementalUpdateCount >= 102)
        #expect(host.rowReorderLastChangedPresentationCount <= 2)
        #expect(host.renderedIndexForTesting(id: moving.id) == 643)
        #expect(host.renderedIndexForTesting(id: target.id) == 644)
        host.endSubtitleEditorRowReorderPresentation(canonicalRows: subtitles)
    }

    @Test func CoordinatorPublishesPreviewImmediatelyAndCommitsExactlyOnceOnRelease() throws {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let host = SubtitleEditorRowReorderPreviewHostSpy(
            firstTargetID: first.id,
            secondTargetID: second.id
        )
        let scrollView = UIScrollView()
        scrollView.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        scrollView.contentSize = CGSize(width: 320, height: 600)
        let scrollDriver = SubtitleEditorScrollDriver()
        scrollDriver.attach(scrollView: scrollView)
        let coordinator = SubtitleEditorRowReorderCoordinator()
        coordinator.register(host: host)

        #expect(
            coordinator.begin(
                movingID: second.id,
                allRows: [first, second],
                visibleRows: [first, second],
                fps: 30,
                scrollDriver: scrollDriver
            )
        )
        #expect(coordinator.isActive)
        #expect(scrollView.isScrollEnabled == false)
        #expect(host.presented.count == 1)
        #expect(host.presented.last?.affectedIDs == [second.id])

        coordinator.update(viewportY: 20)

        #expect(host.presented.count == 2)
        #expect(host.presented.last?.rows.filter { !$0.isGap }.map(\.id) == [second.id, first.id])
        #expect(host.presented.last?.affectedIDs == [first.id, second.id])

        var commits: [(UUID, UUID)] = []
        coordinator.finish { movingID, targetID in
            commits.append((movingID, targetID))
            return true
        }
        coordinator.finish { _, _ in
            Issue.record("A finished interaction must never commit twice")
            return true
        }

        #expect(commits.count == 1)
        #expect(commits.first?.0 == second.id)
        #expect(commits.first?.1 == first.id)
        #expect(coordinator.isActive)
        #expect(scrollView.isScrollEnabled)
        #expect(host.endCount == 0)

        coordinator.canonicalSourceDidChange(rows: [second, first])

        #expect(!coordinator.isActive)
        #expect(host.endCount == 1)
        #expect(host.endedCanonicalRows?.map(\.id) == [second.id, first.id])
    }

    @Test func ReleaseWithoutRowMovementRestoresTheOrdinarySurfaceWithoutCommit() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Only")
        let host = SubtitleEditorRowReorderPreviewHostSpy(
            firstTargetID: segment.id,
            secondTargetID: segment.id
        )
        let scrollView = UIScrollView()
        let scrollDriver = SubtitleEditorScrollDriver()
        scrollDriver.attach(scrollView: scrollView)
        let coordinator = SubtitleEditorRowReorderCoordinator()
        coordinator.register(host: host)
        #expect(
            coordinator.begin(
                movingID: segment.id,
                allRows: [segment],
                visibleRows: [segment],
                fps: 30,
                scrollDriver: scrollDriver
            )
        )

        var commitCount = 0
        coordinator.finish { _, _ in
            commitCount += 1
            return true
        }

        #expect(commitCount == 0)
        #expect(!coordinator.isActive)
        #expect(host.endCount == 1)
    }

    private static func makeHost(
        subtitles: [SubtitleSegment],
        revision: Int
    ) -> SubtitleEditorScrubTranscriptHostView {
        let host = SubtitleEditorScrubTranscriptHostView()
        host.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        host.configure(
            sourceName: "subtitle-row-reorder-tests",
            subtitles: subtitles,
            layoutKey: SubtitleEditorScrubTranscriptLayoutKey(
                subtitlesRevision: revision,
                projectionKey: .all,
                panelWidthPixels: 640,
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
            ),
            panelBackground: .black,
            rowPresentation: Self.presentation(for:)
        )
        host.layoutIfNeeded()
        return host
    }

    private static func presentation(
        for segment: SubtitleSegment
    ) -> SubtitleEditorScrubTranscriptRowPresentation {
        SubtitleEditorScrubTranscriptRowPresentation(
            id: segment.id,
            rowHeight: 44,
            drawsSelectionChrome: true,
            panelBackgroundColor: .black,
            rowOverlayColor: nil,
            selectionAppearance: SubtitleEditorScrubTranscriptSelectionAppearance(
                fillColor: nil,
                strokeColor: .white,
                usesLeadingAccent: true
            ),
            unselectedOverlapStrokeColor: nil,
            startTimeText: "00:00",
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
}

@MainActor
private final class SubtitleEditorRowReorderPreviewHostSpy:
    SubtitleEditorRowReorderPreviewHost {
    struct Presented {
        let rows: [SubtitleSegment]
        let sourceTargetIDs: [UUID]
        let movingID: UUID
        let targetID: UUID
        let affectedIDs: Set<UUID>
    }

    let subtitleEditorRowReorderViewportHeight: CGFloat = 300
    let firstTargetID: UUID
    let secondTargetID: UUID
    private(set) var presented: [Presented] = []
    private(set) var endCount = 0
    private(set) var endedCanonicalRows: [SubtitleSegment]?

    init(firstTargetID: UUID, secondTargetID: UUID) {
        self.firstTargetID = firstTargetID
        self.secondTargetID = secondTargetID
    }

    func subtitleEditorRowReorderTargetID(atViewportY viewportY: CGFloat) -> UUID? {
        viewportY < subtitleEditorRowReorderViewportHeight / 2
            ? firstTargetID
            : secondTargetID
    }

    func presentSubtitleEditorRowReorder(
        rows: [SubtitleSegment],
        sourceTargetIDs: [UUID],
        movingID: UUID,
        targetID: UUID,
        affectedIDs: Set<UUID>
    ) {
        presented.append(
            Presented(
                rows: rows,
                sourceTargetIDs: sourceTargetIDs,
                movingID: movingID,
                targetID: targetID,
                affectedIDs: affectedIDs
            )
        )
    }

    func endSubtitleEditorRowReorderPresentation(
        canonicalRows: [SubtitleSegment]?
    ) {
        endCount += 1
        endedCanonicalRows = canonicalRows
    }
}
