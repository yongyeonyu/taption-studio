import Testing
@testable import Taption

/// Equivalence tests for the `assumeSortedByStartTime` cold-rebuild hint on
/// `SubtitleTimelineRows`. The hint lets `timelineDerivedState()` verify start
/// order once and skip per-stage O(n) re-checks; passing it must never change
/// any output. The contract is caller-verified: the hint is only passed as
/// `true` after `areSortedByStartTime` returned `true` for the same input.
struct SubtitleTimelineRowsSortedHintTests {
    private let fps = 30.0

    private var sortedSegments: [SubtitleSegment] {
        [
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A"),
            SubtitleSegment(index: 2, start: 1.5, end: 2.5, text: "B"),
            // 1-frame quantization overlap against the previous end.
            SubtitleSegment(index: 3, start: 2.48, end: 4.0, text: "C"),
            SubtitleSegment(index: 4, start: 6.0, end: 7.0, text: "D")
        ]
    }

    private var unsortedSegments: [SubtitleSegment] {
        [
            SubtitleSegment(index: 3, start: 6.0, end: 7.0, text: "D"),
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A"),
            SubtitleSegment(index: 2, start: 1.5, end: 2.5, text: "B")
        ]
    }

    @Test func sortedInputVerifiesAndHintMatchesUnhintedOutputs() {
        let segments = sortedSegments
        #expect(SubtitleTimelineRows.areSortedByStartTime(segments))

        let correctedUnhinted = SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: segments,
            fps: fps
        )
        let correctedHinted = SubtitleTimelineRows.correctingQuantizationOverlaps(
            for: segments,
            fps: fps,
            assumeSortedByStartTime: true
        )
        #expect(correctedHinted == correctedUnhinted)

        let rowsUnhinted = SubtitleTimelineRows.rows(
            for: correctedUnhinted,
            duration: 10.0,
            fps: fps,
            includeLeading: true,
            includeTrailing: true
        )
        let rowsHinted = SubtitleTimelineRows.rows(
            for: correctedHinted,
            duration: 10.0,
            fps: fps,
            includeLeading: true,
            includeTrailing: true,
            assumeSortedByStartTime: true
        )
        #expect(rowsHinted == rowsUnhinted)

        let overlapsUnhinted = SubtitleTimelineRows.overlappingSegmentIDs(
            for: correctedUnhinted,
            fps: fps,
            alreadyCorrectedForQuantization: true
        )
        let overlapsHinted = SubtitleTimelineRows.overlappingSegmentIDs(
            for: correctedHinted,
            fps: fps,
            alreadyCorrectedForQuantization: true,
            assumeSortedByStartTime: true
        )
        #expect(overlapsHinted == overlapsUnhinted)
    }

    @Test func hintCarriesThroughOverlapDetectionWithRealOverlaps() {
        // Two genuinely overlapping captions must be reported identically with
        // and without the hint (filtered subsequence stays ordered).
        let overlapping = [
            SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "A"),
            SubtitleSegment(index: 2, start: 1.0, end: 3.0, text: "B"),
            SubtitleSegment(index: 3, start: 5.0, end: 6.0, text: "C")
        ]
        #expect(SubtitleTimelineRows.areSortedByStartTime(overlapping))
        let unhinted = SubtitleTimelineRows.overlappingSegmentIDs(
            for: overlapping,
            fps: fps
        )
        let hinted = SubtitleTimelineRows.overlappingSegmentIDs(
            for: overlapping,
            fps: fps,
            assumeSortedByStartTime: true
        )
        #expect(hinted == unhinted)
        #expect(hinted.contains(overlapping[0].id))
        #expect(hinted.contains(overlapping[1].id))
        #expect(!hinted.contains(overlapping[2].id))
    }

    @Test func hintedThousandCaptionFastPathMatchesExactOverlapResult() {
        let segments = (0..<1_000).map { offset in
            let start = Double(offset) * 1.8
            return SubtitleSegment(
                index: offset + 1,
                start: start,
                end: start + 1.2,
                text: "Caption \(offset + 1)"
            )
        }
        #expect(SubtitleTimelineRows.areSortedByStartTime(segments))

        let exact = SubtitleTimelineRows.overlappingSegmentIDs(
            for: segments,
            fps: fps,
            alreadyCorrectedForQuantization: true
        )
        let hinted = SubtitleTimelineRows.overlappingSegmentIDs(
            for: segments,
            fps: fps,
            alreadyCorrectedForQuantization: true,
            assumeSortedByStartTime: true
        )

        #expect(hinted == exact)
        #expect(hinted.isEmpty)
    }

    @Test func hintedFastPathFallsBackForSilenceAndInvalidRows() {
        let caption = SubtitleSegment(index: 1, start: 0.0, end: 2.0, text: "A")
        let silence = SubtitleSegment(
            index: 2,
            start: 1.0,
            end: 3.0,
            text: "",
            isGap: true
        )
        let invalid = SubtitleSegment(
            index: 3,
            start: 4.0,
            end: 4.0,
            text: "Invalid"
        )

        let hinted = SubtitleTimelineRows.overlappingSegmentIDs(
            for: [caption, silence, invalid],
            fps: fps,
            alreadyCorrectedForQuantization: true,
            assumeSortedByStartTime: true
        )

        #expect(hinted == Set([caption.id, silence.id]))
        #expect(!hinted.contains(invalid.id))
    }

    @Test func unsortedInputStillSortsWhenHintIsFalse() {
        let segments = unsortedSegments
        #expect(!SubtitleTimelineRows.areSortedByStartTime(segments))

        // Default path (hint = false) must keep the legacy sort behavior.
        let rows = SubtitleTimelineRows.rows(
            for: segments,
            duration: 10.0,
            fps: fps,
            includeLeading: true,
            includeTrailing: true
        )
        let realRows = rows.filter { !$0.isGap }
        #expect(realRows.map(\.text) == ["A", "B", "D"])
        for index in 1..<rows.count {
            #expect(rows[index - 1].start <= rows[index].start)
        }
    }

    @Test func projectedRowsReuseRangesWithoutChangingFractionalFPSOutput() {
        let fractionalFPS = 60_000.0 / 1_001.0
        let segments = [
            SubtitleSegment(index: 3, start: 4.017, end: 5.503, text: "C"),
            SubtitleSegment(index: 1, start: 0.137, end: 1.119, text: "A"),
            SubtitleSegment(index: 2, start: 2.011, end: 3.997, text: "B")
        ]
        let frameRanges = segments.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fractionalFPS)
        }
        let projected = SubtitleTimelineRows.projectedRows(
            for: segments,
            precomputedFrameRanges: frameRanges,
            duration: 8.0,
            fps: fractionalFPS,
            includeLeading: true,
            includeTrailing: true
        )
        let legacyRows = SubtitleTimelineRows.rows(
            for: segments,
            duration: 8.0,
            fps: fractionalFPS,
            includeLeading: true,
            includeTrailing: true
        )

        #expect(projected.rows == legacyRows)
        #expect(
            projected.frameRanges
                == legacyRows.map {
                    FrameClockSync.segmentFrameRange(for: $0, fps: fractionalFPS)
                }
        )
        #expect(
            projected.presentationSegments
                == TimelineSnapshot.presentationSegments(
                    from: legacyRows,
                    normalizedFPS: fractionalFPS
                )
        )
        #expect(
            projected.frameIndex
                == FrameClockSegmentIndex(
                    subtitles: legacyRows,
                    frameRanges: projected.frameRanges
                )
        )
    }
}
