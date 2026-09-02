import Foundation
import CoreML
import TaptionCoreEngine
import Testing
@testable import Taption

/// Owner batch, build 38 (2026-08-05): the neural engine produced nothing, a
/// re-run merged instead of overwriting, and a caption with two simultaneous
/// speakers landed under an unrelated filter bucket. These pin the three
/// mechanisms with the real field numbers.
struct SpeakerDiarizationOverlapAndRerunTests {

    // MARK: - Item 1: FluidAudio adapter window/cluster mapping

    /// Field session 0C6F871B: 1,692.58 s, 643 subtitles, `analysis_window_count`
    /// 208, `selected_cluster_count` 1, `cluster_score_k1` 0. 208 was the count
    /// of reconstructed speaker *spans*, reported under three different window
    /// fields, which is why it read as a truncated decode against the first-party
    /// engine's 3,384 analysis windows. Window accounting is now three distinct
    /// quantities.
    @Test func adapterReportsEngineWindowsSubtitleWindowsAndSpansSeparately() {
        let subtitles = (0..<4).map { index in
            SubtitleSegment(
                index: index + 1,
                start: Double(index) * 10,
                end: Double(index) * 10 + 4,
                text: "line \(index + 1)"
            )
        }
        // Two spans per speaker, and one span far past every subtitle.
        let segments = [
            Self.span("S1", 0, 9),
            Self.span("S2", 10, 19),
            Self.span("S1", 20, 29),
            Self.span("S2", 30, 39),
            Self.span("S1", 900, 940)
        ]
        let chunks = (0..<64).map { index in
            Self.chunk(index.isMultiple(of: 2) ? "S1" : "S2", index: index)
        }

        let result = FluidAudioSpeakerDiarizer.assemble(
            spans: segments,
            windows: chunks,
            candidates: subtitles
        )

        #expect(result.analyzedWindowCount == 64)
        #expect(result.speechWindowCount == 5)
        #expect(result.subtitleWindowCount == 4)
        #expect(result.analyzedSegmentCount == 4)
        #expect(result.selectedClusterCount == 2)
        #expect(result.speakerCount == 2)
    }

