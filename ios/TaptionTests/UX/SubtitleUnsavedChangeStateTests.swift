import Testing
@testable import Taption

struct SubtitleUnsavedChangeStateTests {
    @Test func movedSilenceReceivesTimingHighlightWithoutTextMarker() {
        let gap = SubtitleSegment(
            id: UUID(),
            index: 1,
            start: 1,
            end: 2,
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )
        let baseline = SubtitleSavedChangeBaseline([gap])

        let changed = baseline.changes(in: [
            gap.updatingTiming(start: 2, end: 3)
        ])

        #expect(changed.hasTimingChange(for: gap.id))
        #expect(changed.hasTimingHighlight(for: gap.id))
        #expect(!changed.hasTextChange(for: gap.id))
    }

    @Test func newlyMaterializedSilenceReceivesTimingHighlightOnly() {
        let gap = SubtitleSegment(
            id: UUID(),
            index: 1,
            start: 1,
            end: 2,
            text: "",
            isGap: true,
            source: SubtitleTimelineRows.silenceSource
        )

        let changed = SubtitleSavedChangeBaseline([]).changes(in: [gap])

        #expect(changed.hasTimingHighlight(for: gap.id))
        #expect(!changed.hasTextChange(for: gap.id))
    }

    @Test func boundedIncrementalRefreshMatchesFullRefreshAndPreservesUntouchedMarkers() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
        let added = SubtitleSegment(index: 4, start: 5.5, end: 6.5, text: "Added")
        let baseline = SubtitleSavedChangeBaseline([first, second, third])
        let firstPassRows = [
            first.updatingText("First edited"),
            second,
            third
        ]
        let firstPass = baseline.changes(
            in: firstPassRows,
            updating: .empty,
            changedSegmentIDs: [first.id]
        )
        let secondPassRows = [
            firstPassRows[0],
            second.updatingTiming(start: 2, end: 3.5),
            third,
            added
        ]
        let incremental = baseline.changes(
            in: secondPassRows,
            updating: firstPass,
            changedSegmentIDs: [second.id, added.id]
        )

