import Foundation
import Testing
@testable import Taption

struct SubtitleLineDisplayPolicyTests {
    @Test func segmentDisplayUsesTextOnly() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Line", source: "detail")

        #expect(SubtitleLineDisplayPolicy.activeSubtitleText(for: segment) == "Line")
        #expect(SubtitleLineDisplayPolicy.displayLines(for: segment) == ["Line"])
    }

    @Test func policyNormalizesCrossPlatformLineBreaks() {
        let raw = "first\r\nsecond\u{2028}third"
        let lines = SubtitleLineDisplayPolicy.displayLines(for: raw)

        #expect(lines.count == 3)
        #expect(lines[0] == "first")
        #expect(lines[1] == "second")
        #expect(lines[2] == "third")
    }

    @Test func policyMatchesSegmentTextForEditorAndTimeline() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "first\nsecond\nthird")

        #expect(SubtitleLineDisplayPolicy.displayLines(for: segment) == SubtitleMultilineTextPolicy.displayLines(for: segment.text))
    }

    @Test func timelineSegmentPresentationPreservesShiftEnterLineBreaks() {
        let displayLines = SubtitleEditorLineWrappingPolicy.displayLines(
            for: "first line\nsecond line",
            width: 320,
            fontSize: 15,
            maxLines: 3
        )

        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy.renderedText(
                from: displayLines
            ) == "first line ⏎\nsecond line"
        )
        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy.lineLimit(
                for: displayLines,
                softWrapLineLimit: nil
            ) == 2
        )
        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy
                .retainedStaticDisplayLines(displayLines) == displayLines
        )
    }

    @Test func timelineVisibleLineCountUsesAvailableSegmentHeight() {
        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy.maximumVisibleLineCount(
                blockHeight: 70,
                fontSize: 15
            ) == 3
        )
    }

    @Test func activeEditingSegmentOwnsOneTopTextSurface() {
        let editingID = UUID()
        let otherID = UUID()

        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy.isEditingSessionTarget(
                activeEditingSegmentID: editingID,
                segmentID: editingID
            )
        )
        #expect(
            !TimelineSubtitleSegmentTextPresentationPolicy.isEditingSessionTarget(
                activeEditingSegmentID: editingID,
                segmentID: otherID
            )
        )
        #expect(
            !TimelineSubtitleSegmentTextPresentationPolicy
                .usesRetainedStaticTextLayer(
                    requested: true,
                    isEditingSessionTarget: true
                )
        )
        #expect(
            TimelineSubtitleSegmentTextPresentationPolicy
                .usesRetainedStaticTextLayer(
                    requested: true,
                    isEditingSessionTarget: false
                )
        )
    }
}
