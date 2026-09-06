import Foundation
import TaptionCoreEngine
import Testing
@testable import Taption

struct SpeakerDiarizationTests {
    @Test func qualityEvaluatorIgnoresArbitraryClusterIDPermutation() throws {
        let metrics = try #require(
            SpeakerDiarizationQualityEvaluator.evaluate([
                SpeakerDiarizationQualitySample(expectedSpeakerID: "alice", actualSpeakerID: "01"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "alice", actualSpeakerID: "01"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "bob", actualSpeakerID: "00"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "bob", actualSpeakerID: "00")
            ])
        )

        #expect(metrics.permutationInvariantAccuracy == 1)
        #expect(metrics.permutationInvariantCorrectCount == 4)
        #expect(metrics.falseMergeCount == 0)
        #expect(metrics.falseSplitCount == 0)
        #expect(metrics.expectedToActualSpeakerMapping == ["alice": "01", "bob": "00"])
    }

    @Test func qualityEvaluatorReportsMergesSplitsAndUnassignedSamplesSeparately() throws {
        let merged = try #require(
            SpeakerDiarizationQualityEvaluator.evaluate([
                SpeakerDiarizationQualitySample(expectedSpeakerID: "a", actualSpeakerID: "00"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "a", actualSpeakerID: "00"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "b", actualSpeakerID: "00"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "b", actualSpeakerID: "00")
            ])
        )
        #expect(merged.permutationInvariantAccuracy == 0.5)
        #expect(merged.falseMergeCount == 2)
        #expect(merged.falseMergeRate == 0.5)
        #expect(merged.falseSplitCount == 0)

        let split = try #require(
            SpeakerDiarizationQualityEvaluator.evaluate([
                SpeakerDiarizationQualitySample(expectedSpeakerID: "a", actualSpeakerID: "00"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "a", actualSpeakerID: "00"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "a", actualSpeakerID: "01"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "a", actualSpeakerID: "01"),
                SpeakerDiarizationQualitySample(expectedSpeakerID: "b", actualSpeakerID: nil)
            ])
        )
        #expect(split.permutationInvariantAccuracy == 0.4)
        #expect(split.unassignedSampleCount == 1)
        #expect(split.falseMergeCount == 0)
        #expect(split.falseSplitCount == 2)
        #expect(split.falseSplitRate == 0.5)
    }

    @Test func qualitySamplesUseExactSubtitleIDsAndLineAssignments() throws {
        let firstID = UUID()
        let secondID = UUID()
        let expected = [
            SubtitleSegment(
                id: firstID,
                index: 1,
                start: 0,
                end: 2,
                text: "A line\nB line",
                speakerLineAssignments: ["00", "01"]
            ),
            SubtitleSegment(
                id: secondID,
                index: 2,
                start: 2,
                end: 4,
                text: "A again",
                speaker: "00"
            )
        ]
        let actual = [
            SubtitleSegment(
                id: firstID,
                index: 1,
                start: 0,
                end: 2,
                text: "A line\nB line",
                speaker: "01"
            ),
            SubtitleSegment(
                id: secondID,
                index: 2,
                start: 2,
                end: 4,
                text: "A again",
                speaker: "00"
            )
        ]

        let samples = SpeakerDiarizationQualityEvaluator.samples(
            expectedSubtitles: expected,
            actualSubtitles: actual
        )
        #expect(samples.count == 3)
        #expect(samples.map(\.expectedSpeakerID) == ["00", "01", "00"])
        #expect(samples.map(\.actualSpeakerID) == ["01", "01", "00"])
        #expect(
            SpeakerDiarizationQualityEvaluator.evaluate(samples)?
                .permutationInvariantAccuracy == (2.0 / 3.0)
        )
    }

    @Test func canonicalSubtitleTruthAllowsOnlySpeakerAssignmentChanges() {
        let original = [
            SubtitleSegment(
                id: UUID(),
                index: 1,
                start: 0.5,
                end: 2.25,
                text: "First line",
                speaker: "00",
                source: "fixture"
            ),
            SubtitleSegment(
                id: UUID(),
                index: 2,
                start: 2.5,
                end: 4.0,
                text: "Second line",
                speaker: "01",
                source: "fixture"
            )
        ]
        let reassigned = [
            original[0].updatingSpeaker("01"),
            original[1].updatingSpeaker("00")
        ]

        #expect(
            SpeakerDiarizationQualityEvaluator.canonicalSubtitleTruthIsPreserved(
                expectedSubtitles: original,
                actualSubtitles: reassigned
            )
        )
    }

    @Test func canonicalSubtitleTruthRejectsDroppedRetimedReorderedOrRewrittenRows() {
        let first = SubtitleSegment(
            id: UUID(),
            index: 1,
            start: 0,
            end: 2,
            text: "First",
            source: "fixture"
        )
        let second = SubtitleSegment(
            id: UUID(),
            index: 2,
            start: 2,
            end: 4,
            text: "Second",
            source: "fixture"
        )
        let expected = [first, second]
        let retimed = SubtitleSegment(
            id: first.id,
            index: first.index,
            start: 0.25,
            end: first.end,
            text: first.text,
            source: first.source
        )
        let rewritten = first.updatingText("Changed")

        for actual in [
            [first],
            [second, first],
            [retimed, second],
            [rewritten, second]
        ] {
            #expect(
                !SpeakerDiarizationQualityEvaluator.canonicalSubtitleTruthIsPreserved(
                    expectedSubtitles: expected,
                    actualSubtitles: actual
                )
            )
        }
    }

    @Test func videoAnalysisPopupIncludesSpeakerRecognitionTab() {
        #expect(WaveformVADRunPopupView.Tab.allCases.contains(.speaker))
    }

    @Test func deterministicClusterSeparatesTwoAcousticGroups() {
        let vectors = [
            [1.0, 0.0, 0.1],
            [0.9, 0.1, 0.0],
            [1.1, -0.1, 0.1],
            [-1.0, 0.0, -0.1],
            [-0.9, -0.1, 0.0],
            [-1.1, 0.1, -0.1]
        ]

        let result = OnDeviceSpeakerDiarizer.clusterForTesting(
            vectors: vectors,
            maximumSpeakers: 2
        )

        #expect(result.labels == [0, 0, 0, 1, 1, 1])
        #expect(result.score >= OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore)
    }

    // MARK: - Best-effort separation policy (field session ED02E684)
    //
    // Device evidence, 2026-08-04, 1,692 s of two similar voices:
    //   analysis_window_count 3384, speech_window_count 3358
    //   cluster_score_k2 0.10841027248407406
    //   cluster_score_k3 0.09348806635317305
    //   cluster_score_k4 0.09688316671264703
    //   cluster_score_gate 0.18  -> speaker_diarization_indeterminate
    // Every k missed the gate, so the run assigned NOTHING. These fixtures pin
    // the replacement rule: the winning k is applied as provisional labels.

    private static let fieldScoreK2 = 0.10841027248407406
    private static let fieldScoreK3 = 0.09348806635317305
    private static let fieldScoreK4 = 0.09688316671264703

    @Test func fieldSessionScoresSelectK2AndBecomeProvisional() {
        let scoreByCount = [2: Self.fieldScoreK2, 3: Self.fieldScoreK3, 4: Self.fieldScoreK4]
        let winner = try? #require(scoreByCount.max { $0.value < $1.value })
        #expect(winner?.key == 2)
        #expect(winner?.value == Self.fieldScoreK2)
        #expect(Self.fieldScoreK2 < SpeakerDiarizationSeparationPolicy.confidentClusterScore)
        #expect(Self.fieldScoreK2 >= SpeakerDiarizationSeparationPolicy.provisionalClusterScoreFloor)

        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: Self.fieldScoreK2,
                clusterCount: 2,
                minorityWindowShare: 0.42
            ) == .provisional
        )
    }

    /// The floor, not the gate, is what rejects garbage now.
    @Test func scoreBelowTheHardFloorStaysIndeterminate() {
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: 0.029,
                clusterCount: 2,
                minorityWindowShare: 0.5
            ) == .indeterminate
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: 0,
                clusterCount: 2,
                minorityWindowShare: 0.5
            ) == .indeterminate
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: .nan,
                clusterCount: 2,
                minorityWindowShare: 0.5
            ) == .indeterminate
        )
    }

    /// One voice plus a handful of outlier windows must not become a second
    /// speaker just because the score cleared the floor.
    @Test func degenerateLopsidedSplitStaysIndeterminate() {
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: Self.fieldScoreK2,
                clusterCount: 2,
                minorityWindowShare: 0.01
            ) == .indeterminate
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: Self.fieldScoreK2,
                clusterCount: 1,
                minorityWindowShare: 0.5
            ) == .indeterminate
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: Self.fieldScoreK2,
                clusterCount: 2,
                minorityWindowShare: 0
            ) == .indeterminate
        )
    }

    /// The confident band keeps its 2026-07-25 behavior exactly: the new
    /// balance rule applies only to the provisional band.
    @Test func confidentBandIsUnchangedByTheProvisionalRules() {
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: SpeakerDiarizationSeparationPolicy.confidentClusterScore,
                clusterCount: 2,
                minorityWindowShare: 0.5
            ) == .confident
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.confidence(
                clusterScore: 0.42,
                clusterCount: 3,
                minorityWindowShare: 0.001
            ) == .confident
        )
        #expect(OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore == 0.18)
        #expect(SpeakerDiarizationSeparationPolicy.provisionalClusterScoreFloor == 0.03)
    }

    @Test func minorityWindowShareUsesTheSmallestCluster() {
        #expect(
            SpeakerDiarizationSeparationPolicy.minorityWindowShare(
                labels: [0, 0, 0, 1]
            ) == 0.25
        )
        #expect(
            SpeakerDiarizationSeparationPolicy.minorityWindowShare(
                labels: [0, 0, 1, 1, 2, 2, 2, 2]
            ) == 0.25
        )
        // A single cluster has no minority at all.
        #expect(SpeakerDiarizationSeparationPolicy.minorityWindowShare(labels: [0, 0, 0]) == 0)
        #expect(SpeakerDiarizationSeparationPolicy.minorityWindowShare(labels: []) == 0)
    }

    /// A provisional result is committed to the subtitles but never taught to
    /// 화자학습, and it must report itself as provisional to the UI.
    @Test func provisionalResultIsAppliedButNotLearned() {
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "Line")
        let provisional = SpeakerDiarizationAnalysisResult(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: segment.id, speakerID: "00")
            ],
            speakerCount: 2,
            clusterScore: Self.fieldScoreK2,
            analyzedSegmentCount: 1,
            learnedObservations: [
                "00": SpeakerVoiceObservation(centroid: [1, 0, 0], windowCount: 40)
            ],
            clusterScoreByCount: [2: Self.fieldScoreK2, 3: Self.fieldScoreK3],
            analyzedWindowCount: 3_384,
            separationConfidence: .provisional,
            selectedClusterCount: 2,
            minorityWindowShare: 0.42
        )

        #expect(provisional.acceptedSpeakerSeparation)
        #expect(provisional.isProvisionalSpeakerSeparation)
        #expect(SpeakerDiarizationResultCommitPolicy.shouldApply(provisional))
        #expect(!SpeakerDiarizationResultCommitPolicy.shouldPersistLearnedVoices(provisional))

        let confident = SpeakerDiarizationAnalysisResult(
            assignments: provisional.assignments,
            speakerCount: 2,
            clusterScore: 0.31,
            analyzedSegmentCount: 1,
            learnedObservations: provisional.learnedObservations,
            separationConfidence: .confident,
            selectedClusterCount: 2,
            minorityWindowShare: 0.42
        )
        #expect(!confident.isProvisionalSpeakerSeparation)
        #expect(SpeakerDiarizationResultCommitPolicy.shouldPersistLearnedVoices(confident))

        let indeterminate = SpeakerDiarizationAnalysisResult(
            assignments: [],
            speakerCount: 1,
            clusterScore: 0.01,
            analyzedSegmentCount: 1,
            separationConfidence: .indeterminate
        )
        #expect(!indeterminate.acceptedSpeakerSeparation)
        #expect(!SpeakerDiarizationResultCommitPolicy.shouldApply(indeterminate))
    }

    /// Both outcomes have to reach the owner. The provisional line names the
    /// reduced confidence, and the indeterminate line is classified as a
    /// failure so the status log keeps it twice as long instead of expiring it
    /// during a 28-minute analysis.
    @Test func bothOutcomesAreUserVisibleAndDistinct() {
        let provisional = SpeakerDiarizationOutcomePresentation.statusMessage(
            for: SpeakerDiarizationAnalysisResult(
                assignments: [],
                speakerCount: 2,
                clusterScore: Self.fieldScoreK2,
                analyzedSegmentCount: 0,
                separationConfidence: .provisional,
                selectedClusterCount: 2,
                minorityWindowShare: 0.42
            )
        )
        let completed = SpeakerDiarizationOutcomePresentation.statusMessage(
            for: SpeakerDiarizationAnalysisResult(
                assignments: [],
                speakerCount: 2,
                clusterScore: 0.31,
                analyzedSegmentCount: 0,
                separationConfidence: .confident,
                selectedClusterCount: 2,
                minorityWindowShare: 0.42
            )
        )

        #expect(provisional != completed)
        #expect(provisional == AppUIStrings.speakerRecognitionProvisionalMessage(speakerCount: 2))
        #expect(provisional.lowercased().contains("low confidence"))
        #expect(completed == AppUIStrings.speakerRecognitionCompletedMessage(speakerCount: 2))
        #expect(BottomMenuStatusPresentation.shouldEnqueue(provisional))
        #expect(BottomMenuStatusPresentation.shouldEnqueue(
            AppUIStrings.speakerRecognitionIndeterminateMessage
        ))
        #expect(
            BottomMenuStatusPresentation.severity(
                for: AppUIStrings.speakerRecognitionIndeterminateMessage
            ) == .failure
        )
    }

    @Test func acousticFrameFeatureIsFiniteAndEnergyIndependent() throws {
        let quiet = sineWave(sampleCount: 1_280, amplitude: 2_000, cycles: 20)
        let loud = sineWave(sampleCount: 1_280, amplitude: 12_000, cycles: 20)
        let quietFeature = try #require(OnDeviceSpeakerDiarizer.frameFeatureVector(quiet[...]))
        let loudFeature = try #require(OnDeviceSpeakerDiarizer.frameFeatureVector(loud[...]))

        #expect(quietFeature.count == loudFeature.count)
        let quietIsFinite = quietFeature.allSatisfy { $0.isFinite }
        let loudIsFinite = loudFeature.allSatisfy { $0.isFinite }
        #expect(quietIsFinite)
        #expect(loudIsFinite)
        // Only the explicit log-energy dimension should materially change when
        // the same voice shape gets louder.
        let shapeDelta = zip(quietFeature.dropFirst(), loudFeature.dropFirst())
            .map { abs($0 - $1) }
            .max() ?? 0
        #expect(shapeDelta < 0.02)
    }

    @Test func subtitleUsesSpeakerWithLargestAccumulatedWindowOverlap() {
        let label = OnDeviceSpeakerDiarizer.speakerLabel(
            start: 0.8,
            end: 3.8,
            labeledWindows: [
                (start: 0.0, end: 1.0, label: 0),
                (start: 0.8, end: 2.3, label: 1),
                (start: 1.3, end: 2.8, label: 1),
                (start: 2.8, end: 4.3, label: 0)
            ]
        )

        #expect(label == 1)
    }

    @Test func existingSpeakerAssignmentsAnchorClusterNumbers() {
        let speakerThree = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1.4,
            text: "Known voice",
            speaker: "02"
        )
        let speakerOne = SubtitleSegment(
            index: 2,
            start: 2,
            end: 3.4,
            text: "Another known voice",
            speaker: "00"
        )

        let mapping = OnDeviceSpeakerDiarizer.anchoredSpeakerIDMapping(
            labeledWindows: [
                (start: 0, end: 1.5, label: 0),
                (start: 2, end: 3.5, label: 1),
                (start: 4, end: 5.5, label: 2)
            ],
            subtitles: [speakerThree, speakerOne]
        )

        #expect(mapping[0] == 2)
        #expect(mapping[1] == 0)
        #expect(mapping[2] == 1)
    }

    /// Owner decision (2026-07-25): this pair used to become one merged two-line
    /// caption, which stretched the kept row's end and deleted a row. The new
    /// contract keeps both rows and both time ranges untouched.
    @Test func adjacentDifferentSpeakersStayTwoRowsWithUntouchedTiming() {
        let first = SubtitleSegment(
            index: 10,
            start: 0,
            end: 0.9,
            text: "Would you like it iced?"
        )
        let second = SubtitleSegment(
            index: 20,
            start: 1.0,
            end: 1.3,
            text: "Yes, please."
        )

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "01")
            ],
            to: [first, second]
        )

        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.id) == [first.id, second.id])
        #expect(result.subtitles.map(\.index) == [10, 20])
        #expect(result.subtitles.map(\.start) == [0, 1.0])
        #expect(result.subtitles.map(\.end) == [0.9, 1.3])
        #expect(result.subtitles.map(\.text) == ["Would you like it iced?", "Yes, please."])
        #expect(result.subtitles.map(\.speaker) == ["00", "01"])
        #expect(result.twoLineDialogueCount == 0)
    }

    @Test func sameSpeakerRowsKeepTheirTimingAndCount() {
        let first = SubtitleSegment(index: 1, start: 0, end: 0.9, text: "One")
        let second = SubtitleSegment(index: 2, start: 1.0, end: 1.3, text: "Two")

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "00")
            ],
            to: [first, second]
        )

        #expect(result.subtitles.count == 2)
        #expect(result.subtitles.map(\.text) == ["One", "Two"])
        #expect(result.subtitles.map(\.speaker) == ["00", "00"])
        #expect(result.subtitles.map(\.start) == [0, 1.0])
        #expect(result.subtitles.map(\.end) == [0.9, 1.3])
    }

    @Test func concurrentTextEditKeepsTextAndStillAcceptsSpeakerAssignment() {
        let source = SubtitleSegment(index: 1, start: 0, end: 1, text: "Draft")
        let edited = source.updatingText("Owner edit")
        let assignment = SpeakerDiarizationAssignment(
            segmentID: source.id,
            speakerID: "01"
        )

        let applicable = SpeakerDiarizationSubtitleAssembler
            .assignmentsPreservingConcurrentEdits(
                [assignment],
                sourceSubtitles: [source],
                currentSubtitles: [edited]
            )
        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: applicable,
            to: [edited]
        )

        #expect(applicable == [assignment])
        #expect(result.subtitles.first?.text == "Owner edit")
        #expect(result.subtitles.first?.speaker == "01")
    }

    @Test func concurrentTimingOrSpeakerEditRejectsStaleSpeakerAssignment() {
        let source = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1,
            text: "Draft",
            speaker: "00"
        )
        let assignment = SpeakerDiarizationAssignment(
            segmentID: source.id,
            speakerID: "01"
        )
        let retimed = source.updatingTiming(start: 0.25, end: 1.25)
        let manuallyAttributed = source.updatingSpeaker("02")

        #expect(SpeakerDiarizationSubtitleAssembler
            .assignmentsPreservingConcurrentEdits(
                [assignment],
                sourceSubtitles: [source],
                currentSubtitles: [retimed]
            ).isEmpty)
        #expect(SpeakerDiarizationSubtitleAssembler
            .assignmentsPreservingConcurrentEdits(
                [assignment],
                sourceSubtitles: [source],
                currentSubtitles: [manuallyAttributed]
            ).isEmpty)
    }

    /// A caption the author already wrote as two dialogue lines keeps its exact
    /// text and gains only the per-line attribution — but only for speakers the
    /// run actually measured.
    ///
    /// Owner report (2026-08-05, 화자3,4 동시 → 필터 화자2): the partner speaker
    /// used to come from a fixed `nextSpeaker(after:)` table, so a caption whose
    /// real speakers were S3 and S4 was filed under S4 and the entirely unused
    /// S2. A run that measured one speaker now attributes one speaker.
    @Test func twoLineDialogueCaptionUsesMeasuredSpeakersOnly() {
        let performance = SpeakerAvatarCuePerformance(
            modeOverride: .manual,
            manualSelection: SpeakerAvatarTileSelection(
                pack: .expression,
                tile: 6
            ),
            animationSeed: 18
        )
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "- First turn\n- Second turn",
            speakerAvatarLinePerformances: [performance, nil]
        )

        let single = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: segment.id, speakerID: "00")
            ],
            to: [segment]
        )
        #expect(single.subtitles[0].text == "- First turn\n- Second turn")
        #expect(single.subtitles[0].speaker == "00")
        #expect(single.subtitles[0].speakerLineAssignments == nil)
        #expect(single.subtitles[0].speakerAvatarPerformance(at: 0) == performance.normalized)
        #expect(single.twoLineDialogueCount == 0)

        let measured = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(
                    segmentID: segment.id,
                    speakerID: "02",
                    coSpeakerIDs: ["03"]
                )
            ],
            to: [segment]
        )
        #expect(measured.subtitles[0].text == "- First turn\n- Second turn")
        #expect(measured.subtitles[0].speakerLineAssignments == ["02", "03"])
        #expect(measured.subtitles[0].start == 0)
        #expect(measured.subtitles[0].end == 2)
        #expect(measured.subtitles[0].speakerAvatarPerformance(at: 0) == performance.normalized)
        #expect(measured.twoLineDialogueCount == 1)
    }

    /// The single-line "- A - B" form is left exactly as written: splitting it
    /// onto two lines would edit the owner's text.
    @Test func singleLineInlineTurnCaptionKeepsItsTextUnsplit() {
        let segment = SubtitleSegment(
            index: 1,
            start: 0,
            end: 2,
            text: "- First turn - Second turn"
        )

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: segment.id, speakerID: "00")
            ],
            to: [segment]
        )

        #expect(result.subtitles.count == 1)
        #expect(result.subtitles[0].text == "- First turn - Second turn")
        #expect(result.subtitles[0].speaker == "00")
        #expect(result.twoLineDialogueCount == 0)
    }

    @Test func gapRowsAreNeverAttributedOrReordered() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "One")
        let gap = SubtitleSegment(index: 2, start: 1, end: 3, text: "", isGap: true)
        let second = SubtitleSegment(index: 3, start: 3, end: 4, text: "Two")

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: first.id, speakerID: "00"),
                SpeakerDiarizationAssignment(segmentID: second.id, speakerID: "01")
            ],
            to: [first, gap, second]
        )

        #expect(result.subtitles.count == 3)
        #expect(result.subtitles.map(\.id) == [first.id, gap.id, second.id])
        #expect(result.subtitles[1] == gap)
        #expect(result.twoLineDialogueCount == 0)
    }

    /// Unsorted input must come back in the caller's own order: the assembler no
    /// longer sorts, because sorting existed only to find merge neighbours.
    @Test func inputOrderIsPreservedEvenWhenUnsorted() {
        let later = SubtitleSegment(index: 2, start: 5, end: 6, text: "Later")
        let earlier = SubtitleSegment(index: 1, start: 0, end: 1, text: "Earlier")

        let result = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: later.id, speakerID: "01"),
                SpeakerDiarizationAssignment(segmentID: earlier.id, speakerID: "00")
            ],
            to: [later, earlier]
        )

        #expect(result.subtitles.map(\.id) == [later.id, earlier.id])
        #expect(result.subtitles.map(\.speaker) == ["01", "00"])
    }

    // MARK: - Owner regression: background music must not collapse speakers
    //
    // Field failure (2026-07-25, device build 538, session 91076A14): a real
    // 7.8-minute video with two speakers came back as one speaker with
    // cluster_score 0.11255 and learned_profile_count 0 — so the collapse was
    // clustering, not 화자학습 anchoring. The audio had a continuous music bed,
    // and the windows between speech turns (music only) voted in clustering:
    // k-means chased music-vs-speech splits instead of speaker-vs-speaker, so
    // every subtitle landed in one "speech" cluster (or the diluted silhouette
    // failed the gate outright). This fixture reproduces that collapse
    // deterministically: before the speech-window fix it yields speakerCount 1
    // with every row S1; the fix restores the alternating two-speaker result.

    /// Two alternating voices (115/175 Hz with vibrato) speaking over a ducked
    /// chord-progression music bed, separated by full-level music interludes,
    /// plus deterministic noise and soft compression. Calibrated so the
    /// pre-fix engine (music windows voting) collapses to one speaker while
    /// speech-window clustering separates both voices cleanly.
    @Test func backgroundMusicInterludesDoNotCollapseTwoSpeakersIntoOne() async throws {
        let subtitles = Self.musicFixtureSubtitles(turnCount: 8)
        let audio = SpeakerDiarizationAudio(
            samples: Self.musicBedSamples(voicePitches: [115, 175], turnCount: 8),
            sampleRate: Self.musicFixtureSampleRate,
            duration: Self.musicFixtureTurnSeconds * 8
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        #expect(result.analyzedSegmentCount == subtitles.count)
        #expect(result.speakerCount == 2)
        #expect(result.acceptedSpeakerSeparation)
        #expect(result.clusterScore >= OnDeviceSpeakerDiarizer.minimumAcceptedClusterScore)
        // Music-only interlude windows must be excluded from the vote.
        #expect(result.speechWindowCount > 0)
        #expect(result.speechWindowCount < result.analyzedWindowCount)
        let speakerBySegment = Dictionary(
            uniqueKeysWithValues: result.assignments.map { ($0.segmentID, $0.speakerID) }
        )
        let evenSpeakers = Set(stride(from: 0, to: subtitles.count, by: 2)
            .compactMap { speakerBySegment[subtitles[$0].id] })
        let oddSpeakers = Set(stride(from: 1, to: subtitles.count, by: 2)
            .compactMap { speakerBySegment[subtitles[$0].id] })
        #expect(evenSpeakers.count == 1)
        #expect(oddSpeakers.count == 1)
        #expect(evenSpeakers != oddSpeakers)
    }

    /// The over-split guard for the same content shape: one voice over the same
    /// music bed must stay one speaker after the speech-window change.
    @Test func singleVoiceOverMusicBedStaysOneSpeaker() async throws {
        let subtitles = Self.musicFixtureSubtitles(turnCount: 8)
        let audio = SpeakerDiarizationAudio(
            samples: Self.musicBedSamples(voicePitches: [115], turnCount: 8),
            sampleRate: Self.musicFixtureSampleRate,
            duration: Self.musicFixtureTurnSeconds * 8
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        // Measured 2026-08-05 on this fixture: k3 wins at silhouette 0.4236
        // (k2 0.3345, k4 0.3998) with minority window share 0.1739 — far ABOVE
        // the 0.18 confident gate. What keeps one voice at one speaker is not
        // the score at all: every subtitle's largest accumulated overlap lands
        // on the same cluster, so `speakerCount` stays 1 and the run is
        // indeterminate by that rule. Best-effort provisional labelling
        // therefore cannot over-split this fixture either.
        #expect(result.analyzedSegmentCount == subtitles.count)
        #expect(result.speakerCount == 1)
        #expect(result.separationConfidence == .indeterminate)
        #expect(!result.acceptedSpeakerSeparation)
        #expect(!SpeakerDiarizationResultCommitPolicy.shouldApply(result))
    }

    /// Device session F3AE1C31 had subtitles over 99.4% of all analysis
    /// windows, so subtitle overlap alone admitted the entire music bed. The
    /// acoustic gate must still remove non-speech windows and recover both
    /// alternating voices when every subtitle spans its full turn.
    @Test func denseSubtitleTrackUsesAcousticSpeechInsteadOfSubtitleOverlap() async throws {
        let subtitles = (0..<8).map { turn in
            SubtitleSegment(
                index: turn + 1,
                start: Double(turn) * Self.musicFixtureTurnSeconds,
                end: Double(turn + 1) * Self.musicFixtureTurnSeconds,
                text: "Dense turn \(turn + 1)"
            )
        }
        let audio = SpeakerDiarizationAudio(
            samples: Self.speechAndSilenceSamples(voicePitches: [115, 175], turnCount: 8),
            sampleRate: Self.musicFixtureSampleRate,
            duration: Self.musicFixtureTurnSeconds * 8
        )

        let result = try await OnDeviceSpeakerDiarizer.analyze(
            audio: audio,
            subtitles: subtitles
        )

        #expect(result.subtitleWindowCount == result.analyzedWindowCount)
        #expect(result.speechWindowCount > 0)
        #expect(result.speechWindowCount < result.subtitleWindowCount)
        #expect(result.speakerCount == 2)
        #expect(result.acceptedSpeakerSeparation)
    }

    // MARK: - Music-bed fixture (calibrated against the pre-fix engine)

    private static let musicFixtureSampleRate = 16_000
    private static let musicFixtureTurnSeconds: Double = 4
    private static let musicFixtureSpeechSeconds: Double = 2

    /// One subtitle inside each turn's 2-second speech span; the second half of
    /// every turn is music-only, exactly the shape that used to dilute the
    /// clusters.
    private static func musicFixtureSubtitles(turnCount: Int) -> [SubtitleSegment] {
        (0..<turnCount).map { turn in
            SubtitleSegment(
                index: turn + 1,
                start: Double(turn) * musicFixtureTurnSeconds + 0.2,
                end: Double(turn) * musicFixtureTurnSeconds + musicFixtureSpeechSeconds - 0.2,
                text: "Turn \(turn + 1)"
            )
        }
    }

    /// A chord progression (changing every 2 s) plays continuously — ducked to
    /// 60% under speech, full level in the interludes — with a vibrato voice,
    /// deterministic LCG noise and soft compression like a broadcast mix.
    private static func musicBedSamples(voicePitches: [Double], turnCount: Int) -> [Int16] {
        let chords: [[Double]] = [
            [196.00, 246.94, 329.63],
            [220.00, 277.18, 349.23],
            [174.61, 220.00, 293.66],
            [246.94, 311.13, 415.30],
            [196.00, 261.63, 392.00],
            [164.81, 207.65, 277.18],
            [233.08, 293.66, 369.99],
            [207.65, 261.63, 311.13]
        ]
        let sampleRate = Double(musicFixtureSampleRate)
        let totalSamples = Int(sampleRate * musicFixtureTurnSeconds) * turnCount
        var noiseState: UInt64 = 0x5EED_1234_ABCD_0001
        var samples: [Int16] = []
        samples.reserveCapacity(totalSamples)
        var voicePhase = 0.0
        for sampleIndex in 0..<totalSamples {
            let time = Double(sampleIndex) / sampleRate
            let turn = Int(time / musicFixtureTurnSeconds)
            let timeInTurn = time - Double(turn) * musicFixtureTurnSeconds
            let speechActive = timeInTurn < musicFixtureSpeechSeconds
            let chord = chords[Int(time / 2) % chords.count]
            let musicLevel = 0.55 * (speechActive ? 0.6 : 1.0)
            var value = musicLevel
                * (0.5 * sin(2 * .pi * chord[0] * time)
                    + 0.35 * sin(2 * .pi * chord[1] * time)
                    + 0.28 * sin(2 * .pi * chord[2] * time))
            if speechActive {
                let basePitch = voicePitches[turn % voicePitches.count]
                let pitch = basePitch * (1 + 0.06 * sin(2 * .pi * 5 * time))
                voicePhase += 2 * .pi * pitch / sampleRate
                let voice = sin(voicePhase)
                    + 0.5 * sin(2 * voicePhase)
                    + 0.25 * sin(3 * voicePhase)
                value += 0.55 * voice / 1.75
            }
            noiseState = noiseState &* 6364136223846793005 &+ 1442695040888963407
            let noise = Double((noiseState >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF) * 2 - 1
            value += 0.12 * noise
            let compressed = tanh(value * 1.6) / 1.6
            samples.append(Int16(max(-1, min(1, compressed)) * 12_000))
        }
        return samples
    }

    private static func speechAndSilenceSamples(
        voicePitches: [Double],
        turnCount: Int
    ) -> [Int16] {
        let sampleRate = Double(musicFixtureSampleRate)
        let totalSamples = Int(sampleRate * musicFixtureTurnSeconds) * turnCount
        var samples: [Int16] = []
        samples.reserveCapacity(totalSamples)
        var voicePhase = 0.0
        for sampleIndex in 0..<totalSamples {
            let time = Double(sampleIndex) / sampleRate
            let turn = Int(time / musicFixtureTurnSeconds)
            let timeInTurn = time - Double(turn) * musicFixtureTurnSeconds
            guard timeInTurn < musicFixtureSpeechSeconds else {
                samples.append(0)
                continue
            }
            let pitch = voicePitches[turn % voicePitches.count]
            voicePhase += 2 * .pi * pitch / sampleRate
            let voice = sin(voicePhase)
                + 0.45 * sin(2 * voicePhase)
                + 0.2 * sin(3 * voicePhase)
            samples.append(Int16(max(-1, min(1, voice / 1.65)) * 12_000))
        }
        return samples
    }

    private func sineWave(
        sampleCount: Int,
        amplitude: Double,
        cycles: Double
    ) -> [Int16] {
        (0..<sampleCount).map { index in
            let phase = Double(index) / Double(sampleCount) * cycles * 2 * Double.pi
            return Int16(clamping: Int((sin(phase) * amplitude).rounded()))
        }
    }
}
