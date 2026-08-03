import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Owner 538 bug: cancelling any popup by tapping outside it blanked the
/// subtitle editor rows until the next drag. Root cause: the viewport index
/// was keyed on whole `EditorInterfaceSettings` identity, so popup
/// apply/cancel paths (settings revert on outside-tap, VAD apply, defaults
/// load) discarded the exact index for the approximate one, snapping the
/// scroll content height under a deep scroll offset. The policy under test
/// keys invalidation on resolved height inputs only, and preserves the
/// installed rows whenever the row count is intact.
struct SubtitleEditorViewportInvalidationPolicyTests {
    private func metrics(
        wrappingWidth: CGFloat = 300,
        fontSize: CGFloat = 16,
        maxLineCount: Int = 3,
        singleLineRowHeight: CGFloat = 32,
        multiLineRowHeight: CGFloat = 54,
        subtitleLineSpacing: CGFloat = 2
    ) -> SubtitleEditorViewportIndexBuildMetrics {
        SubtitleEditorViewportIndexBuildMetrics(
            wrappingWidth: wrappingWidth,
            fontSize: fontSize,
            maxLineCount: maxLineCount,
            singleLineRowHeight: singleLineRowHeight,
            multiLineRowHeight: multiLineRowHeight,
            subtitleLineSpacing: subtitleLineSpacing
        )
    }

    private func signature(
        revision: Int = 7,
        count: Int = 648,
        projectionKey: SubtitleEditorSpeakerFilterProjectionKey = .all,
        displayScale: CGFloat = 2,
        metrics: SubtitleEditorViewportIndexBuildMetrics? = nil
    ) -> SubtitleEditorViewportIndexInvalidationPolicy.Signature {
        SubtitleEditorViewportIndexInvalidationPolicy.Signature(
            subtitlesRevision: revision,
            subtitleCount: count,
            projectionKey: projectionKey,
            displayScale: displayScale,
            metrics: metrics ?? self.metrics()
        )
    }

    @Test func identicalSignatureKeepsInstalledIndex() {
        let previous = signature()
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: previous,
                next: signature(),
                installedRowCount: 648
            ) == .keepInstalledIndex
        )
    }

    @Test func equalCountSpeakerProjectionChangeInvalidatesInstalledIndex() {
        let s1 = SubtitleEditorSpeakerFilterPolicy.projectionKey(
            speakerID: "S1",
            query: ""
        )
        let s2 = SubtitleEditorSpeakerFilterPolicy.projectionKey(
            speakerID: "S2",
            query: ""
        )

        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(count: 1, projectionKey: s1),
                next: signature(count: 1, projectionKey: s2),
                installedRowCount: 1
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    /// The popup-cancel regression: height-irrelevant settings churn must not
    /// invalidate anything. The signature intentionally has no settings field,
    /// so two resolves that only differ in locale/trackpad/VAD/palette
    /// settings produce equal signatures.
    @Test func heightIrrelevantSettingsChangeProducesEqualSignatures() {
        var a = EditorInterfaceSettings()
        var b = EditorInterfaceSettings()
        a.invertsTrackpadDirection = true
        b.invertsTrackpadDirection = false
        b.voiceInputLocaleIdentifier = "en-US"
        b.waveformVADEnabled = !a.waveformVADEnabled
        b.playheadSliceAction = a.playheadSliceAction == .clip ? .subtitle : .clip

        func makeMetrics(_ settings: EditorInterfaceSettings) -> SubtitleEditorViewportIndexBuildMetrics {
            SubtitleEditorViewportIndexBuildMetrics(
                wrappingWidth: SubtitleEditorPanelLayoutMetrics.subtitleTextWrappingWidth(
                    forPanelWidth: 420
                ),
                fontSize: EditorTextScaleMetrics.editorFontSize(for: settings),
                maxLineCount: 3,
                singleLineRowHeight: EditorTextScaleMetrics.editorSingleLineRowHeight(for: settings),
                multiLineRowHeight: EditorTextScaleMetrics.editorMultiLineRowHeight(for: settings),
                subtitleLineSpacing: SubtitleEditorPanelLayoutMetrics.subtitleLineSpacing
            )
        }

        #expect(a != b)
        #expect(makeMetrics(a) == makeMetrics(b))
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(metrics: makeMetrics(a)),
                next: signature(metrics: makeMetrics(b)),
                installedRowCount: 648
            ) == .keepInstalledIndex
        )
    }

    @Test func textScaleChangePreservesRowsWhileRebuilding() {
        var scaled = EditorInterfaceSettings()
        scaled.textSizeStep = EditorInterfaceSettings.defaultTextSizeStep + 2
        let base = EditorInterfaceSettings()
        #expect(
            EditorTextScaleMetrics.editorFontSize(for: base)
                != EditorTextScaleMetrics.editorFontSize(for: scaled)
        )
        let previous = signature(
            metrics: metrics(fontSize: EditorTextScaleMetrics.editorFontSize(for: base))
        )
        let next = signature(
            metrics: metrics(fontSize: EditorTextScaleMetrics.editorFontSize(for: scaled))
        )
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: previous,
                next: next,
                installedRowCount: 648
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    @Test func revisionBumpWithStableCountPreservesRows() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(revision: 7),
                next: signature(revision: 8),
                installedRowCount: 648
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    @Test func layoutWidthChangePreservesRows() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(metrics: metrics(wrappingWidth: 300)),
                next: signature(metrics: metrics(wrappingWidth: 260)),
                installedRowCount: 648
            ) == .preserveInstalledIndexAndRebuild
        )
    }

    @Test func rowCountChangeRebuildsFromApproximate() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(revision: 7, count: 648),
                next: signature(revision: 8, count: 649),
                installedRowCount: 648
            ) == .rebuildFromApproximate
        )
    }

    @Test func firstResolveWithoutInstalledIndexRebuildsFromApproximate() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: nil,
                next: signature(),
                installedRowCount: 0
            ) == .rebuildFromApproximate
        )
    }

    /// A stale installed index that no longer matches the incoming row count
    /// (e.g. missed install during rapid mutation) must never be preserved:
    /// `subtitles[range]` indexes with the installed bounds.
    @Test func staleInstalledCountRebuildsFromApproximate() {
        #expect(
            SubtitleEditorViewportIndexInvalidationPolicy.action(
                previous: signature(revision: 7, count: 650),
                next: signature(revision: 8, count: 648),
                installedRowCount: 650
            ) == .rebuildFromApproximate
        )
    }
}