        #expect(incremental == baseline.changes(in: secondPassRows))
        #expect(incremental.hasTextChange(for: first.id))
        #expect(incremental.hasTimingHighlight(for: second.id))
        #expect(incremental.hasTextChange(for: added.id))
    }

    @Test func exactStructuralSpliceRefreshMatchesFullRefreshAndClearsRemovedIDs() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 4, text: "Second")
        let third = SubtitleSegment(index: 3, start: 5, end: 6, text: "Third")
        let right = SubtitleSegment(index: 4, start: 3, end: 4, text: "Second")
        let baseline = SubtitleSavedChangeBaseline([first, second, third])
        let previous = baseline.changes(
            in: [first.updatingText("First edited"), second, third]
        )
        let after = [
            first.updatingText("First edited"),
            second.updatingTiming(start: 2, end: 3),
            right,
            third
        ]

        let incremental = baseline.changes(
            from: [first.updatingText("First edited"), second, third],
            to: after,
            updating: previous,
            beforeRange: 1..<2,
            afterRange: 1..<3
        )

        #expect(incremental == baseline.changes(in: after))
        #expect(incremental.hasTextChange(for: first.id))
        #expect(incremental.hasTimingHighlight(for: second.id))
        #expect(incremental.hasTextChange(for: right.id))
    }

    @Test func textAndTimingChangesAreTrackedSeparatelyFromSavedBaseline() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let baseline = SubtitleSavedChangeBaseline([first, second])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0.1, end: 1.1),
            second.updatingText("Second edited")
        ])

        #expect(changed.hasTimingChange(for: first.id))
        #expect(changed.hasTimingHighlight(for: first.id))
        #expect(!changed.hasTextChange(for: first.id))
        #expect(!changed.hasTimingChange(for: second.id))
        #expect(!changed.hasTimingHighlight(for: second.id))
        #expect(changed.hasTextChange(for: second.id))
        #expect(changed.changedSegmentCount == 2)
    }

    @Test func newRowsAreMarkedAsTextAndTimingChanges() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let added = SubtitleSegment(index: 2, start: 2, end: 3, text: "Added")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [first, added])

        #expect(changed.hasTimingChange(for: added.id))
        #expect(changed.hasTimingHighlight(for: added.id))
        #expect(changed.hasTextChange(for: added.id))
    }

    @Test func durationChangeCreatesTimingHighlight() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0, end: 1.2)
        ])

        #expect(changed.hasTimingChange(for: first.id))
        #expect(changed.hasTimingHighlight(for: first.id))
    }

    @Test func positionOnlyReflowCreatesTimingHighlightForEveryMovedSegment() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let third = SubtitleSegment(index: 3, start: 4, end: 5, text: "Third")
        let baseline = SubtitleSavedChangeBaseline([first, second, third])

        let changed = baseline.changes(in: [
            first,
            second.updatingTiming(start: 1, end: 2),
            third.updatingTiming(start: 3, end: 4)
        ])

        #expect(changed.hasTimingChange(for: second.id))
        #expect(changed.hasTimingChange(for: third.id))
        #expect(changed.hasTimingHighlight(for: second.id))
        #expect(changed.hasTimingHighlight(for: third.id))
    }

    @Test func positionOnlyReflowCreatesTimingHighlightInIncrementalRefresh() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let baseline = SubtitleSavedChangeBaseline([first, second])
        let movedSecond = second.updatingTiming(start: 4, end: 5)

        let changed = baseline.changes(
            in: [first, movedSecond],
            updating: .empty,
            changedSegmentIDs: [second.id]
        )

        #expect(changed.hasTimingChange(for: second.id))
        #expect(changed.hasTimingHighlight(for: second.id))
        #expect(!changed.hasTimingHighlight(for: first.id))
    }

    @Test func attachedTrimHighlightsOnlySegmentsWhoseLengthsChanged() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        let third = SubtitleSegment(index: 3, start: 3, end: 4, text: "Third")
        let baseline = SubtitleSavedChangeBaseline([first, second, third])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0, end: 1.5),
            second.updatingTiming(start: 1.5, end: 2.0),
            third
        ])

        #expect(changed.hasTimingHighlight(for: first.id))
        #expect(changed.hasTimingHighlight(for: second.id))
        #expect(!changed.hasTimingHighlight(for: third.id))
    }

    @Test func speakerOnlyChangesDoNotCreateTextOrTimingMarkers() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First", speaker: "00")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [first.updatingSpeaker("01")])

        #expect(!changed.hasTimingChange(for: first.id))
        #expect(!changed.hasTimingHighlight(for: first.id))
        #expect(!changed.hasTextChange(for: first.id))
        #expect(changed.hasMetadataChange(for: first.id))
        #expect(!changed.isEmpty)
    }

    @Test func speakerAvatarChoiceIsTrackedAsPersistableMetadata() {
        let first = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "First",
            speaker: "00"
        )
        let baseline = SubtitleSavedChangeBaseline([first])
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 9
            ),
            animationSeed: 91
        )
        let updated = first.updatingSpeakerAvatarPerformance(
            performance,
            at: 0,
            visibleLineCount: 1
        )
        let full = baseline.changes(in: [updated])
        let incremental = baseline.changes(
            in: [updated],
            updating: .empty,
            changedSegmentIDs: [first.id]
        )
        let structural = baseline.changes(
            from: [first],
            to: [updated],
            updating: .empty,
            beforeRange: 0..<1,
            afterRange: 0..<1
        )

        #expect(full.hasMetadataChange(for: first.id))
        #expect(incremental == full)
        #expect(structural == full)
        #expect(!full.hasTextChange(for: first.id))
        #expect(!full.hasTimingChange(for: first.id))
    }

    @Test func tinyTimingNoiseInsideToleranceDoesNotCreateMarker() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let baseline = SubtitleSavedChangeBaseline([first])

        let changed = baseline.changes(in: [
            first.updatingTiming(start: 0.0002, end: 1.0002)
        ])

        #expect(changed.isEmpty)
        #expect(!changed.hasTimingHighlight(for: first.id))
    }

    @Test func exactInsertedRowsMatchFullStructuralRefresh() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "Second")
        let baseline = SubtitleSavedChangeBaseline([first, second])
        let left = first.updatingTiming(start: 0, end: 0.5)
        let right = SubtitleSegment(index: 3, start: 0.5, end: 1, text: first.text)
        let after = [left, right, second]

        let incremental = baseline.changes(
            from: [first, second],
            updating: .empty,
            beforeRange: 0..<1,
            inserted: [left, right]
        )

        #expect(incremental == baseline.changes(in: after))
    }
}
