import Foundation
import Testing
@testable import Taption

/// item#3 — recomputing subtitle timeline positions after a clip trim/ripple so
/// each subtitle stays anchored to the source content it covers. Exercises the
/// pure `NLESubtitleTrimSync` bridge end-to-end over the live models.
struct NLESubtitleTrimSyncTests {
    private let fps = 30.0
    private func t(_ frame: Int) -> TimeInterval { FrameClockSync.time(for: frame, fps: 30) }

    // Fixture clips default to ONE shared media file (`displayName`/media frame
    // count); placement across clips requires shared source identity AND, since
    // KPD-154 #5, shared per-instance lineage (`instance`). `instance: nil` uses
    // the deterministic same-file fallback, so same-`displayName` fixtures still
    // share exactly as before the lineage change.
    private func clip(
        _ id: String,
        tl: Int,
        src: Int,
        frames: Int,
        displayName: String = "shared-source",
        instance: String? = nil,
        sourceMediaFrameCount: Int = 200
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id, order: 0, kind: .video, sourceURL: nil, displayName: displayName,
            timelineStartFrame: tl, timelineEndFrame: tl + frames,
            timelineStart: Double(tl) / fps, timelineEnd: Double(tl + frames) / fps,
            sourceFrameCount: frames, sourceDuration: Double(frames) / fps,
            sourceStartFrame: src, sourceEndFrame: src + frames,
            sourceStart: Double(src) / fps, sourceEnd: Double(src + frames) / fps,
            sourceMediaFrameCount: sourceMediaFrameCount,
            fps: fps, sourceSize: nil,
            sourceInstanceID: instance
        )
    }

    private func speechAnalysis(
        for subtitle: SubtitleSegment,
        words: [SubtitleWordTiming]
    ) -> SpeechTimelineAnalysis? {
        let totalCanonicalFrames = max(
            60,
            words.map { Int(ceil($0.end * fps)) }.max() ?? 0
        )
        return SpeechTimelineAnalysisBuilder.make(
            recognitionJobID: UUID(),
            wordTimings: words,
            vadSpeechRanges: [RecognitionTimeRange(
                start: t(0),
                end: t(totalCanonicalFrames)
            )],
            vadStatus: "complete",
            subtitleCues: [subtitle],
            canonicalFPS: fps,
            totalCanonicalFrames: totalCanonicalFrames,
            sourceFrameMaps: [],
            provenances: [
                SpeechAnalysisProvenance(
                    purpose: "word_boundary",
                    strategyID: "test_word_boundary",
                    strategyVersion: "1",
                    generatedByCommitSHA: "test",
                    components: [],
                    parameters: []
                )
            ]
        )
    }

    @Test func progressiveSilenceSpanningClipsShrinksWithLeadingTrim() {
        let previous = [clip("A", tl: 0, src: 0, frames: 100), clip("B", tl: 100, src: 100, frames: 100)]
        let updated = [clip("A", tl: 0, src: 40, frames: 60), clip("B", tl: 60, src: 100, frames: 100)]
        let silence = SubtitleSegment(index: 1, start: t(0), end: t(140), text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let caption = SubtitleSegment(index: 2, start: t(140), end: t(180), text: "speech")
        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: [silence, caption], fps: fps
        )

        #expect(result.count == 2)
        #expect(result.first?.id == silence.id)
        #expect(result.first?.isGap == true)
        #expect(result.first?.source == silence.source)
        #expect(result.first.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == 0...100)
        #expect(result.last.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == 100...140)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: result, fps: fps).isEmpty)
    }

    @Test func consumedTrailingSilenceIsDroppedWithItsSourceFrames() {
        let silence = SubtitleSegment(index: 1, start: t(80), end: t(100), text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: [clip("A", tl: 0, src: 0, frames: 100)],
            updatedClips: [clip("A", tl: 0, src: 0, frames: 70)],
            subtitles: [silence], fps: fps
        )
        #expect(result.isEmpty)
    }

    @Test func deletedPrefixClipsLeaveOnlySurvivingProgressiveSilence() {
        // Actual 0075 frame sidecar: cuts 239/410, leading silence 0..<525.
        let previous = [
            clip("A", tl: 0, src: 0, frames: 239, sourceMediaFrameCount: 1039),
            clip("B", tl: 239, src: 239, frames: 171, sourceMediaFrameCount: 1039),
            clip("C", tl: 410, src: 410, frames: 629, sourceMediaFrameCount: 1039)
        ]
        let updated = [clip("C", tl: 0, src: 410, frames: 629, sourceMediaFrameCount: 1039)]
        let silence = SubtitleSegment(index: 1, start: t(0), end: t(525), text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let caption = SubtitleSegment(index: 2, start: t(525), end: t(585), text: "speech")
        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: [silence, caption], fps: fps
        )
        #expect(result.count == 2)
        #expect(result.first?.id == silence.id)
        #expect(result.first.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == 0...115)
        #expect(result.last.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == 115...175)
        #expect(SubtitleTimelineRows.overlappingSegmentIDs(for: result, fps: fps).isEmpty)
    }

    @Test func timelineSilenceOutsideEveryClipRemainsUnchanged() {
        let silence = SubtitleSegment(index: 1, start: t(70), end: t(90), text: "", isGap: true, source: SubtitleTimelineRows.silenceSource)
        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: [clip("A", tl: 0, src: 0, frames: 50)],
            updatedClips: [clip("A", tl: 0, src: 0, frames: 30)],
            subtitles: [silence], fps: fps
        )
        #expect(result == [silence])
    }

    @Test func sourceSilencePiecesDoNotMergeAcrossATimelineHole() {
        let previous = [clip("A", tl: 0, src: 0, frames: 100), clip("B", tl: 100, src: 100, frames: 100)]
        let updated = [clip("A", tl: 0, src: 0, frames: 100), clip("B", tl: 150, src: 100, frames: 100)]
        let silence = SubtitleSegment(index: 1, start: t(80), end: t(120), text: "", isGap: true, source: "WhisperKit Progressive Silence")
        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: [silence], fps: fps
        )
        #expect(result.count == 2)
        #expect(result.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) } == [80...100, 150...170])
        #expect(Set(result.map(\.id)).count == 2)
        #expect(result.first?.id == silence.id)
    }

    @Test func rippleShiftMovesSubtitleWithItsSource() {
        // Clip A [0,100)/src[0,100), clip B [100,200)/src[100,200); subtitle at
        // sequence [110,120) lives in clip B (source [110,120)). Trimming clip A
        // to 70 frames ripples B left to [70,170); the subtitle must follow its
        // source to sequence [80,90).
        let previous = [clip("A", tl: 0, src: 0, frames: 100), clip("B", tl: 100, src: 100, frames: 100)]
        let updated = [clip("A", tl: 0, src: 0, frames: 70), clip("B", tl: 70, src: 100, frames: 100)]
        let subtitles = [SubtitleSegment(index: 1, start: t(110), end: t(120), text: "cap")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 1)
        #expect(abs(result[0].start - t(80)) < 0.001)
        #expect(abs(result[0].end - t(90)) < 0.001)
        #expect(result[0].text == "cap")
        #expect(result[0].id == subtitles[0].id) // one-clip case preserves id
    }

    @Test func subtitleTrimmedOutOfEveryClipIsDropped() {
        let previous = [clip("A", tl: 0, src: 0, frames: 100)]
        let updated = [clip("A", tl: 0, src: 0, frames: 50)] // source shortened to [0,50)
        let subtitles = [SubtitleSegment(index: 1, start: t(80), end: t(90), text: "gone")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.isEmpty)
    }

    @Test func subtitleSpanningACutSplitsIntoTwo() {
        // One clip split at source 50 into two contiguous same-source clips; a
        // subtitle over source [40,60) becomes one segment per clip.
        let previous = [clip("A", tl: 0, src: 0, frames: 100)]
        let updated = [clip("A1", tl: 0, src: 0, frames: 50), clip("A2", tl: 50, src: 50, frames: 50)]
        let subtitles = [SubtitleSegment(index: 1, start: t(40), end: t(60), text: "split")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 2)
        #expect(abs(result[0].start - t(40)) < 0.001)
        #expect(abs(result[0].end - t(50)) < 0.001)
        #expect(abs(result[1].start - t(50)) < 0.001)
        #expect(abs(result[1].end - t(60)) < 0.001)
        #expect(result[0].id != result[1].id) // split → distinct ids
        #expect(result[0].index == 1 && result[1].index == 2) // renumbered
    }

    @Test func clipEditWithoutWordEvidencePreservesOneOriginalSentence() {
        let sourceID = UUID()
        let firstID = UUID()
        let secondID = UUID()
        let pieces = [
            SubtitleSegment(
                id: firstID,
                index: 1,
                start: t(0),
                end: t(30),
                text: "hello world"
            ),
            SubtitleSegment(
                id: secondID,
                index: 2,
                start: t(30),
                end: t(60),
                text: "hello world"
            )
        ]

        let result = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
            subtitles: pieces,
            sourceSubtitleIDBySegmentID: [
                firstID: sourceID,
                secondID: sourceID
            ],
            fps: fps
        )

        #expect(result.isSafeToCommit)
        #expect(result.subtitles.count == 1)
        #expect(result.subtitles[0].text == "hello world")
        #expect(result.subtitles[0].id == firstID)
        #expect(abs(result.subtitles[0].start - t(0)) < 0.001)
        #expect(abs(result.subtitles[0].end - t(60)) < 0.001)
        #expect(result.metrics.mergedUncertainPieceCount == 1)
        #expect(result.metrics.missingWordTimingSourceCount == 1)
    }

    @Test func clipEditUsesTrustedWordsWithoutDuplicatingSentence() {
        let sourceID = UUID()
        let firstID = UUID()
        let secondID = UUID()
        let pieces = [
            SubtitleSegment(
                id: firstID,
                index: 1,
                start: t(0),
                end: t(30),
                text: "hello world"
            ),
            SubtitleSegment(
                id: secondID,
                index: 2,
                start: t(30),
                end: t(60),
                text: "hello world"
            )
        ]
        let words = [
            SubtitleWordTiming(
                text: "hello",
                provenanceStrategyID: "dtw",
                start: t(0),
                end: t(15),
                probability: 0.95
            ),
            SubtitleWordTiming(
                text: " world",
                provenanceStrategyID: "dtw",
                start: t(15),
                end: t(60),
                probability: 0.95
            )
        ]

        let result = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
            subtitles: pieces,
            sourceSubtitleIDBySegmentID: [
                firstID: sourceID,
                secondID: sourceID
            ],
            wordTimingsBySourceSubtitleID: [sourceID: words],
            vadSpeechRanges: [WaveformSpeechRange(start: t(0), end: t(60))],
            fps: fps
        )

        #expect(result.isSafeToCommit)
        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.text) == ["hello", "world"])
        #expect(result.metrics.acceptedWordSplitCount == 1)
        #expect(result.metrics.mergedUncertainPieceCount == 0)
        #expect(result.metrics.vadObservedBoundaryCount == 1)
    }

    @Test func clipEditRejectsLowConfidenceWordEvidence() {
        let sourceID = UUID()
        let firstID = UUID()
        let secondID = UUID()
        let pieces = [
            SubtitleSegment(id: firstID, index: 1, start: t(0), end: t(30), text: "hello world"),
            SubtitleSegment(id: secondID, index: 2, start: t(30), end: t(60), text: "hello world")
        ]
        let result = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
            subtitles: pieces,
            sourceSubtitleIDBySegmentID: [firstID: sourceID, secondID: sourceID],
            wordTimingsBySourceSubtitleID: [sourceID: [
                SubtitleWordTiming(
                    text: "hello world",
                    provenanceStrategyID: "dtw",
                    start: t(0),
                    end: t(60),
                    probability: 0.2
                )
            ]],
            fps: fps
        )

        #expect(result.subtitles.count == 1)
        #expect(result.subtitles[0].text == "hello world")
        #expect(result.metrics.rejectedWordTimingSourceCount == 1)
    }

    @Test func clipEditPreservesRealRepeatWithDistinctSourceIDs() {
        let firstID = UUID()
        let secondID = UUID()
        let pieces = [
            SubtitleSegment(id: firstID, index: 1, start: t(0), end: t(30), text: "yes"),
            SubtitleSegment(id: secondID, index: 2, start: t(30), end: t(60), text: "yes")
        ]

        let result = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
            subtitles: pieces,
            sourceSubtitleIDBySegmentID: [firstID: firstID, secondID: secondID],
            fps: fps
        )

        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.text) == ["yes", "yes"])
        #expect(result.metrics.mergedUncertainPieceCount == 0)
    }

    @Test func clipEditRejectsNonContiguousSourcePiecesForReview() {
        let sourceID = UUID()
        let firstID = UUID()
        let gapID = UUID()
        let secondID = UUID()
        let pieces = [
            SubtitleSegment(id: firstID, index: 1, start: t(0), end: t(30), text: "sentence"),
            SubtitleSegment(id: gapID, index: 2, start: t(30), end: t(40), text: "other"),
            SubtitleSegment(id: secondID, index: 3, start: t(40), end: t(60), text: "sentence")
        ]

        let result = NLESubtitleTrimSync.reconcileClipEditSubtitlePieces(
            subtitles: pieces,
            sourceSubtitleIDBySegmentID: [
                firstID: sourceID,
                secondID: sourceID
            ],
            fps: fps
        )

        #expect(!result.isSafeToCommit)
        #expect(result.subtitles == pieces)
        #expect(result.metrics.unsafeNonContiguousSourceCount == 1)
        #expect(result.metrics.requiresReview)
    }

    @Test func clipReorderCarriesPrecomputedWordFragmentsAcrossReorder() throws {
        let previous = [
            clip("A1", tl: 0, src: 0, frames: 30),
            clip("A2", tl: 30, src: 30, frames: 30)
        ]
        let subtitle = SubtitleSegment(
            index: 1,
            start: t(0),
            end: t(60),
            text: "first second"
        )
        let analysis = try #require(speechAnalysis(
            for: subtitle,
            words: [
                SubtitleWordTiming(
                    text: "first",
                    provenanceStrategyID: "test_word_boundary",
                    start: t(0),
                    end: t(30),
                    probability: 0.95
                ),
                SubtitleWordTiming(
                    text: " second",
                    provenanceStrategyID: "test_word_boundary",
                    start: t(30),
                    end: t(60),
                    probability: 0.95
                )
            ]
        ))

        let plan = try #require(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: previous,
            subtitles: [subtitle],
            fps: fps,
            speechTimelineAnalysis: analysis,
            vadSpeechRanges: [WaveformSpeechRange(start: t(0), end: t(60))]
        ))
        let reordered = [
            clip("A2", tl: 0, src: 30, frames: 30),
            clip("A1", tl: 30, src: 0, frames: 30)
        ]
        let result = try #require(plan.recomputedPreview(updatedClips: reordered))

        #expect(result.subtitles.map(\.text) == ["second", "first"])
        let direct = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: reordered, subtitles: [subtitle], fps: fps,
            speechTimelineAnalysis: analysis, vadSpeechRanges: [WaveformSpeechRange(start: t(0), end: t(60))]
        )
        #expect(direct.map(\.text) == result.subtitles.map(\.text))
        #expect(direct.map(\.start) == result.subtitles.map(\.start))
        #expect(direct.map(\.end) == result.subtitles.map(\.end))
        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.text).joined(separator: " ") == "second first")
        #expect(Set(result.sourceSubtitleIDBySegmentID.keys) == Set(result.subtitles.map(\.id)))
        #expect(Set(result.sourceSubtitleIDBySegmentID.values) == [subtitle.id])
        let repeated = try #require(plan.recomputedPreview(updatedClips: reordered))
        #expect(repeated.subtitles.map(\.id) == result.subtitles.map(\.id))
        #expect(repeated.sourceSubtitleIDBySegmentID == result.sourceSubtitleIDBySegmentID)
    }

    @Test func adapterPreviewUsesStableWordFragmentsAfterReorder() throws {
        let clips = [
            clip("A1", tl: 0, src: 0, frames: 30),
            clip("A2", tl: 30, src: 30, frames: 30)
        ]
        let subtitle = SubtitleSegment(
            index: 1,
            start: t(0),
            end: t(60),
            text: "first second"
        )
        let analysis = try #require(speechAnalysis(
            for: subtitle,
            words: [
                SubtitleWordTiming(
                    text: "first",
                    provenanceStrategyID: "test_word_boundary",
                    start: t(0),
                    end: t(30),
                    probability: 0.95
                ),
                SubtitleWordTiming(
                    text: " second",
                    provenanceStrategyID: "test_word_boundary",
                    start: t(30),
                    end: t(60),
                    probability: 0.95
                )
            ]
        ))
        var snapshot = try #require(NLEClipEditSessionEngineAdapter.begin(
            clips: clips,
            subtitles: [subtitle],
            transitions: [],
            selectedClipID: "A1",
            timelineFPS: fps,
            speechTimelineAnalysis: analysis,
            vadSpeechRanges: [WaveformSpeechRange(start: t(0), end: t(60))]
        ))
        #expect(snapshot.move(clipID: "A1", to: 1) == true)
        let preview = try #require(snapshot.previewPlan())

        #expect(preview.subtitles.map(\.text) == ["second", "first"])
        #expect(preview.subtitles.map(\.text).joined(separator: " ") == "second first")
        #expect(Set(preview.sourceSubtitleIDBySegmentID.keys) == Set(preview.subtitles.map(\.id)))
        #expect(Set(preview.sourceSubtitleIDBySegmentID.values) == [subtitle.id])
    }

    @Test func preparedClipReorderRejectsDuplicateSourceSubtitleIDs() {
        let subtitle = SubtitleSegment(index: 1, start: t(0), end: t(20), text: "same ID")
        #expect(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: [clip("A", tl: 0, src: 0, frames: 60)],
            subtitles: [subtitle, subtitle], fps: fps) == nil)
    }

    @Test func uncertainMergedPreviewRetainsOnlyVisibleSourceMappings() throws {
        let clips = [clip("A", tl: 0, src: 0, frames: 30), clip("B", tl: 30, src: 30, frames: 30)]
        let subtitle = SubtitleSegment(index: 1, start: t(0), end: t(60), text: "unaligned sentence")
        let plan = try #require(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: clips, subtitles: [subtitle], fps: fps))
        let result = try #require(plan.recomputedPreview(updatedClips: clips))
        #expect(result.subtitles.count == 1)
        #expect(result.subtitles.first?.text == subtitle.text)
        #expect(result.subtitleReconciliationMetrics.requiresReview)
        #expect(result.sourceSubtitleIDBySegmentID == [result.subtitles[0].id: subtitle.id])
    }

    @Test func identicalTextWithDistinctSourcesKeepsDistinctPreviewOwnership() throws {
        let clips = [clip("A", tl: 0, src: 0, frames: 30), clip("B", tl: 30, src: 30, frames: 30)]
        let subtitles = [SubtitleSegment(index: 1, start: t(0), end: t(30), text: "repeat"),
                         SubtitleSegment(index: 2, start: t(30), end: t(60), text: "repeat")]
        let plan = try #require(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: clips, subtitles: subtitles, fps: fps))
        let result = try #require(plan.recomputedPreview(updatedClips: [
            clip("B", tl: 0, src: 30, frames: 30), clip("A", tl: 30, src: 0, frames: 30)]))
        #expect(result.subtitles.map(\.id) == subtitles.reversed().map(\.id))
        #expect(result.sourceSubtitleIDBySegmentID == Dictionary(uniqueKeysWithValues: subtitles.map { ($0.id, $0.id) }))
    }

    @Test func adapterStageDeleteRejectDoesNotMutateRevision() throws {
        let clips = [
            clip("A", tl: 0, src: 0, frames: 60),
            clip("B", tl: 90, src: 60, frames: 60),
            clip("C", tl: 180, src: 120, frames: 60)
        ]
        let subtitle = SubtitleSegment(index: 1, start: t(0), end: t(240), text: "sentence")
        let gapSubtitle = SubtitleSegment(index: 2, start: t(70), end: t(80), text: "gap")
        var snapshot = try #require(NLEClipEditSessionEngineAdapter.begin(
            clips: clips,
            subtitles: [subtitle, gapSubtitle],
            transitions: [],
            selectedClipID: "B",
            timelineFPS: fps
        ))
        let originalRevision = snapshot.revision

        #expect(snapshot.stageDeleteSelected() == nil)
        #expect(snapshot.revision == originalRevision)
    }

    @Test func reorderKeepsOneCaptionAcrossExistingCutAndRestoresItsID() throws {
        let previous = [
            clip("A", tl: 0, src: 0, frames: 60),
            clip("B", tl: 60, src: 60, frames: 60),
            clip("C", tl: 120, src: 120, frames: 30)
        ]
        let moved = [
            clip("C", tl: 0, src: 120, frames: 30),
            clip("A", tl: 30, src: 0, frames: 60),
            clip("B", tl: 90, src: 60, frames: 60)
        ]
        // The last five frames belong to B. The next, identical line is a real repeat.
        let crossing = SubtitleSegment(index: 1, start: t(20), end: t(65), text: "again", speaker: "a")
        let repeated = SubtitleSegment(index: 2, start: t(65), end: t(88), text: "again", speaker: "a")
        let rows = [crossing, repeated]
        let direct = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: moved, subtitles: rows, fps: fps
        )
        let plan = try #require(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: previous, subtitles: rows, fps: fps
        ))
        let preview = try #require(plan.recomputedSubtitlesForValidatedClipReorder(updatedClips: moved))
        #expect(direct == preview)
        #expect(direct.map(\.id) == rows.map(\.id))
        #expect(direct.map(\.start) == [t(50), t(95)])
        #expect(direct.map(\.end) == [t(95), t(118)])
        #expect(SRTFormatter.outputCues(direct).count == 2)
        let restored = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: moved, updatedClips: previous, subtitles: direct, fps: fps
        )
        #expect(restored == rows)
        #expect(SRTFormatter.format(restored) == SRTFormatter.format(rows))
    }

    @Test func reorderSeparatesMovedPiecesWithoutSplittingUnrelatedCaption() {
        let previous = [
            clip("A", tl: 0, src: 0, frames: 30), clip("B", tl: 30, src: 30, frames: 30),
            clip("C", tl: 60, src: 60, frames: 30), clip("D", tl: 90, src: 90, frames: 30)
        ]
        let moved = [
            clip("B", tl: 0, src: 30, frames: 30), clip("A", tl: 30, src: 0, frames: 30),
            previous[2], previous[3]
        ]
        let rows = [
            SubtitleSegment(index: 1, start: t(20), end: t(40), text: "separate"),
            SubtitleSegment(index: 2, start: t(70), end: t(95), text: "keep together")
        ]
        let direct = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: moved, subtitles: rows, fps: fps
        )
        #expect(direct.map(\.start) == [t(0), t(50), t(70)])
        #expect(direct.map(\.end) == [t(10), t(60), t(95)])
        #expect(direct.last?.id == rows.last?.id)
        #expect(Set(direct.map(\.id)).count == 3)
        #expect(NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: previous, subtitles: rows, fps: fps
        ) == rows)
    }

    @Test func clipReorderCarriesSubtitlesWithTheirClips() {
        // Swapping A and B (a clip move) must carry each subtitle to its clip's
        // new timeline position via the same source-frame anchoring as a trim.
        let previous = [clip("A", tl: 0, src: 0, frames: 60), clip("B", tl: 60, src: 100, frames: 60)]
        let updated = [clip("B", tl: 0, src: 100, frames: 60), clip("A", tl: 60, src: 0, frames: 60)]
        let subtitles = [
            SubtitleSegment(index: 1, start: t(10), end: t(20), text: "in A"),
            SubtitleSegment(index: 2, start: t(70), end: t(80), text: "in B")
        ]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.map(\.text) == ["in B", "in A"])
        #expect(result.map(\.index) == [1, 2])
        #expect(abs(result[0].start - t(10)) < 0.001)
        #expect(abs(result[0].end - t(20)) < 0.001)
        #expect(abs(result[1].start - t(70)) < 0.001)
        #expect(abs(result[1].end - t(80)) < 0.001)
        #expect(result[0].id == subtitles[1].id) // ids preserved across the move
        #expect(result[1].id == subtitles[0].id)
    }

    @Test func clipReorderSplitsSubtitleCrossingDifferentSourceBoundary() {
        let previous = [
            clip("A", tl: 0, src: 0, frames: 60, displayName: "fileA", instance: "a"),
            clip("B", tl: 60, src: 0, frames: 60, displayName: "fileB", instance: "b")
        ]
        let updated = [
            clip("B", tl: 0, src: 0, frames: 60, displayName: "fileB", instance: "b"),
            clip("A", tl: 60, src: 0, frames: 60, displayName: "fileA", instance: "a")
        ]
        let subtitle = SubtitleSegment(
            index: 1,
            start: t(50),
            end: t(70),
            text: "crosses A and B"
        )

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous,
            updatedClips: updated,
            subtitles: [subtitle],
            fps: fps
        )

        #expect(result.count == 2)
        #expect(result.map(\.text) == ["crosses A and B", "crosses A and B"])
        #expect(abs(result[0].start - t(0)) < 0.001)
        #expect(abs(result[0].end - t(10)) < 0.001)
        #expect(abs(result[1].start - t(110)) < 0.001)
        #expect(abs(result[1].end - t(120)) < 0.001)
        #expect(result[0].id != subtitle.id)
        #expect(result[1].id != subtitle.id)
        #expect(result[0].id != result[1].id)
    }

    @Test func subtitleNotOwnedByAnyClipPassesThroughUnchanged() {
        // Subtitle sits past clip A's timeline end (a gap) → untouched by A's trim.
        let previous = [clip("A", tl: 0, src: 0, frames: 50)]
        let updated = [clip("A", tl: 0, src: 0, frames: 60)]
        let subtitles = [SubtitleSegment(index: 1, start: t(80), end: t(90), text: "gap")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 1)
        #expect(abs(result[0].start - t(80)) < 0.001)
        #expect(abs(result[0].end - t(90)) < 0.001)
        #expect(result[0].id == subtitles[0].id)
    }

    @Test func outOfOrderRowsFallBackAfterTheMonotonicCursorAdvances() {
        let clips = [
            clip("A", tl: 0, src: 0, frames: 100, sourceMediaFrameCount: 300),
            clip("B", tl: 100, src: 100, frames: 100, sourceMediaFrameCount: 300),
            clip("C", tl: 200, src: 200, frames: 100, sourceMediaFrameCount: 300)
        ]
        let subtitles = [
            SubtitleSegment(index: 1, start: t(220), end: t(230), text: "C"),
            SubtitleSegment(index: 2, start: t(20), end: t(30), text: "A"),
            SubtitleSegment(index: 3, start: t(120), end: t(130), text: "B")
        ]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: clips,
            updatedClips: clips,
            subtitles: subtitles,
            fps: fps
        )

        #expect(result.map(\.text) == ["A", "B", "C"])
        #expect(result.map(\.index) == [1, 2, 3])
        #expect(result.map(\.id) == [subtitles[1].id, subtitles[2].id, subtitles[0].id])
    }

    // KPD-154 #5 (a): the SAME file added twice as two independent clips must NOT
    // cross-place. Both clips share every source-identity field (same file from
    // source frame 0), so pre-lineage they'd collide; distinct minted lineages
    // now keep them independent. Clip A (instance-1, src[0,100)) owns a subtitle;
    // trimming A must not duplicate it onto B (instance-2, same source range).
    @Test func sameFileAddedTwiceDoesNotCrossPlaceOnTrim() {
        let previous = [
            clip("A", tl: 0, src: 0, frames: 100, instance: "instance-1"),
            clip("B", tl: 100, src: 0, frames: 100, instance: "instance-2")
        ]
        let updated = [
            clip("A", tl: 0, src: 0, frames: 60, instance: "instance-1"), // A trimmed
            clip("B", tl: 60, src: 0, frames: 100, instance: "instance-2") // B rippled left
        ]
        let subtitles = [SubtitleSegment(index: 1, start: t(10), end: t(20), text: "in A only")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        // Exactly one segment, staying inside trimmed A; nothing duplicated onto
        // B's timeline window (which begins at frame 60 after the ripple).
        #expect(result.count == 1)
        #expect(result[0].text == "in A only")
        #expect(abs(result[0].start - t(10)) < 0.001)
        #expect(abs(result[0].end - t(20)) < 0.001)
        #expect(result.allSatisfy { $0.start < t(60) })
    }

    // KPD-154 #5 (b): split-derived siblings still share (KPD-117 split contract).
    // One instance split at the cut produces two pieces carrying the SAME minted
    // lineage (not merely the same-file fallback), so a subtitle spanning the cut
    // still splits one segment per piece even though their ids differ.
    @Test func splitDerivedSiblingsShareViaPropagatedLineage() {
        let previous = [clip("A", tl: 0, src: 0, frames: 100, instance: "minted-1")]
        let updated = [
            clip("A", tl: 0, src: 0, frames: 50, instance: "minted-1"),
            clip("A_cut_50", tl: 50, src: 50, frames: 50, instance: "minted-1")
        ]
        let subtitles = [SubtitleSegment(index: 1, start: t(40), end: t(60), text: "split")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 2)
        #expect(abs(result[0].start - t(40)) < 0.001)
        #expect(abs(result[0].end - t(50)) < 0.001)
        #expect(abs(result[1].start - t(50)) < 0.001)
        #expect(abs(result[1].end - t(60)) < 0.001)
        #expect(result[0].id != result[1].id)
    }

    // KPD-154 #5 (e) / KPD-117 regression: two DIFFERENT files whose source frame
    // numbers collide (both start at 0) must never cross-place. Here the guard is
    // the source-identity mismatch (distinct `displayName`), independent of
    // lineage — the original KPD-117 fix must stay intact.
    @Test func differentFilesNeverCrossPlace() {
        let previous = [
            clip("X", tl: 0, src: 0, frames: 100, displayName: "fileX", instance: "x"),
            clip("Y", tl: 100, src: 0, frames: 100, displayName: "fileY", instance: "y")
        ]
        let updated = [
            clip("X", tl: 0, src: 0, frames: 60, displayName: "fileX", instance: "x"),
            clip("Y", tl: 60, src: 0, frames: 100, displayName: "fileY", instance: "y")
        ]
        let subtitles = [SubtitleSegment(index: 1, start: t(10), end: t(20), text: "in X only")]

        let result = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous, updatedClips: updated, subtitles: subtitles, fps: fps
        )

        #expect(result.count == 1)
        #expect(result[0].text == "in X only")
        #expect(result.allSatisfy { $0.start < t(60) })
    }

    @Test(.tags(.timingSensitive)) func thirtyMinuteThousandSubtitleReorderKeepsEveryCueWithItsClip() throws {
        let clipFrames = 180
        let clipCount = 300
        let mediaFrames = clipFrames * clipCount
        let previous = (0..<clipCount).map { index in
            clip(
                "clip-\(index)",
                tl: index * clipFrames,
                src: index * clipFrames,
                frames: clipFrames,
                instance: "thirty-minute-source",
                sourceMediaFrameCount: mediaFrames
            )
        }
        let sourceOrder = Array(0..<clipCount).reversed()
        let updated = sourceOrder.enumerated().map { timelineIndex, sourceIndex in
            clip(
                "clip-\(sourceIndex)",
                tl: timelineIndex * clipFrames,
                src: sourceIndex * clipFrames,
                frames: clipFrames,
                instance: "thirty-minute-source",
                sourceMediaFrameCount: mediaFrames
            )
        }
        let subtitles = (0..<1_000).map { cueIndex -> SubtitleSegment in
            let sourceClipIndex = cueIndex % clipCount
            let localSlot = cueIndex / clipCount
            let startFrame = sourceClipIndex * clipFrames + 10 + localSlot * 35
            return SubtitleSegment(
                index: cueIndex + 1,
                start: t(startFrame),
                end: t(startFrame + 10),
                text: "\(sourceClipIndex):\(localSlot)"
            )
        }
        .sorted { $0.start < $1.start }

        let reference = NLESubtitleTrimSync.recomputedSubtitles(
            previousClips: previous,
            updatedClips: updated,
            subtitles: subtitles,
            fps: fps
        )
        let previewPlan = try #require(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: previous,
            subtitles: subtitles,
            fps: fps
        ))
        var result: [SubtitleSegment] = []
        var samplesMS: [Double] = []
        for _ in 0..<120 {
            let started = ProcessInfo.processInfo.systemUptime
            result = previewPlan.recomputedSubtitlesForValidatedClipReorder(
                updatedClips: updated
            ) ?? []
            samplesMS.append(
                (ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
        }
        let sortedSamples = samplesMS.sorted()
        let p95Index = min(
            sortedSamples.count - 1,
            max(0, Int(ceil(Double(sortedSamples.count) * 0.95)) - 1)
        )
        print(
            "NLESubtitleTrimSyncTests.thirtyMinuteThousandSubtitleReorderPreviewPlan"
                + " p50_ms=\(sortedSamples[sortedSamples.count / 2])"
                + " p95_ms=\(sortedSamples[p95Index])"
                + " max_ms=\(sortedSamples.last ?? 0)"
        )

        #expect(result == reference)
        #expect(sortedSamples[p95Index] <= 4.167)
        let preview = try #require(previewPlan.recomputedPreviewForValidatedClipReorder(updatedClips: updated))
        #expect(preview.subtitles == reference)
        #expect(preview.sourceSubtitleIDBySegmentID == Dictionary(uniqueKeysWithValues: subtitles.map { ($0.id, $0.id) }))
        let referenceRanges = reference.map { cue in
            let start = FrameClockSync.frame(for: cue.start, fps: fps, mode: .nearest)
            let end = FrameClockSync.frame(for: cue.end, fps: fps, mode: .nearest)
            return start...max(start + 1, end)
        }
        #expect(preview.frameRanges == referenceRanges)
        #expect(preview.subtitleReconciliationMetrics.inputPieceCount == 1_000)
        #expect(preview.subtitleReconciliationMetrics.outputSubtitleCount == 1_000)
        #expect(result.count == 1_000)
        #expect(Set(result.map(\.id)) == Set(subtitles.map(\.id)))
        for segment in result {
            let parts = segment.text.split(separator: ":")
            let sourceClipIndex = Int(parts[0])!
            let localSlot = Int(parts[1])!
            let newTimelineIndex = clipCount - 1 - sourceClipIndex
            let expectedStartFrame = newTimelineIndex * clipFrames + 10 + localSlot * 35
            #expect(abs(segment.start - t(expectedStartFrame)) < 0.001)
            #expect(abs(segment.end - t(expectedStartFrame + 10)) < 0.001)
        }
    }

    @Test func cachedReorderPlanKeepsSplitPieceIdentityStableAcrossPreviews() throws {
        let previous = [
            clip("A", tl: 0, src: 0, frames: 100, sourceMediaFrameCount: 200),
            clip("B", tl: 100, src: 100, frames: 100, sourceMediaFrameCount: 200)
        ]
        let updated = [
            clip("B", tl: 0, src: 100, frames: 100, sourceMediaFrameCount: 200),
            clip("A", tl: 100, src: 0, frames: 100, sourceMediaFrameCount: 200)
        ]
        let source = SubtitleSegment(
            index: 1,
            start: t(90),
            end: t(110),
            text: "left right"
        )
        let analysis = try #require(speechAnalysis(
            for: source,
            words: [
                SubtitleWordTiming(
                    text: "left",
                    provenanceStrategyID: "test_word_boundary",
                    start: t(90),
                    end: t(100),
                    probability: 0.95
                ),
                SubtitleWordTiming(
                    text: " right",
                    provenanceStrategyID: "test_word_boundary",
                    start: t(100),
                    end: t(110),
                    probability: 0.95
                )
            ]
        ))
        let plan = try #require(NLESubtitleTrimSync.ClipReorderPlan(
            previousClips: previous,
            subtitles: [source],
            fps: fps,
            speechTimelineAnalysis: analysis,
            vadSpeechRanges: [WaveformSpeechRange(start: t(90), end: t(110))]
        ))

        let first = try #require(plan.recomputedSubtitles(updatedClips: updated))
        let second = try #require(
            plan.recomputedSubtitlesForValidatedClipReorder(
                updatedClips: updated
            )
        )

        #expect(first == second)
        #expect(first.count == 2)
        #expect(Set(first.map(\.id)).count == 2)
        #expect(!first.contains(where: { $0.id == source.id }))
    }

    @Test func thirtyMinuteThousandSubtitleTrimUsesStableClipIdentity() {
        let clipFrames = 180
        let clipCount = 300
        let trimmedClipIndex = clipCount / 2
        let mediaFrames = clipFrames * clipCount
        let previous = (0..<clipCount).map { index in
            clip(
                "clip-\(index)",
                tl: index * clipFrames,
                src: index * clipFrames,
                frames: clipFrames,
                instance: "thirty-minute-source",
                sourceMediaFrameCount: mediaFrames
            )
        }
        let updated = (0..<clipCount).map { index in
            let timelineStart = index * clipFrames + (index > trimmedClipIndex ? -1 : 0)
            let frameCount = index == trimmedClipIndex ? clipFrames - 1 : clipFrames
            return clip(
                "clip-\(index)",
                tl: timelineStart,
                src: index * clipFrames,
                frames: frameCount,
                instance: "thirty-minute-source",
                sourceMediaFrameCount: mediaFrames
            )
        }
        let subtitles = (0..<1_000).map { cueIndex -> SubtitleSegment in
            let sourceClipIndex = cueIndex % clipCount
            let localSlot = cueIndex / clipCount
            let startFrame = sourceClipIndex * clipFrames + 10 + localSlot * 35
            return SubtitleSegment(
                index: cueIndex + 1,
                start: t(startFrame),
                end: t(startFrame + 10),
                text: "\(sourceClipIndex):\(localSlot)"
            )
        }
        .sorted { $0.start < $1.start }

        var result: [SubtitleSegment] = []
        var samplesMS: [Double] = []
        for _ in 0..<12 {
            let started = ProcessInfo.processInfo.systemUptime
            result = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: previous,
                updatedClips: updated,
                subtitles: subtitles,
                fps: fps
            )
            samplesMS.append(
                (ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
        }
        let sortedSamples = samplesMS.sorted()
        print(
            "NLESubtitleTrimSyncTests.thirtyMinuteThousandSubtitleTrim"
                + " p50_ms=\(sortedSamples[sortedSamples.count / 2])"
                + " p95_ms=\(sortedSamples.last ?? 0)"
        )

        #expect(result.count == subtitles.count)
        #expect(Set(result.map(\.id)) == Set(subtitles.map(\.id)))
        for segment in result {
            let parts = segment.text.split(separator: ":")
            let sourceClipIndex = Int(parts[0])!
            let localSlot = Int(parts[1])!
            let rippleOffset = sourceClipIndex > trimmedClipIndex ? -1 : 0
            let expectedStartFrame =
                sourceClipIndex * clipFrames + 10 + localSlot * 35 + rippleOffset
            #expect(abs(segment.start - t(expectedStartFrame)) < 0.001)
            #expect(abs(segment.end - t(expectedStartFrame + 10)) < 0.001)
        }
    }

    @Test func thirtyMinuteThousandSubtitleCutAndJoinUseSingleTopologyDelta() {
        let clipFrames = 180
        let clipCount = 300
        let editedClipIndex = clipCount / 2
        let mediaFrames = clipFrames * clipCount
        let clips = (0..<clipCount).map { index in
            clip(
                "clip-\(index)",
                tl: index * clipFrames,
                src: index * clipFrames,
                frames: clipFrames,
                instance: "thirty-minute-source",
                sourceMediaFrameCount: mediaFrames
            )
        }
        let subtitles = (0..<1_000).map { cueIndex -> SubtitleSegment in
            let sourceClipIndex = cueIndex % clipCount
            let localSlot = cueIndex / clipCount
            let startFrame = sourceClipIndex * clipFrames + 10 + localSlot * 35
            return SubtitleSegment(
                index: cueIndex + 1,
                start: t(startFrame),
                end: t(startFrame + 10),
                text: "\(sourceClipIndex):\(localSlot)"
            )
        }
        .sorted { $0.start < $1.start }
        let editedClip = clips[editedClipIndex]
        let cutFrame = editedClip.timelineStartFrame + 50

        var cutSubtitles: [SubtitleSegment] = []
        var splitClips: [AISSProjectMappedClip] = []
        var cutSamplesMS: [Double] = []
        for _ in 0..<12 {
            let started = ProcessInfo.processInfo.systemUptime
            guard let split = NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: editedClip.id,
                at: cutFrame,
                in: clips,
                timelineFPS: fps
            ) else {
                Issue.record("30-minute fixture split failed")
                return
            }
            splitClips = split.clips
            cutSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: clips,
                updatedClips: split.clips,
                subtitles: subtitles,
                fps: fps
            )
            cutSamplesMS.append(
                (ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
        }

        var joinedSubtitles: [SubtitleSegment] = []
        var joinSamplesMS: [Double] = []
        for _ in 0..<12 {
            let started = ProcessInfo.processInfo.systemUptime
            guard let rightClipID = splitClips.first(where: {
                $0.timelineStartFrame == cutFrame
                    && $0.sourceInstanceID == editedClip.sourceInstanceID
            })?.id,
                  let joined = NLEMulticlipTimelinePlanner.joiningAdjacentClip(
                    clipID: rightClipID,
                    direction: .previous,
                    in: splitClips,
                    timelineFPS: fps
                  ) else {
                Issue.record("30-minute fixture join failed")
                return
            }
            joinedSubtitles = NLESubtitleTrimSync.recomputedSubtitles(
                previousClips: splitClips,
                updatedClips: joined.clips,
                subtitles: subtitles,
                fps: fps
            )
            joinSamplesMS.append(
                (ProcessInfo.processInfo.systemUptime - started) * 1_000
            )
        }

        let sortedCutSamples = cutSamplesMS.sorted()
        let sortedJoinSamples = joinSamplesMS.sorted()
        print(
            "NLESubtitleTrimSyncTests.thirtyMinuteThousandSubtitleCutAndJoin"
                + " cut_p50_ms=\(sortedCutSamples[sortedCutSamples.count / 2])"
                + " cut_p95_ms=\(sortedCutSamples.last ?? 0)"
                + " join_p50_ms=\(sortedJoinSamples[sortedJoinSamples.count / 2])"
                + " join_p95_ms=\(sortedJoinSamples.last ?? 0)"
        )

        #expect(splitClips.count == clips.count + 1)
        #expect(cutSubtitles.count == subtitles.count + 1)
        #expect(joinedSubtitles.count == subtitles.count + 1)
        let crossingText = "\(editedClipIndex):1"
        #expect(cutSubtitles.filter { $0.text == crossingText }.count == 2)
        #expect(joinedSubtitles.filter { $0.text == crossingText }.count == 2)
    }
}