// MARK: - C-4: rebuild cause and incremental preservation

/// C-4. The invalidation policy above answers "may the installed rows stay on
/// screen"; it always answered "yes, and rebuild every row in background". One
/// device session scheduled 107 all-row passes over 646 captions because every
/// subtitle mutation advances `subtitleSourceRevision`, including retimes,
/// which cannot move a row offset at all: the exact builder reads `text` and
/// `isGap` only.
struct SubtitleEditorViewportRowContentDiffTests {
    private func segment(
        id: UUID = UUID(),
        index: Int = 0,
        start: TimeInterval = 0,
        end: TimeInterval = 1,
        text: String = "row",
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: start,
            end: end,
            text: text,
            speaker: nil,
            speakerLineAssignments: nil,
            isGap: isGap,
            source: nil
        )
    }

    private func document(_ count: Int) -> [SubtitleSegment] {
        (0..<count).map { offset in
            segment(
                index: offset,
                start: TimeInterval(offset),
                end: TimeInterval(offset) + 0.8,
                text: "caption \(offset)"
            )
        }
    }

    @Test func identicalDocumentsReportNoRowContentChange() {
        let before = document(646)
        let result = SubtitleEditorViewportRowContentDiff.classify(
            before: before,
            after: before,
            maximumReplacementWidth: 64
        )
        #expect(result.shape == .rowContentUnchanged)
        #expect(!result.hasTimingDifference)
    }

    /// The 107-rebuild root: a retime keeps every id, text and gap flag, so no
    /// row offset can move, yet it advances the revision the signature is keyed
    /// on.
    @Test func retimeReportsRowContentUnchangedWithTimingDifference() {
        let before = document(646)
        var after = before
        after[300] = SubtitleSegment(
            id: before[300].id,
            index: before[300].index,
            start: before[300].start + 0.25,
            end: before[300].end + 0.25,
            text: before[300].text,
            speaker: before[300].speaker,
            speakerLineAssignments: before[300].speakerLineAssignments,
            isGap: before[300].isGap,
            source: before[300].source
        )
        let result = SubtitleEditorViewportRowContentDiff.classify(
            before: before,
            after: after,
            maximumReplacementWidth: 64
        )
        #expect(result.shape == .rowContentUnchanged)
        #expect(result.hasTimingDifference)
    }

    /// A speaker-only commit also moves no row height. It is reported apart
    /// from a retime so the log can tell the two causes apart.
    @Test func speakerOnlyChangeReportsNoTimingDifference() {
        let before = document(12)
        var after = before
        after[4] = SubtitleSegment(
            id: before[4].id,
            index: before[4].index,
            start: before[4].start,
            end: before[4].end,
            text: before[4].text,
            speaker: "speaker_2",
            speakerLineAssignments: nil,
            isGap: before[4].isGap,
            source: before[4].source
        )
        let result = SubtitleEditorViewportRowContentDiff.classify(
            before: before,
            after: after,
            maximumReplacementWidth: 64
        )
        #expect(result.shape == .rowContentUnchanged)
        #expect(!result.hasTimingDifference)
    }

    @Test func singleRowTextEditIsABoundedReplacement() {
        let before = document(646)
        var after = before
        after[123] = SubtitleSegment(
            id: before[123].id,
            index: before[123].index,
            start: before[123].start,
            end: before[123].end,
            text: "edited caption text",
            speaker: nil,
            speakerLineAssignments: nil,
            isGap: false,
            source: nil
        )
        #expect(
            SubtitleEditorViewportRowContentDiff.classify(
                before: before,
                after: after,
                maximumReplacementWidth: 64
            ).shape == .boundedReplacement(before: 123..<124, after: 123..<124)
        )
    }

    @Test func insertedRowIsABoundedReplacementWithUnequalRanges() {
        let before = document(20)
        var after = before
        after.insert(segment(index: 7, start: 6.9, end: 7.0, text: "new"), at: 7)
        #expect(
            SubtitleEditorViewportRowContentDiff.classify(
                before: before,
                after: after,
                maximumReplacementWidth: 64
            ).shape == .boundedReplacement(before: 7..<7, after: 7..<8)
        )
    }

    @Test func deletedRowIsABoundedReplacementWithUnequalRanges() {
        let before = document(20)
        var after = before
        after.remove(at: 5)
        #expect(
            SubtitleEditorViewportRowContentDiff.classify(
                before: before,
                after: after,
                maximumReplacementWidth: 64
            ).shape == .boundedReplacement(before: 5..<6, after: 5..<5)
        )
    }

    @Test func wideRewriteFallsBackToWholeDocument() {
        let before = document(200)
        let after = before.enumerated().map { offset, row in
            SubtitleSegment(
                id: row.id,
                index: row.index,
                start: row.start,
                end: row.end,
                text: "rewritten \(offset)",
                speaker: nil,
                speakerLineAssignments: nil,
                isGap: false,
                source: nil
            )
        }
        #expect(
            SubtitleEditorViewportRowContentDiff.classify(
                before: before,
                after: after,
                maximumReplacementWidth: 64
            ).shape == .wholeDocument
        )
    }
}