    /// Slot ordering is first appearance: the first recognized speaker is slot 1.
    @Test func firstRecognizedSpeakerTakesSlotOne() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 4, text: "a", speaker: "03"),
            SubtitleSegment(index: 2, start: 10, end: 14, text: "b", speaker: "02"),
            SubtitleSegment(index: 3, start: 20, end: 24, text: "c", speaker: "03")
        ]
        // The engine's own ids are deliberately out of order: S9 speaks first.
        let result = FluidAudioSpeakerDiarizer.assemble(
            spans: [
                Self.span("S9", 0, 9),
                Self.span("S4", 10, 19),
                Self.span("S9", 20, 29)
            ],
            candidates: subtitles
        )

        #expect(result.assignments.map(\.speakerID) == ["00", "01", "00"])
    }

    @Test func selectedSpeakerLimitCapsNeuralAssignmentsFromOneThroughFour() {
        let subtitles = (0..<4).map {
            SubtitleSegment(index: $0 + 1, start: Double($0 * 10), end: Double($0 * 10 + 4), text: "line")
        }
        let spans = [
            Self.span("A", 0, 9),
            Self.span("B", 10, 19),
            Self.span("C", 20, 29),
            Self.span("D", 30, 39)
        ]

        let one = FluidAudioSpeakerDiarizer.assemble(
            spans: spans,
            candidates: subtitles,
            maximumSpeakers: 1
        )
        #expect(one.assignments.map(\.speakerID) == ["00", "00", "00", "00"])
        #expect(one.separationConfidence == .confident)

        let two = FluidAudioSpeakerDiarizer.assemble(
            spans: spans,
            candidates: subtitles,
            maximumSpeakers: 2
        )
        #expect(Set(two.assignments.map(\.speakerID)) == ["00", "01"])
        #expect(two.assignments.map(\.speakerID) == ["00", "01", "00", "00"])

        let four = FluidAudioSpeakerDiarizer.assemble(
            spans: spans,
            candidates: subtitles,
            maximumSpeakers: 4
        )
        #expect(four.assignments.map(\.speakerID) == ["00", "01", "02", "03"])
    }

    /// A real two-speaker split must not be graded on a constant. The old code
    /// fed `TimedSpeakerSegment.embedding`, which the SDK fills with the cluster
    /// *centroid*, so every span of a cluster carried the same vector and the
    /// silhouette could only ever be 0 (k = 1) or ~1 (k ≥ 2).
    @Test func confidenceComesFromPerWindowEmbeddingsNotClusterCentroids() {
        let subtitles = [
            SubtitleSegment(index: 1, start: 0, end: 4, text: "a"),
            SubtitleSegment(index: 2, start: 10, end: 14, text: "b")
        ]
        let segments = [Self.span("S1", 0, 9), Self.span("S2", 10, 19)]

        // Centroid-only input: degenerate, exactly 1.0.
        let degenerate = FluidAudioSpeakerDiarizer.embeddingSilhouette(
            embeddings: Array(repeating: [1, 0, 0], count: 4)
                + Array(repeating: [0, 1, 0], count: 4),
            labels: [0, 0, 0, 0, 1, 1, 1, 1]
        )
        #expect(degenerate > 0.99)

        // Real per-window embeddings: separable, but with genuine within-cluster
        // spread, so the score lands strictly below the degenerate constant.
        let mixed = (0..<24).map { index -> FluidAudioSpeakerDiarizer.SpeakerWindow in
            let spread = Float(index % 12) / 24
            return Self.chunk(
                index < 12 ? "S1" : "S2",
                index: index,
                embedding: index < 12 ? [1, spread, 0.2] : [spread, 1, 0.2]
            )
        }
        let result = FluidAudioSpeakerDiarizer.assemble(
            spans: segments,
            windows: mixed,
            candidates: subtitles
        )
        #expect(result.clusterScore > 0)
        #expect(result.clusterScore < degenerate)
        #expect(result.clusterScoreByCount[2] == result.clusterScore)
        #expect(result.separationConfidence != .indeterminate)
    }

    /// The adapter must ask the SDK for Taption's own speaker bounds. Leaving
    /// them nil is what let VBx converge to one cluster on the field media, and
    /// `OfflineDiarizerManager` skips constraint resolution entirely when all
    /// three are nil.
    @Test func adapterConstrainsTheSDKToTaptionSpeakerBounds() {
        let contract = FluidAudioSpeakerDiarizer.pipelineContract(
            maximumSpeakers: OnDeviceSpeakerDiarizer.maximumSpeakerCount
        )
        #expect(contract.minimumSpeakers == 2)
        #expect(contract.maximumSpeakers == OnDeviceSpeakerDiarizer.maximumSpeakerCount)
        // Overlap has to survive reconstruction or item 4 has no evidence.
        #expect(contract.preservesOverlappingSpans)
        // Per-window embeddings are what the silhouette above needs.
        #expect(contract.exposesWindowEmbeddings)
        // A caller asking for more than the renderable slot count is clamped.
        #expect(
            FluidAudioSpeakerDiarizer.pipelineContract(maximumSpeakers: 99).maximumSpeakers
                == OnDeviceSpeakerDiarizer.maximumSpeakerCount
        )
    }

    @Test func backgroundDiarizationDoesNotRequestTheGPU() {
        #expect(
            FluidAudioSpeakerDiarizer.modelConfiguration().computeUnits
                == MLComputeUnits.cpuAndNeuralEngine
        )
    }

    // MARK: - Item 4: simultaneous speakers

    /// Truth table for the shared overlap rule. Only genuinely concurrent spans
    /// count; a turn change inside one caption is not simultaneous speech.
    @Test func coSpeakerRuleOnlyFiresOnConcurrentSpans() {
        // Sequential turns inside one caption: no overlap.
        #expect(
            OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: 0,
                end: 4,
                primaryLabel: 0,
                overlappingWindows: [(0, 2, 0), (2, 4, 1)]
            ) == []
        )
        // Fully concurrent: both speakers.
        #expect(
            OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: 0,
                end: 4,
                primaryLabel: 2,
                overlappingWindows: [(0, 4, 2), (0, 4, 3)]
            ) == [3]
        )
        // Concurrent for 0.4 s of a 4 s caption (10%): below the floor.
        #expect(
            OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: 0,
                end: 4,
                primaryLabel: 0,
                overlappingWindows: [(0, 2.4, 0), (2.0, 4, 1)]
            ) == []
        )
        // Concurrent for 1.0 s of a 4 s caption (25%): above the floor.
        #expect(
            OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: 0,
                end: 4,
                primaryLabel: 0,
                overlappingWindows: [(0, 3, 0), (2.0, 4, 1)]
            ) == [1]
        )
        // Strongest co-speaker first, capped to the renderable slots.
        #expect(
            OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: 0,
                end: 4,
                primaryLabel: 0,
                overlappingWindows: [(0, 4, 0), (0, 4, 3), (0, 2, 1)]
            ) == [3, 1]
        )
        // The primary is never listed as its own co-speaker.
        #expect(
            OnDeviceSpeakerDiarizer.coSpeakerLabels(
                start: 0,
                end: 4,
                primaryLabel: 1,
                overlappingWindows: [(0, 4, 1), (0, 4, 1)]
            ) == []
        )
    }

    /// The owner's exact case: speakers 3 and 4 talking over each other. The
    /// caption must be reachable from both filters and from neither S1 nor S2.
    @Test func simultaneousSpeakerThreeAndFourFilterUnderBothOnly() {
        let caption = SubtitleSegment(index: 1, start: 0, end: 4, text: "overlapped")
        let assembled = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(
                    segmentID: caption.id,
                    speakerID: "02",
                    coSpeakerIDs: ["03"]
                )
            ],
            to: [caption]
        )
        let row = assembled.subtitles[0]

        #expect(row.text == "overlapped")
        #expect(row.start == 0 && row.end == 4)
        #expect(row.speaker == "02")
        #expect(row.speakerLineAssignments == ["02", "03"])
        #expect(SubtitleEditorSpeakerFilterPolicy.includes(row, speakerID: "02"))
        #expect(SubtitleEditorSpeakerFilterPolicy.includes(row, speakerID: "03"))
        #expect(!SubtitleEditorSpeakerFilterPolicy.includes(row, speakerID: "00"))
        #expect(!SubtitleEditorSpeakerFilterPolicy.includes(row, speakerID: "01"))
    }

    /// End to end through the adapter: two spans that overlap for most of a
    /// caption make that caption a two-speaker row, and the neighbouring
    /// single-speaker captions stay single.
    @Test func overlappingEngineSpansProduceAMultiSpeakerSubtitle() {
        let solo = SubtitleSegment(index: 1, start: 0, end: 4, text: "solo")
        let crosstalk = SubtitleSegment(index: 2, start: 10, end: 14, text: "crosstalk")
        let result = FluidAudioSpeakerDiarizer.assemble(
            spans: [
                Self.span("S1", 0, 5),
                Self.span("S1", 9, 14),
                Self.span("S2", 10, 14)
            ],
            candidates: [solo, crosstalk]
        )

        let byID = Dictionary(
            uniqueKeysWithValues: result.assignments.map { ($0.segmentID, $0) }
        )
        #expect(byID[solo.id]?.speakerID == "00")
        #expect(byID[solo.id]?.coSpeakerIDs == [])
        #expect(byID[crosstalk.id]?.speakerID == "00")
        #expect(byID[crosstalk.id]?.coSpeakerIDs == ["01"])
    }

    // MARK: - Item 2: re-run overwrites

    /// A second run must not inherit the first run's numbering through the
    /// existing-assignment anchor. Manual assignments still anchor.
    @Test func previousRunRowsLoseAnchorAuthorityButManualRowsKeepIt() {
        let machineRow = SubtitleSegment(
            index: 1,
            start: 0,
            end: 1.4,
            text: "written by the last run",
            speaker: "02"
        )
        let manualRow = SubtitleSegment(
            index: 2,
            start: 2,
            end: 3.4,
            text: "assigned by hand",
            speaker: "01"
        )
        let windows: [(start: TimeInterval, end: TimeInterval, label: Int)] = [
            (0, 1.5, 0),
            (2, 3.5, 1)
        ]

        let merged = OnDeviceSpeakerDiarizer.anchoredSpeakerIDMapping(
            labeledWindows: windows,
            subtitles: [machineRow, manualRow]
        )
        #expect(merged[0] == 2)
        #expect(merged[1] == 1)

        let overwritten = OnDeviceSpeakerDiarizer.anchoredSpeakerIDMapping(
            labeledWindows: windows,
            subtitles: [machineRow, manualRow],
            ignoringSubtitleIDs: [machineRow.id]
        )
        // Label 0 is the first speaker of the run, so it takes slot 1; the
        // hand-assigned row still pins label 1 to its own slot.
        #expect(overwritten[0] == 0)
        #expect(overwritten[1] == 1)
    }

    /// No merge residue: a single-speaker result erases a multi-speaker
    /// attribution the previous run wrote, so the stale speaker stops matching
    /// the editor filter.
    @Test func rerunClearsPreviousMultiSpeakerAttribution() {
        let base = SubtitleSegment(index: 1, start: 0, end: 4, text: "line")
        let firstRun = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(
                    segmentID: base.id,
                    speakerID: "02",
                    coSpeakerIDs: ["03"]
                )
            ],
            to: [base]
        ).subtitles
        #expect(firstRun[0].speakerLineAssignments == ["02", "03"])

        let secondRun = SpeakerDiarizationSubtitleAssembler.apply(
            assignments: [
                SpeakerDiarizationAssignment(segmentID: base.id, speakerID: "00")
            ],
            to: firstRun
        ).subtitles

        #expect(secondRun[0].speaker == "00")
        #expect(secondRun[0].speakerLineAssignments == nil)
        #expect(secondRun[0].text == "line")
        #expect(secondRun[0].start == 0 && secondRun[0].end == 4)
        #expect(!SubtitleEditorSpeakerFilterPolicy.includes(secondRun[0], speakerID: "03"))
        #expect(SubtitleEditorSpeakerFilterPolicy.includes(secondRun[0], speakerID: "00"))
    }

    // MARK: - Item 3: project storage round trip

    @Test func projectSectionRoundTripsMultiSpeakerRowsAndRunMetadata() throws {
        let projectURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SpeakerSection-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("Sample.taptionproj")
        defer {
            try? FileManager.default.removeItem(at: projectURL.deletingLastPathComponent())
        }

        let overlapped = SubtitleSegment(
            index: 1,
            start: 0,
            end: 4,
            text: "overlapped",
            speaker: "02",
            speakerLineAssignments: ["02", "03"]
        )
        let plain = SubtitleSegment(index: 2, start: 4, end: 6, text: "plain", speaker: "00")
        let records = SpeakerDiarizationProjectAssetStore.assignmentRecords(
            subtitles: [overlapped, plain],
            fps: 30
        )
        #expect(records.count == 2)
        #expect(records[0].speakerLineAssignments == ["02", "03"])

        let sidecar = SpeakerDiarizationProjectAssetStore.Sidecar(
            schema: SpeakerDiarizationProjectAssetStore.schema,
            projectIdentity: projectURL.lastPathComponent,
            saveGeneration: 1,
            engine: SpeakerDiarizationEngineID.fluidAudioPyannoteCommunity1.rawValue,
            featureLayoutVersion: SpeakerVoiceProfileLibrary.currentFeatureLayoutVersion,
            fpsNumerator: 30,
            fpsDenominator: 1,
            speakerCount: 3,
            clusterScore: 0.21,
            clusterScoreByCount: ["2": 0.21],
            analyzedSegmentCount: 2,
            analyzedWindowCount: 847,
            speechWindowCount: 208,
            reidentifiedSpeakerCount: 0,
            separationConfidence: SpeakerDiarizationSeparationConfidence.provisional.rawValue,
            selectedClusterCount: 2,
            minorityWindowShare: 0.33,
            createdAtEpochSeconds: 1_784_990_000,
            records: records
        )

        #expect(
            SpeakerDiarizationProjectAssetStore.save(
                sidecar: sidecar,
                projectURL: projectURL
            )
        )
        let outcome = SpeakerDiarizationProjectAssetStore.restore(
            projectURL: projectURL,
            expectedProjectIdentity: projectURL.lastPathComponent
        )
        guard case let .restored(restored) = outcome else {
            Issue.record("expected a restored diarization section, got \(outcome)")
            return
        }
        #expect(restored == sidecar)
        #expect(restored.separationConfidence == "provisional")
        #expect(restored.selectedClusterCount == 2)
        #expect(restored.minorityWindowShare == 0.33)
        #expect(restored.engine == "fluidaudio_pyannote_community_1")
        #expect(restored.records[0].speakerLineAssignments == ["02", "03"])
        // The section is exactly the set a re-run must overwrite.
        #expect(restored.assignedSubtitleIDs == [overlapped.id, plain.id])

        // Old projects carry no section at all, and that is a miss, not a crash.
        let emptyProject = projectURL
            .deletingLastPathComponent()
            .appendingPathComponent("Other.taptionproj")
        #expect(
            SpeakerDiarizationProjectAssetStore.restore(
                projectURL: emptyProject,
                expectedProjectIdentity: emptyProject.lastPathComponent
            ) == .miss(reason: "manifest_missing")
        )
    }

    // MARK: - Fixtures

    private static func span(
        _ speakerID: String,
        _ start: TimeInterval,
        _ end: TimeInterval
    ) -> FluidAudioSpeakerDiarizer.SpeakerSpan {
        FluidAudioSpeakerDiarizer.SpeakerSpan(
            engineSpeakerID: speakerID,
            start: start,
            end: end
        )
    }

    private static func chunk(
        _ speakerID: String,
        index: Int,
        embedding: [Float]? = nil
    ) -> FluidAudioSpeakerDiarizer.SpeakerWindow {
        FluidAudioSpeakerDiarizer.SpeakerWindow(
            engineSpeakerID: speakerID,
            embedding: embedding ?? (speakerID == "S1" ? [1, 0, 0.1] : [0, 1, 0.1])
        )
    }
}
