import CoreGraphics
import Testing
import Foundation
@testable import Taption

struct SubtitleEditModeCoordinatorTests {
    @Test func navigationIndexMovesAcrossGapInclusiveSubtitleOrder() {
        let first = UUID()
        let gap = UUID()
        let second = UUID()
        let subtitles = [
            SubtitleSegment(id: first, index: 1, start: 0, end: 1, text: "A"),
            SubtitleSegment(id: gap, index: 2, start: 1, end: 2, text: "", isGap: true),
            SubtitleSegment(id: second, index: 3, start: 2, end: 3, text: "B")
        ]
        let index = SubtitleEditModeCoordinator.navigationIndex(subtitles: subtitles, fps: 30)

        #expect(index.adjacentID(from: first, direction: .down) == gap)
        #expect(index.adjacentID(from: gap, direction: .down) == second)
        #expect(index.adjacentID(from: gap, direction: .up) == first)
        #expect(index.isGap(gap))
        #expect(!index.isGap(second))
    }

    @Test func navigationIndexCanSkipGapsForTextEditingFocus() {
        let first = UUID()
        let gap = UUID()
        let second = UUID()
        let subtitles = [
            SubtitleSegment(id: first, index: 1, start: 0, end: 1, text: "A"),
            SubtitleSegment(id: gap, index: 2, start: 1, end: 2, text: "", isGap: true),
            SubtitleSegment(id: second, index: 3, start: 2, end: 3, text: "B")
        ]
        let index = SubtitleEditModeCoordinator.navigationIndex(
            subtitles: subtitles,
            fps: 30,
            includesGaps: false
        )

        #expect(index.adjacentID(from: first, direction: .down) == second)
        #expect(index.adjacentID(from: second, direction: .up) == first)
        #expect(index.adjacentID(from: gap, direction: .down) == nil)
        #expect(index.isGap(gap))
    }

    @Test func navigationIndexCachesCenterFrameForSelectionFocus() {
        let id = UUID()
        let subtitles = [
            SubtitleSegment(id: id, index: 1, start: 1, end: 3, text: "A")
        ]
        let index = SubtitleEditModeCoordinator.navigationIndex(subtitles: subtitles, fps: 30)

        #expect(index.centerFrame(for: id) == 60)
    }

    @Test func segmentSurfacePanUsesTrackpadDirectionAndSensitivity() {
        let anchor = SubtitleEditModeSegmentPan.Anchor(frame: 100, x: 200)
        let target = SubtitleEditModeSegmentPan.targetFrame(
            anchor: anchor,
            locationX: 300,
            viewportWidth: 400,
            zoomScale: Double(TimelineZoomState.fitScale),
            totalFrames: 1_000,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity,
            horizontalMultiplier: SubtitleEditModeSegmentPan.fixedHorizontalMultiplier
        )
        let expectedDelta = CGFloat(1_000) * TimelineTrackpadPanDirection.navigationFractionDelta(
            forTouchTranslation: 100,
            touchWidth: 400,
            sensitivity: TimelineTrackpadView.globalCanvasPanSensitivity
                * SubtitleEditModeSegmentPan.zoomSensitivityMultiplier(for: Double(TimelineZoomState.fitScale))
        )

        #expect(target == 100 + Int(expectedDelta.rounded()))
        #expect(SubtitleEditModeSegmentPan.fixedHorizontalMultiplier == 1)
    }

    @Test func segmentSurfacePanIgnoresTheConfigurableTouchWidgetMultiplier() throws {
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(
                "Taption/UX/Release/SubtitleEditModeCoordinator.swift"
            )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)
        let start = try #require(
            source.range(of: "func updateSubtitleEditModeSegmentPan(")
        )
        let end = try #require(
            source.range(
                of: "\n    }\n}",
                range: start.lowerBound..<source.endIndex
            )
        )
        let route = String(source[start.lowerBound..<end.upperBound])

        #expect(route.contains(
            "horizontalMultiplier: SubtitleEditModeSegmentPan.fixedHorizontalMultiplier"
        ))
        #expect(!route.contains("trackpadHorizontalSensitivityMultiplier"))
    }
}