/// Equivalence proof for the incremental splice: for every supported edit shape
/// the spliced offsets and id map must equal the full exact rebuild exactly.
/// The splice is only allowed to exist because of this file.
struct SubtitleEditorViewportIndexSpliceEquivalenceTests {
    private let metrics = SubtitleEditorViewportIndexBuildMetrics(
        wrappingWidth: 260,
        fontSize: 16,
        maxLineCount: 3,
        singleLineRowHeight: 32,
        multiLineRowHeight: 54,
        subtitleLineSpacing: 2
    )

    private func segment(
        id: UUID = UUID(),
        index: Int = 0,
        text: String,
        isGap: Bool = false
    ) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: TimeInterval(index),
            end: TimeInterval(index) + 0.8,
            text: text,
            speaker: nil,
            speakerLineAssignments: nil,
            isGap: isGap,
            source: nil
        )
    }

    /// Mixes short rows, rows long enough to soft-wrap past the 260pt wrapping
    /// width, and gap rows, so the spliced suffix carries more than one height.
    private func document(_ count: Int) -> [SubtitleSegment] {
        (0..<count).map { offset in
            if offset % 7 == 0 {
                return segment(index: offset, text: "", isGap: true)
            }
            if offset % 3 == 0 {
                return segment(
                    index: offset,
                    text: "a considerably longer caption line \(offset) that has to wrap across more than one rendered line"
                )
            }
            return segment(index: offset, text: "short \(offset)")
        }
    }

    private func fullBuild(_ rows: [SubtitleSegment]) -> SubtitleEditorViewportIndexBuildResult {
        SubtitleEditorViewportIndexBuilder.build(
            items: rows.map {
                SubtitleEditorViewportIndexBuildItem(id: $0.id, text: $0.text, isGap: $0.isGap)
            },
            metrics: metrics
        )
    }

    private func expectSpliceMatchesFullRebuild(
        before: [SubtitleSegment],
        after: [SubtitleSegment],
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let installed = fullBuild(before)
        let diff = SubtitleEditorViewportRowContentDiff.classify(
            before: before,
            after: after,
            maximumReplacementWidth: 64
        )
        guard case let .boundedReplacement(beforeRange, afterRange) = diff.shape else {
            Issue.record("expected a bounded replacement", sourceLocation: sourceLocation)
            return
        }
        guard let spliced = SubtitleEditorViewportIndexBuilder.splice(
            installedRowOffsets: installed.rowOffsets,
            installedRowIndexByID: installed.rowIndexByID,
            before: before,
            after: after,
            beforeRange: beforeRange,
            afterRange: afterRange,
            metrics: metrics
        ) else {
            Issue.record("splice declined a supported edit", sourceLocation: sourceLocation)
            return
        }
        let expected = fullBuild(after)
        #expect(spliced.rowOffsets == expected.rowOffsets, sourceLocation: sourceLocation)
        #expect(spliced.rowIndexByID == expected.rowIndexByID, sourceLocation: sourceLocation)
    }

    @Test func textEditKeepingRowCountMatchesFullRebuild() {
        let before = document(120)
        var after = before
        after[64] = segment(
            id: before[64].id,
            index: before[64].index,
            text: "a replacement caption that is long enough to wrap onto a second rendered line"
        )
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    @Test func shrinkingTextEditMatchesFullRebuild() {
        let before = document(120)
        var after = before
        after[63] = segment(id: before[63].id, index: before[63].index, text: "x")
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    @Test func splitInsertingARowMatchesFullRebuild() {
        let before = document(120)
        var after = before
        after[40] = segment(id: before[40].id, index: 40, text: "left half")
        after.insert(segment(index: 41, text: "right half of the split caption"), at: 41)
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    @Test func deletingARowMatchesFullRebuild() {
        let before = document(120)
        var after = before
        after.remove(at: 33)
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    @Test func editingTheFirstRowMatchesFullRebuild() {
        let before = document(60)
        var after = before
        after[0] = segment(
            id: before[0].id,
            index: 0,
            text: "the very first row now wraps because it carries a much longer caption body"
        )
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    @Test func editingTheLastRowMatchesFullRebuild() {
        let before = document(60)
        var after = before
        after[59] = segment(id: before[59].id, index: 59, text: "final row rewritten")
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    @Test func gapRowConversionMatchesFullRebuild() {
        let before = document(60)
        var after = before
        after[7] = segment(id: before[7].id, index: 7, text: "gap became a caption", isGap: false)
        expectSpliceMatchesFullRebuild(before: before, after: after)
    }

    /// Fail-closed: the splice must decline rather than return an index built
    /// from offsets that do not describe `before`.
    @Test func spliceDeclinesWhenInstalledOffsetsDoNotDescribeBefore() {
        let before = document(40)
        var after = before
        after[10] = segment(id: before[10].id, index: 10, text: "edited")
        let mismatched = fullBuild(document(41))
        #expect(
            SubtitleEditorViewportIndexBuilder.splice(
                installedRowOffsets: mismatched.rowOffsets,
                installedRowIndexByID: mismatched.rowIndexByID,
                before: before,
                after: after,
                beforeRange: 10..<11,
                afterRange: 10..<11,
                metrics: metrics
            ) == nil
        )
    }

    /// Fail-closed: suffix lengths that do not line up would recover heights
    /// from the wrong rows.
    @Test func spliceDeclinesWhenSuffixLengthsDisagree() {
        let before = document(40)
        let after = document(40)
        let installed = fullBuild(before)
        #expect(
            SubtitleEditorViewportIndexBuilder.splice(
                installedRowOffsets: installed.rowOffsets,
                installedRowIndexByID: installed.rowIndexByID,
                before: before,
                after: after,
                beforeRange: 10..<12,
                afterRange: 10..<11,
                metrics: metrics
            ) == nil
        )
    }
}

/// C-4. `rebuild_action` recorded the outcome and nothing recorded the cause,
/// so a 107-rebuild session could not be attributed. These pin the vocabulary
/// and the suppression contract.
struct SubtitleEditorViewportIndexRebuildPolicyTests {
    private func metrics(
        wrappingWidth: CGFloat = 300,
        fontSize: CGFloat = 16,
        maxLineCount: Int = 3,
        singleLineRowHeight: CGFloat = 32,
        multiLineRowHeight: CGFloat = 54,
        subtitleLineSpacing: CGFloat = 2
    ) -> SubtitleEditorViewportIndexBuildMetrics {
        SubtitleEditorViewportIndexBuildMetrics(
            wrappingWidth: wrappingWidth,
            fontSize: fontSize,
            maxLineCount: maxLineCount,
            singleLineRowHeight: singleLineRowHeight,
            multiLineRowHeight: multiLineRowHeight,
            subtitleLineSpacing: subtitleLineSpacing
        )
    }

    private func signature(
        revision: Int = 7,
        count: Int = 646,
        projectionKey: SubtitleEditorSpeakerFilterProjectionKey = .all,
        displayScale: CGFloat = 2,
        metrics: SubtitleEditorViewportIndexBuildMetrics? = nil
    ) -> SubtitleEditorViewportIndexInvalidationPolicy.Signature {
        SubtitleEditorViewportIndexInvalidationPolicy.Signature(
            subtitlesRevision: revision,
            subtitleCount: count,
            projectionKey: projectionKey,
            displayScale: displayScale,
            metrics: metrics ?? self.metrics()
        )
    }

    private func decide(
        previous: SubtitleEditorViewportIndexInvalidationPolicy.Signature?,
        next: SubtitleEditorViewportIndexInvalidationPolicy.Signature,
        installedRowCount: Int = 646,
        installedIsExact: Bool = true,
        diff: SubtitleEditorViewportRowContentDiff.Result
    ) -> SubtitleEditorViewportIndexRebuildPolicy.Decision {
        SubtitleEditorViewportIndexRebuildPolicy.decide(
            previous: previous,
            next: next,
            installedRowCount: installedRowCount,
            installedIndexIsExactForInstalledContent: installedIsExact,
            rowContentDiff: { diff }
        )
    }

    private func unchanged(timingMoved: Bool) -> SubtitleEditorViewportRowContentDiff.Result {
        SubtitleEditorViewportRowContentDiff.Result(
            shape: .rowContentUnchanged,
            hasTimingDifference: timingMoved
        )
    }

    private func bounded(
        before: Range<Int>,
        after: Range<Int>
    ) -> SubtitleEditorViewportRowContentDiff.Result {
        SubtitleEditorViewportRowContentDiff.Result(
            shape: .boundedReplacement(before: before, after: after),
            hasTimingDifference: false
        )
    }

    /// The measured regression: a retime bumped the revision, the signature
    /// moved, and an all-row background pass was scheduled. It must now cost
    /// nothing at all.
    @Test func retimeCommitSchedulesNoRebuild() {
        let decision = decide(
            previous: signature(revision: 7),
            next: signature(revision: 8),
            diff: unchanged(timingMoved: true)
        )
        #expect(decision.action == .keepInstalledIndex)
        #expect(decision.reason == .timingOnly)
    }

    @Test func nonLayoutContentBumpSchedulesNoRebuild() {
        let decision = decide(
            previous: signature(revision: 7),
            next: signature(revision: 8),
            diff: unchanged(timingMoved: false)
        )
        #expect(decision.action == .keepInstalledIndex)
        #expect(decision.reason == .revisionBumpNoLayoutChange)
    }

    @Test func unchangedSignatureReportsSignatureUnchanged() {
        let decision = decide(
            previous: signature(),
            next: signature(),
            diff: unchanged(timingMoved: false)
        )
        #expect(decision.action == .keepInstalledIndex)
        #expect(decision.reason == .signatureUnchanged)
    }

    @Test func firstResolveReportsFirstBuild() {
        #expect(
            decide(
                previous: nil,
                next: signature(),
                diff: unchanged(timingMoved: false)
            ) == SubtitleEditorViewportIndexRebuildPolicy.Decision(
                action: .rebuildFromApproximate,
                reason: .firstBuild
            )
        )
        #expect(
            decide(
                previous: signature(revision: 7),
                next: signature(revision: 8),
                installedRowCount: 0,
                diff: unchanged(timingMoved: false)
            ).reason == .firstBuild
        )
    }

    /// The "0 subtitles took 270.9 ms" record: an empty document scheduled a
    /// debounced background pass over nothing, and the debounce was then
    /// reported as the build time.
    @Test func emptyDocumentSchedulesNoRebuild() {
        let decision = decide(
            previous: signature(revision: 7, count: 0),
            next: signature(revision: 8, count: 0),
            installedRowCount: 0,
            diff: unchanged(timingMoved: false)
        )
        #expect(decision.action == .keepInstalledIndex)
        #expect(decision.reason == .emptyDocument)
        // Including the first resolve of a project that has no subtitles yet.
        #expect(
            decide(
                previous: nil,
                next: signature(revision: 1, count: 0),
                installedRowCount: 0,
                diff: unchanged(timingMoved: false)
            ) == SubtitleEditorViewportIndexRebuildPolicy.Decision(
                action: .keepInstalledIndex,
                reason: .emptyDocument
            )
        )
    }

    @Test func textScaleChangeReportsFontChangeAndRebuildsEveryRow() {
        let decision = decide(
            previous: signature(metrics: metrics(fontSize: 16)),
            next: signature(metrics: metrics(fontSize: 20)),
            diff: unchanged(timingMoved: false)
        )
        #expect(decision.action == .preserveInstalledIndexAndRebuild)
        #expect(decision.reason == .fontChange)
    }

    @Test func wrappingWidthChangeReportsViewportResize() {
        let decision = decide(
            previous: signature(metrics: metrics(wrappingWidth: 300)),
            next: signature(metrics: metrics(wrappingWidth: 260)),
            diff: unchanged(timingMoved: false)
        )
        #expect(decision.action == .preserveInstalledIndexAndRebuild)
        #expect(decision.reason == .viewportResize)
    }

    @Test func displayScaleChangeReportsDisplayScaleChange() {
        #expect(
            decide(
                previous: signature(displayScale: 2),
                next: signature(displayScale: 3),
                diff: unchanged(timingMoved: false)
            ).reason == .displayScaleChange
        )
    }

    @Test func boundedTextEditOnAnExactIndexSplicesIncrementally() {
        let decision = decide(
            previous: signature(revision: 7),
            next: signature(revision: 8),
            diff: bounded(before: 200..<201, after: 200..<201)
        )
        #expect(decision.action == .incrementalSplice)
        #expect(decision.reason == .textEdit)
    }

    @Test func boundedCountChangeOnAnExactIndexSplicesIncrementally() {
        let decision = decide(
            previous: signature(revision: 7, count: 646),
            next: signature(revision: 8, count: 647),
            installedRowCount: 646,
            diff: bounded(before: 200..<200, after: 200..<201)
        )
        #expect(decision.action == .incrementalSplice)
        #expect(decision.reason == .countChange)
    }

    /// The approximate index uses a different height model, so exact spliced
    /// rows must never be mixed into it.
    @Test func boundedEditOnAnApproximateIndexTakesTheFullPass() {
        let decision = decide(
            previous: signature(revision: 7),
            next: signature(revision: 8),
            installedIsExact: false,
            diff: bounded(before: 200..<201, after: 200..<201)
        )
        #expect(decision.action == .preserveInstalledIndexAndRebuild)
        #expect(decision.reason == .textEdit)
    }

    @Test func editWiderThanTheSynchronousBudgetTakesTheFullPass() {
        let decision = decide(
            previous: signature(revision: 7),
            next: signature(revision: 8),
            diff: bounded(before: 200..<240, after: 200..<240)
        )
        #expect(decision.action == .preserveInstalledIndexAndRebuild)
        #expect(decision.reason == .textEdit)
    }

    @Test func wholeDocumentDiffReportsDocumentReplaced() {
        let decision = decide(
            previous: signature(revision: 7, count: 646),
            next: signature(revision: 8, count: 900),
            installedRowCount: 646,
            diff: SubtitleEditorViewportRowContentDiff.Result(
                shape: .wholeDocument,
                hasTimingDifference: false
            )
        )
        #expect(decision.action == .rebuildFromApproximate)
        #expect(decision.reason == .documentReplaced)
    }

    /// A stale installed count must be repaired even when the document itself
    /// reports no row-content change.
    @Test func staleInstalledCountRebuildsEvenWhenRowContentIsUnchanged() {
        let decision = decide(
            previous: signature(revision: 7, count: 650),
            next: signature(revision: 8, count: 646),
            installedRowCount: 650,
            diff: unchanged(timingMoved: true)
        )
        #expect(decision.action == .rebuildFromApproximate)
        #expect(decision.reason == .documentReplaced)
    }
}
