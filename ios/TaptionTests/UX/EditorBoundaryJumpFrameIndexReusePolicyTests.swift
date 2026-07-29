import Foundation
import Testing
@testable import Taption

/// C-4 (b): the edit-mode `<<` / `>>` settle reuses ContentViewModel's resident
/// timeline-cache index instead of rebuilding a whole-document
/// `FrameClockSegmentIndex`. Reuse is only legal when the resident index is
/// positionally aligned with the rows the settle would have indexed, so these
/// tests pin both the accept and the fail-closed reject cases.
struct EditorBoundaryJumpFrameIndexReusePolicyTests {
    private func segment(
        index: Int,
        start: TimeInterval,
        end: TimeInterval,
        text: String = "row"
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: UUID(),
            index: index,
            start: start,
            end: end,
            text: text
        )
    }

    private func rows(count: Int) -> [SubtitleSegment] {
        (0..<count).map {
            segment(
                index: $0 + 1,
                start: TimeInterval($0),
                end: TimeInterval($0) + 0.5,
                text: "row \($0)"
            )
        }
    }

    @Test func reusesTheResidentIndexWhenItIndexesExactlyTheseRows() {
        let rows = rows(count: 5)
        let resident = FrameClockSegmentIndex(subtitles: rows, fps: 30)

        let reused = EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
            resident,
            matching: rows
        )

        #expect(reused != nil)
        #expect(reused == resident)
    }

    @Test func reusedIndexResolvesTheSameSelectionAsAFreshBuild() {
        let rows = rows(count: 5)
        let resident = FrameClockSegmentIndex(subtitles: rows, fps: 30)
        let reused = EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
            resident,
            matching: rows
        )
        let rebuilt = FrameClockSegmentIndex(subtitles: rows, fps: 30)

        for frame in 0...150 {
            #expect(
                PlaybackSubtitleSync.boundaryJumpSelectionID(
                    in: reused ?? rebuilt,
                    currentFrame: frame
                )
                    == PlaybackSubtitleSync.boundaryJumpSelectionID(
                        in: rebuilt,
                        currentFrame: frame
                    )
            )
        }
    }

    @Test func failsClosedWithoutAResidentIndex() {
        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
                nil,
                matching: rows(count: 3)
            ) == nil
        )
    }

    @Test func failsClosedOnEmptyRows() {
        let resident = FrameClockSegmentIndex(subtitles: rows(count: 3), fps: 30)
        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
                resident,
                matching: []
            ) == nil
        )
    }

    @Test func failsClosedOnARowCountMismatch() {
        let all = rows(count: 6)
        let resident = FrameClockSegmentIndex(subtitles: all, fps: 30)

        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
                resident,
                matching: Array(all.dropLast())
            ) == nil
        )
    }

    @Test func failsClosedWhenTheRowsBelongToADifferentDocument() {
        let resident = FrameClockSegmentIndex(subtitles: rows(count: 4), fps: 30)

        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
                resident,
                matching: rows(count: 4)
            ) == nil
        )
    }

    @Test func failsClosedWhenTheRowOrderDoesNotMatchTheIndexOrder() {
        let all = rows(count: 4)
        let resident = FrameClockSegmentIndex(subtitles: all, fps: 30)

        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy.residentIndex(
                resident,
                matching: all.reversed()
            ) == nil
        )
    }

    @Test func namesTheMeasuredPathForTheDeviceLog() {
        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy
                .measurementSource(reusedResidentIndex: true) == "resident_timeline_cache"
        )
        #expect(
            EditorBoundaryJumpFrameIndexReusePolicy
                .measurementSource(reusedResidentIndex: false) == "rebuilt_full_document"
        )
    }
}
