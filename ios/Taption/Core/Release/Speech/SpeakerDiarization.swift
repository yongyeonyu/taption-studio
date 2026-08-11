import Foundation
import TaptionCoreEngine

nonisolated struct SpeakerDiarizationAudio: Sendable {
    let samples: [Int16]
    let sampleRate: Int
    let duration: TimeInterval
}

nonisolated struct SpeakerDiarizationAssignment: Equatable, Sendable {
    let segmentID: UUID
    let speakerID: String
    /// Speakers that were measured as speaking *at the same time* as
    /// `speakerID` inside this subtitle's span, strongest first and never
    /// containing `speakerID`.
    ///
    /// Only an engine that emits genuinely overlapping speaker spans can fill
    /// this. The first-party acoustic clusterer labels one speaker per analysis
    /// window and therefore always reports `[]` — a turn change inside a caption
    /// is not simultaneous speech and must not be reported as one.
    let coSpeakerIDs: [String]

    init(segmentID: UUID, speakerID: String, coSpeakerIDs: [String] = []) {
        self.segmentID = segmentID
        self.speakerID = speakerID
        self.coSpeakerIDs = coSpeakerIDs.filter { $0 != speakerID }
    }
}

/// One labeled unit for engine-independent diarization quality measurement.
/// Speaker ids are categorical: an engine may call the same two voices S1/S2
/// or S2/S1, so quality must be scored after the best one-to-one id mapping.
nonisolated struct SpeakerDiarizationQualitySample: Equatable, Sendable {
    let expectedSpeakerID: String
    let actualSpeakerID: String?
}

nonisolated struct SpeakerDiarizationQualityMetrics: Equatable, Sendable {
    let labeledSampleCount: Int
    let assignedSampleCount: Int
    let unassignedSampleCount: Int
    let expectedSpeakerCount: Int
    let actualSpeakerCount: Int
    let permutationInvariantCorrectCount: Int
    let permutationInvariantAccuracy: Double
    let falseMergeCount: Int
    let falseMergeRate: Double
    let falseSplitCount: Int
    let falseSplitRate: Double
    let expectedToActualSpeakerMapping: [String: String]
}

/// Pure scoring seam used by the physical-device A/B harness. It measures
/// actual speaker identity separation without treating arbitrary cluster ids as
/// names, and reports merge and split failures separately so two engines with
/// the same headline accuracy remain distinguishable.
nonisolated enum SpeakerDiarizationQualityEvaluator {
    private struct MatchingState: Hashable {
        let expectedIndex: Int
        let usedActualMask: UInt64
    }

    static func evaluate(
        _ samples: [SpeakerDiarizationQualitySample]
    ) -> SpeakerDiarizationQualityMetrics? {
        let labeled = samples.compactMap { sample -> SpeakerDiarizationQualitySample? in
            let expected = sample.expectedSpeakerID
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !expected.isEmpty else { return nil }
            let actual = sample.actualSpeakerID?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return SpeakerDiarizationQualitySample(
                expectedSpeakerID: expected,
                actualSpeakerID: actual?.isEmpty == false ? actual : nil
            )
        }
        guard !labeled.isEmpty else { return nil }

        let expectedIDs = Set(labeled.map(\.expectedSpeakerID)).sorted()
        let actualIDs = Set(labeled.compactMap(\.actualSpeakerID)).sorted()
        guard actualIDs.count < UInt64.bitWidth else { return nil }

        var overlap: [String: [String: Int]] = [:]
        for sample in labeled {
            guard let actual = sample.actualSpeakerID else { continue }
            overlap[sample.expectedSpeakerID, default: [:]][actual, default: 0] += 1
        }

        var memo: [MatchingState: Int] = [:]
        func maximumMatch(_ expectedIndex: Int, _ usedActualMask: UInt64) -> Int {
            guard expectedIndex < expectedIDs.count else { return 0 }
            let state = MatchingState(
                expectedIndex: expectedIndex,
                usedActualMask: usedActualMask
            )
            if let cached = memo[state] { return cached }
            var best = maximumMatch(expectedIndex + 1, usedActualMask)
            let expected = expectedIDs[expectedIndex]
            for actualIndex in actualIDs.indices {
                let bit = UInt64(1) << UInt64(actualIndex)
                guard usedActualMask & bit == 0 else { continue }
                best = max(
                    best,
                    (overlap[expected]?[actualIDs[actualIndex]] ?? 0)
                        + maximumMatch(expectedIndex + 1, usedActualMask | bit)
                )
            }
            memo[state] = best
            return best
        }

        let correctCount = maximumMatch(0, 0)
        var mapping: [String: String] = [:]
        var usedActualMask: UInt64 = 0
        for expectedIndex in expectedIDs.indices {
            let target = maximumMatch(expectedIndex, usedActualMask)
            let expected = expectedIDs[expectedIndex]
            for actualIndex in actualIDs.indices {
                let bit = UInt64(1) << UInt64(actualIndex)
                guard usedActualMask & bit == 0 else { continue }
                let count = overlap[expected]?[actualIDs[actualIndex]] ?? 0
                guard count > 0,
                      count + maximumMatch(expectedIndex + 1, usedActualMask | bit)
                        == target else { continue }
                mapping[expected] = actualIDs[actualIndex]
                usedActualMask |= bit
                break
            }
        }

        let assignedCount = labeled.reduce(into: 0) { count, sample in
            if sample.actualSpeakerID != nil { count += 1 }
        }
        var falseMergeCount = 0
        for actual in actualIDs {
            let expectedCounts = Dictionary(
                grouping: labeled.filter { $0.actualSpeakerID == actual },
                by: \.expectedSpeakerID
            ).mapValues(\.count)
            falseMergeCount += expectedCounts.values.reduce(0, +)
                - (expectedCounts.values.max() ?? 0)
        }
        var falseSplitCount = 0
        for expected in expectedIDs {
            let actualCounts = Dictionary(
                grouping: labeled.filter {
                    $0.expectedSpeakerID == expected && $0.actualSpeakerID != nil
                },
                by: { $0.actualSpeakerID! }
            ).mapValues(\.count)
            falseSplitCount += actualCounts.values.reduce(0, +)
                - (actualCounts.values.max() ?? 0)
        }

        let labeledCount = labeled.count
        return SpeakerDiarizationQualityMetrics(
            labeledSampleCount: labeledCount,
            assignedSampleCount: assignedCount,
            unassignedSampleCount: labeledCount - assignedCount,
            expectedSpeakerCount: expectedIDs.count,
            actualSpeakerCount: actualIDs.count,
            permutationInvariantCorrectCount: correctCount,
            permutationInvariantAccuracy: Double(correctCount) / Double(labeledCount),
            falseMergeCount: falseMergeCount,
            falseMergeRate: assignedCount > 0
                ? Double(falseMergeCount) / Double(assignedCount)
                : 0,
            falseSplitCount: falseSplitCount,
            falseSplitRate: assignedCount > 0
                ? Double(falseSplitCount) / Double(assignedCount)
                : 0,
            expectedToActualSpeakerMapping: mapping
        )
    }

    static func samples(
        expectedSubtitles: [SubtitleSegment],
        actualSubtitles: [SubtitleSegment]
    ) -> [SpeakerDiarizationQualitySample] {
        let actualByID = Dictionary(
            actualSubtitles.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        return expectedSubtitles.flatMap { expected -> [SpeakerDiarizationQualitySample] in
            let lineCount = max(1, SubtitleLineDisplayPolicy.displayLines(for: expected).count)
            let expectedAssignments = expected.resolvedSpeakerLineAssignments(
                lineCount: lineCount
            )
            let actualAssignments = actualByID[expected.id]?
                .resolvedSpeakerLineAssignments(lineCount: lineCount)
                ?? Array(repeating: nil, count: lineCount)
            return expectedAssignments.indices.compactMap { lineIndex in
                guard let expectedID = SpeakerPresentation.normalizedID(
                    expectedAssignments[lineIndex]
                ) else { return nil }
                let actualID = actualAssignments.indices.contains(lineIndex)
                    ? SpeakerPresentation.normalizedID(actualAssignments[lineIndex])
                    : nil
                return SpeakerDiarizationQualitySample(
                    expectedSpeakerID: expectedID,
                    actualSpeakerID: actualID
                )
            }
        }
    }

    /// Speaker recognition may change only speaker attribution. Every other
    /// subtitle field is canonical project truth and must remain byte-for-byte
    /// and order-for-order stable across the run.
    static func canonicalSubtitleTruthIsPreserved(
        expectedSubtitles: [SubtitleSegment],
        actualSubtitles: [SubtitleSegment]
    ) -> Bool {
        guard expectedSubtitles.count == actualSubtitles.count else { return false }
        return zip(expectedSubtitles, actualSubtitles).allSatisfy { expected, actual in
            expected.id == actual.id
                && expected.index == actual.index
                && expected.start == actual.start
                && expected.end == actual.end
                && expected.text == actual.text
                && expected.speakerAvatarLinePerformances
                    == actual.speakerAvatarLinePerformances
                && expected.isGap == actual.isGap
                && expected.source == actual.source
        }
    }
}

nonisolated struct SpeakerDiarizationRunEvidence: Equatable, Sendable {
    let clusterScore: Double
    let clusterScoreByCount: [Int: Double]
    let separationConfidence: SpeakerDiarizationSeparationConfidence
    let selectedClusterCount: Int
    let minorityWindowShare: Double

    init(result: SpeakerDiarizationAnalysisResult) {
        self.clusterScore = result.clusterScore
        self.clusterScoreByCount = result.clusterScoreByCount
        self.separationConfidence = result.separationConfidence
        self.selectedClusterCount = result.selectedClusterCount
        self.minorityWindowShare = result.minorityWindowShare
    }
}

/// How much this run trusts the multi-speaker split it produced.
///
/// The old contract was binary — a run either cleared the silhouette gate or
/// threw its entire clustering away. Field session ED02E684 (2026-08-04, 1,692 s
/// of two similar voices, 3,384 analysis windows) scored k2 0.1084, k3 0.0935,
/// k4 0.0969 against a 0.18 gate and therefore assigned nothing at all, which
/// makes the feature useless on exactly the content it exists for. The middle
/// band now still labels the subtitles, but says so.
typealias SpeakerDiarizationSeparationConfidence =
    TaptionCoreEngine.SpeakerDiarizationSeparationConfidence

/// The gate, the floor and the degeneracy rule as one pure, replayable policy.
///
/// Kept separate from `OnDeviceSpeakerDiarizer` so a field number can be turned
/// into a test without decoding audio, and now owned by the UI-free package so
/// the numbers cannot drift with the runtime that consumes them.
typealias SpeakerDiarizationSeparationPolicy =
    TaptionCoreEngine.SpeakerDiarizationSeparationPolicy

nonisolated struct SpeakerDiarizationAnalysisResult: Equatable, Sendable {
    let assignments: [SpeakerDiarizationAssignment]
    let speakerCount: Int
    let clusterScore: Double
    let analyzedSegmentCount: Int
    /// Raw acoustic centroid per assigned speaker, ready to be merged into
    /// `SpeakerVoiceProfileLibrary`. Always produced; the caller decides whether
    /// the owner's 화자학습 gate allows persisting it.
    let learnedObservations: [String: SpeakerVoiceObservation]
    /// How many speakers this run recovered from remembered profiles rather than
    /// from in-video subtitle anchors or first-appearance order.
    let reidentifiedSpeakerCount: Int
    /// Silhouette per attempted cluster count (2…max), so a gate rejection in
    /// the field shows *how close* each k came instead of only the winner.
    let clusterScoreByCount: [Int: Double]
    /// Every scanned analysis window across the timeline.
    let analyzedWindowCount: Int
    /// Windows intersecting a non-empty subtitle before acoustic VAD.
    let subtitleWindowCount: Int
    /// Subtitle windows accepted by WebRTC VAD as acoustic speech.
    let speechWindowCount: Int
    /// How far this run's clustering can be trusted.
    let separationConfidence: SpeakerDiarizationSeparationConfidence
    /// The k whose silhouette won, whether or not it cleared the gate.
    let selectedClusterCount: Int
    /// Share of analysis windows held by the smallest cluster of the winning k.
    let minorityWindowShare: Double
    /// False when nothing usable came out. Callers must leave existing speaker
    /// attribution unchanged in that case. A provisional run is applied.
    var acceptedSpeakerSeparation: Bool {
        separationConfidence != .indeterminate
    }
    /// True when the labels were applied even though the silhouette stayed under
    /// the confident gate — the UI has to say so and learning must not persist.
    var isProvisionalSpeakerSeparation: Bool {
        separationConfidence == .provisional
    }

    init(
        assignments: [SpeakerDiarizationAssignment],
        speakerCount: Int,
        clusterScore: Double,
        analyzedSegmentCount: Int,
        learnedObservations: [String: SpeakerVoiceObservation] = [:],
        reidentifiedSpeakerCount: Int = 0,
        clusterScoreByCount: [Int: Double] = [:],
        analyzedWindowCount: Int = 0,
        subtitleWindowCount: Int = 0,
        speechWindowCount: Int = 0,
        separationConfidence: SpeakerDiarizationSeparationConfidence = .confident,
        selectedClusterCount: Int = 0,
        minorityWindowShare: Double = 0
    ) {
        self.assignments = assignments
        self.speakerCount = speakerCount
        self.clusterScore = clusterScore
        self.analyzedSegmentCount = analyzedSegmentCount
        self.learnedObservations = learnedObservations
        self.reidentifiedSpeakerCount = reidentifiedSpeakerCount
        self.clusterScoreByCount = clusterScoreByCount
        self.analyzedWindowCount = analyzedWindowCount
        self.subtitleWindowCount = subtitleWindowCount
        self.speechWindowCount = speechWindowCount
        self.separationConfidence = separationConfidence
        self.selectedClusterCount = selectedClusterCount
        self.minorityWindowShare = minorityWindowShare
    }
}

nonisolated struct SpeakerDiarizationSubtitleAssemblyResult: Equatable, Sendable {
    /// Same count, same order, same ids as the input — see
    /// `SpeakerDiarizationSubtitleAssembler`. There is deliberately no
    /// removed-to-kept map any more: nothing is removed, so the type itself makes
    /// row merging impossible to reintroduce by accident.
    let subtitles: [SubtitleSegment]
    let twoLineDialogueCount: Int
}

nonisolated enum SpeakerDiarizationResultCommitPolicy {
    /// An *indeterminate* multi-speaker hypothesis is not evidence for one
    /// speaker. Applying its fallback all-zero labels would destroy valid manual
    /// or previously recognized assignments. A provisional hypothesis is applied
    /// — it is a labelled starting point the owner can edit, and the caller has
    /// to report the reduced confidence.
    static func shouldApply(_ result: SpeakerDiarizationAnalysisResult) -> Bool {
        result.acceptedSpeakerSeparation
    }

    /// A low-confidence split is not durable identity evidence: remembering it
    /// would let one uncertain run mislabel every later run of the same voice.
    static func shouldPersistLearnedVoices(_ result: SpeakerDiarizationAnalysisResult) -> Bool {
        result.separationConfidence == .confident
    }
}

/// What the owner is told about a finished run.
///
/// One place, deliberately outside `ContentViewModel`, so the three outcomes can
/// be asserted without a main-actor model: a provisional run must never read as
/// a normal completion, because the badges it wrote are a starting point rather
/// than a verdict.
nonisolated enum SpeakerDiarizationOutcomePresentation {
    static func statusMessage(for result: SpeakerDiarizationAnalysisResult) -> String {
        switch result.separationConfidence {
        case .confident:
            return AppUIStrings.speakerRecognitionCompletedMessage(
                speakerCount: result.speakerCount
            )
        case .provisional:
            return AppUIStrings.speakerRecognitionProvisionalMessage(
                speakerCount: result.speakerCount
            )
        case .indeterminate:
            return AppUIStrings.speakerRecognitionIndeterminateMessage
        }
    }
}

nonisolated enum SpeakerDiarizationError: LocalizedError, Equatable, Sendable {
    case noAudioTrack
    case audioReaderUnavailable
    case audioReaderFailed(String)
    case noAnalyzableSubtitles
    case cancelled

    var errorDescription: String? {
        switch self {
        case .noAudioTrack:
            return "The video does not contain an audio track."
        case .audioReaderUnavailable:
            return "The audio track could not be prepared for speaker recognition."
        case let .audioReaderFailed(reason):
            return reason.isEmpty ? "Speaker recognition could not read the audio track." : reason
        case .noAnalyzableSubtitles:
            return "Create or load subtitles before starting speaker recognition."
        case .cancelled:
            return "Speaker recognition was cancelled."
        }
    }
}

/// Deterministic acoustic feature extraction and clustering.
///
/// License record (paid, closed-source app — GPL/AGPL/LGPL are out of bounds):
/// this engine is first-party Taption code. It links no third-party diarization
/// library and downloads no model weights, so it carries no third-party
/// attribution, source-disclosure or relinking obligation at all. AISS was used
/// as a behaviour reference (window/hop geometry, longest-overlap assignment)
/// only; no AISS code or model was copied.
///
/// Evaluated alternative, kept out on purpose so the decision is not re-litigated
/// silently — FluidAudio (checked 2026-07-25):
///  - SDK code: Apache-2.0, https://github.com/FluidInference/FluidAudio/blob/main/LICENSE
///  - CoreML weights: CC-BY-4.0, ungated,
///    https://huggingface.co/FluidInference/speaker-diarization-coreml
///  - upstream weights: `pyannote/speaker-diarization-community-1`, CC-BY-4.0 but
///    access-gated behind a "share your contact information" click-through,
///    https://huggingface.co/pyannote/speaker-diarization-community-1
/// Neither layer is copyleft, so adoption is not license-blocked, but it would add
/// a CC-BY attribution duty in-app plus the upstream click-through terms and a
/// model download. Adopting it is an owner decision, not an implementation detail.
///
/// Device resource policy: nothing runs unless the owner's Settings gate is on and
/// the run is started explicitly from `영상 분석`. The run is one detached
/// user-initiated task that decodes the analysis audio once, yields cooperatively
/// and honours cancellation at every stage, registers with
/// `ContinuedAnalysisTaskCoordinator` so background/expiration is reported like the
/// other long analyses, and caps clustering at `maximumSpeakerCount` speakers.
///
/// The 100 ms frame signature combines energy-independent waveform shape,
/// spectral-slope proxies and normalized autocorrelation at human pitch lags.
/// AISS-compatible 1.5 second windows reuse those frames at a 0.5 second hop,
/// so a long video's PCM is scanned once. Clustering first intersects candidate
/// subtitles and then applies WebRTC VAD. Background music no longer votes
/// merely because a subtitle track is nearly continuous (the 2026-07-25 all-S1
/// field failure). Subtitle assignment still uses the largest accumulated
/// overlap.
nonisolated enum OnDeviceSpeakerDiarizer {
    /// Upper bound on distinct speakers one run may emit.
    ///
    /// The silhouette already picks the best k on its own, so this is only a
    /// ceiling — raising it never forces a split. The real ceiling is
    /// presentation, not acoustics: `anchoredSpeakerIDMapping` allocates ids
    /// from `0..<maximumSpeakerCount` and every emitted id has to resolve to a
    /// `SpeakerPresentation` slot, otherwise the row badge falls back to the
    /// unassigned `--` chrome and `SRTSpeakerColorCodec` writes the line with no
    /// color at all (the speaker would not survive an SRT round trip).
    /// `speakerCapIsBoundedByPresentationSlots()` pins that invariant.
    ///
    /// 2026-07-29 measurement (Debug, iPad Pro 13 M5 simulator, synthetic
    /// round-robin voices over a ducked music bed, purity = share of a true
    /// voice's rows landing on one assigned speaker, so purity < 1 means a
    /// single voice was over-split):
    ///
    ///   1 voice  -> 1 speaker, rejected, purity 1.000 at every cap 2…8
    ///   2 voices -> 1 at cap 2/3, **2 from cap 4 up**, purity 1.000
    ///   3 voices -> 2 at cap 3…6, 3 at cap 8, purity 1.000
    ///   4 voices -> 2 at cap 2…5, 3 at cap 6/8, purity 1.000
    ///   5 voices -> 3 at cap 4, 4 at cap 5/6, 5 at cap 8 with purity 0.900
    ///   6 voices -> 3 at cap 4, 4 at cap 5…8, purity 1.000
    ///
    /// So the cap never invents speakers for single-voice audio, and the first
    /// over-split of one voice only appears at cap 8. Clustering cost over
    /// 1,200 windows (a 10-minute video) grew 1.37 s (cap 2), 2.65 s (cap 3),
    /// 3.95 s (cap 4), 5.72 s (cap 5), 8.00 s (cap 6), 12.93 s (cap 8) and is
    /// linear in window count, so cap 4 adds about half of cap 3's clustering
    /// stage while cap 8 is roughly five times it.
    ///
    /// 4 is therefore the free move: `SpeakerPresentation.slots` already ships
    /// four contrast-audited colors, the SRT color map already round-trips all
    /// four, and the row picker already lists all four. Going past 4 is an
    /// owner decision, not a tuning change — it needs new slot colors with
    /// white-mode chrome variants and a denser badge picker.
    static let maximumSpeakerCount = 4
    static let frameHopSeconds: TimeInterval = 0.1
    static let analysisWindowSeconds: TimeInterval = 1.5
    static let analysisWindowHopSeconds: TimeInterval = 0.5
    /// Confident-band gate. Kept as an alias so existing call sites and logs
    /// keep naming one number; the full three-way rule lives in
    /// `SpeakerDiarizationSeparationPolicy`.
    static var minimumAcceptedClusterScore: Double {
        SpeakerDiarizationSeparationPolicy.confidentClusterScore
    }
    static let acousticVADFrameMilliseconds = 20
    static let minimumAcousticSpeechFraction = 0.25
    private static let acousticVADLock = NSLock()
    /// Cosine floor for accepting a remembered voice as this cluster's speaker.
    /// Standardization centres each run on its own mean. Measured on the
    /// two-voice reversed-order fixture with speech-window clustering: the
    /// correct pairing lands near +0.5, the wrong pairing near -0.5, and an
    /// unrelated voice near 0 — this floor sits between "unrelated" and
    /// "match". (Whole-timeline clustering used to spread the same gap to
    /// roughly ±0.7, which is why the old floor was 0.55.)
    static let minimumReidentificationSimilarity = 0.35

    private struct TimedFeatureVector {
        let start: TimeInterval
        let end: TimeInterval
        let vector: [Double]
    }

    static func analyze(
        audio: SpeakerDiarizationAudio,
        subtitles: [SubtitleSegment],
        maximumSpeakers: Int = maximumSpeakerCount,
        learnedProfiles: SpeakerVoiceProfileLibrary = .empty,
        previousRunSubtitleIDs: Set<UUID> = [],
        onProgress: (@Sendable (Double) -> Void)? = nil
    ) async throws -> SpeakerDiarizationAnalysisResult {
        let candidates = subtitles
            .filter {
                !$0.isGap
                    && $0.end > $0.start
                    && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .sorted {
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.end < $1.end
            }
        guard !candidates.isEmpty else {
            throw SpeakerDiarizationError.noAnalyzableSubtitles
        }
        guard !audio.samples.isEmpty, audio.sampleRate > 0 else {
            throw SpeakerDiarizationError.noAudioTrack
        }
        let resolvedMaximumSpeakerCount = min(
            maximumSpeakerCount,
            max(1, maximumSpeakers)
        )
        // A one-speaker limit is an explicit owner instruction, not an
        // uncertain clustering fallback. It needs no model work: every valid
        // subtitle is Speaker 1 and the result is safe to publish.
        if resolvedMaximumSpeakerCount == 1 {
            onProgress?(1)
            return singleSpeakerResult(
                for: candidates,
                separationConfidence: .confident
            )
        }

        let frameFeatures = try await timelineFrameFeatures(
            samples: audio.samples,
            sampleRate: audio.sampleRate,
            onProgress: { fraction in
                onProgress?(fraction * 0.7)
            }
        )
        guard !frameFeatures.isEmpty else {
            return singleSpeakerResult(for: candidates)
        }

        let windows = try await timedFeatureWindows(
            frameFeatures: frameFeatures,
            audioDuration: audio.duration,
            onProgress: { fraction in
                onProgress?(0.7 + (fraction * 0.15))
            }
        )
        guard !windows.isEmpty else {
            return singleSpeakerResult(for: candidates)
        }

        // Session F3AE1C31 proved subtitle overlap is not speech detection:
        // 3,363 / 3,384 windows passed on a nearly continuous subtitle track,
        // K2 stayed at 0.1035, and the rejected result still overwrote 644 rows
        // with S1. Gate with the existing BSD WebRTC VAD so duration and
        // background audio cannot outvote voice identity.
        let subtitleWindows = windowsOverlappingSubtitles(
            windows,
            candidates: candidates
        )
        let speechMask = acousticSpeechMask(
            samples: audio.samples,
            sampleRate: audio.sampleRate
        )
        let speechWindows = speechMask.map {
            windowsPassingAcousticSpeech(subtitleWindows, mask: $0)
        } ?? subtitleWindows
        let acousticallyGatedWindows = speechWindows.isEmpty
            ? subtitleWindows
            : speechWindows
        let analysisWindows = acousticallyGatedWindows
        let rawVectors = analysisWindows.map(\.vector)
        let statistics = standardizationStatistics(rawVectors)
        let normalized = standardizedUnitVectors(rawVectors)
        let cluster = bestCluster(
            vectors: normalized,
            maximumSpeakers: resolvedMaximumSpeakerCount
        )
        var labels = smooth(labels: cluster.labels)
        labels = stableFirstAppearanceLabels(labels)
        let clusterCentroids = rawCentroidsByLabel(windows: analysisWindows, labels: labels)
        // Remembered voices only fill labels the in-video subtitle anchors did not
        // claim: an assignment the owner already made outranks anything learned.
        let learnedIDByLabel = reidentifiedSpeakerIDByLabel(
            clusterCentroids: clusterCentroids,
            statistics: statistics,
            profiles: learnedProfiles
        )
        // Presentation slots are chronological for every automatic pass: the
        // first new voice is S1, the next is S2, regardless of a clusterer's
        // internal label or a remembered voice's slot in another video.
        // Learned identity is still resolved below for profile maintenance and
        // diagnostics, but it must not reorder the visible S1…S4 labels.
        let speakerIDByLabel = anchoredSpeakerIDMapping(
            windows: analysisWindows,
            labels: labels,
            // Automatic presentation numbering is always chronological. A
            // manual/imported S3 on an old row must not make the first voice of
            // this run start at S3.
            subtitles: [],
            learnedSpeakerIDByLabel: [:]
        )
        let assignmentLabels = candidates.map { segment in
            speakerLabel(
                start: segment.start,
                end: segment.end,
                windows: analysisWindows,
                labels: labels
            )
        }
        let assignments = zip(candidates, assignmentLabels).map { pair in
            let (segment, label) = pair
            let speakerID = speakerIDByLabel[label] ?? label
            return SpeakerDiarizationAssignment(
                segmentID: segment.id,
                speakerID: String(format: "%02d", speakerID)
            )
        }
        let speakerCount = max(1, Set(assignments.map(\.speakerID)).count)
        // Voice-learning storage keeps its identity mapping separate from the
        // chronological presentation mapping. This preserves useful cross-run
        // matching without changing which encountered voice is shown as S1.
        let profileSpeakerIDByLabel = anchoredSpeakerIDMapping(
            windows: analysisWindows,
            labels: labels,
            subtitles: candidates.filter { !previousRunSubtitleIDs.contains($0.id) },
            learnedSpeakerIDByLabel: learnedIDByLabel
        )
        let assignedProfileSpeakerIDs = Set(assignmentLabels.map { label in
            String(format: "%02d", profileSpeakerIDByLabel[label] ?? label)
        })
        let observations = learnedObservations(
            clusterCentroids: clusterCentroids,
            speakerIDByLabel: profileSpeakerIDByLabel,
            assignedSpeakerIDs: assignedProfileSpeakerIDs
        )
        let assignedLabelSet = Set(assignmentLabels)
        let reidentifiedCount = learnedIDByLabel.keys.filter {
            assignedLabelSet.contains($0)
        }.count
        onProgress?(1)
        return SpeakerDiarizationAnalysisResult(
            assignments: assignments,
            speakerCount: speakerCount,
            clusterScore: cluster.score,
            analyzedSegmentCount: assignments.count,
            learnedObservations: observations,
            reidentifiedSpeakerCount: reidentifiedCount,
            clusterScoreByCount: cluster.scoreByCount,
            analyzedWindowCount: windows.count,
            subtitleWindowCount: subtitleWindows.count,
            speechWindowCount: speechWindows.count,
            separationConfidence: speakerCount > 1 ? cluster.confidence : .indeterminate,
            selectedClusterCount: cluster.clusterCount,
            minorityWindowShare: cluster.minorityWindowShare
        )
    }

    static func frameFeatureVector(_ samples: ArraySlice<Int16>) -> [Double]? {
        guard samples.count >= 64 else { return nil }
        let stride = max(1, samples.count / 400)
        var values: [Double] = []
        values.reserveCapacity((samples.count + stride - 1) / stride)
        var index = samples.startIndex
        while index < samples.endIndex {
            values.append(Double(samples[index]) / Double(Int16.max))
            index += stride
        }
        guard values.count >= 48 else { return nil }

        var energy = 0.0
        var absolute = 0.0
        var peak = 0.0
        var zeroCrossings = 0
        for sampleIndex in values.indices {
            let value = values[sampleIndex]
            energy += value * value
            absolute += abs(value)
            peak = max(peak, abs(value))
            if sampleIndex > 0,
               (value >= 0) != (values[sampleIndex - 1] >= 0) {
                zeroCrossings += 1
            }
        }
        let rms = sqrt(energy / Double(values.count))
        guard rms > 0.000_01 else { return nil }
        let meanAbsolute = absolute / Double(values.count)
        var features: [Double] = [
            log(max(rms, 0.000_01)),
            meanAbsolute / rms,
            peak / rms,
            Double(zeroCrossings) / Double(max(1, values.count - 1))
        ]

        for lag in [1, 2, 4, 8] {
            var differenceEnergy = 0.0
            for sampleIndex in lag..<values.count {
                let delta = values[sampleIndex] - values[sampleIndex - lag]
                differenceEnergy += delta * delta
            }
            features.append(
                sqrt(differenceEnergy / Double(max(1, values.count - lag))) / rms
            )
        }

        // The downsampled vector spans roughly 4 kHz. These lags cover the
        // principal adult/child voice pitch range without identifying a person.
        for lag in [8, 10, 13, 16, 20, 25, 32, 40, 50] where lag < values.count / 2 {
            var numerator = 0.0
            var leftEnergy = 0.0
            var rightEnergy = 0.0
            for sampleIndex in lag..<values.count {
                let left = values[sampleIndex]
                let right = values[sampleIndex - lag]
                numerator += left * right
                leftEnergy += left * left
                rightEnergy += right * right
            }
            let denominator = sqrt(leftEnergy * rightEnergy)
            features.append(denominator > 0.000_000_1 ? numerator / denominator : 0)
        }
        return features
    }

    static func clusterForTesting(
        vectors: [[Double]],
        maximumSpeakers: Int = maximumSpeakerCount
    ) -> (
        labels: [Int],
        score: Double,
        confidence: SpeakerDiarizationSeparationConfidence,
        minorityWindowShare: Double
    ) {
        let cluster = bestCluster(
            vectors: standardizedUnitVectors(vectors),
            maximumSpeakers: maximumSpeakers
        )
        return (
            stableFirstAppearanceLabels(smooth(labels: cluster.labels)),
            cluster.score,
            cluster.confidence,
            cluster.minorityWindowShare
        )
    }

    /// Largest-accumulated-overlap label for a subtitle span. Shared by every
    /// engine so a second backend cannot drift from the first engine's
    /// subtitle-attribution rule.
    static func speakerLabel(
        start: TimeInterval,
        end: TimeInterval,
        labeledWindows windows: [(start: TimeInterval, end: TimeInterval, label: Int)]
    ) -> Int {
        let timed = windows.map {
            TimedFeatureVector(start: $0.start, end: $0.end, vector: [Double($0.label)])
        }
        return speakerLabel(
            start: start,
            end: end,
            windows: timed,
            labels: windows.map(\.label)
        )
    }

    /// Existing-assignment anchoring, then first-appearance order. Shared by
    /// every engine for the same reason as `speakerLabel`.
    ///
    /// `ignoringSubtitleIDs` is how a re-run overwrites instead of merging: rows
    /// whose current speaker was written by the previous automatic run carry no
    /// anchor authority, so one bad run cannot pin the next run's slot numbers.
    /// A manual or imported assignment still anchors.
    static func anchoredSpeakerIDMapping(
        labeledWindows windows: [(start: TimeInterval, end: TimeInterval, label: Int)],
        subtitles: [SubtitleSegment],
        ignoringSubtitleIDs: Set<UUID> = []
    ) -> [Int: Int] {
        let timed = windows.map {
            TimedFeatureVector(start: $0.start, end: $0.end, vector: [Double($0.label)])
        }
        return anchoredSpeakerIDMapping(
            windows: timed,
            labels: windows.map(\.label),
            subtitles: subtitles.filter { !ignoringSubtitleIDs.contains($0.id) }
        )
    }

    /// Minimum share of the caption that two speakers must be measured talking
    /// over each other before the caption is attributed to both.
    static let minimumSimultaneousSpeechShare = 0.2

    /// Labels that overlap `primaryLabel` *in time* inside `[start, end]`,
    /// strongest first.
    ///
    /// `overlappingWindows` must come from an engine that emits concurrent
    /// speaker spans (FluidAudio with exclusive post-processing turned off).
    /// Passing exclusive windows here can only return `[]`, because two
    /// non-overlapping spans have no simultaneous duration.
    static func coSpeakerLabels(
        start: TimeInterval,
        end: TimeInterval,
        primaryLabel: Int,
        overlappingWindows windows: [(start: TimeInterval, end: TimeInterval, label: Int)],
        maximumCoSpeakers: Int = maximumSpeakerCount - 1
    ) -> [Int] {
        let captionDuration = max(0, end - start)
        guard captionDuration > 0, maximumCoSpeakers > 0 else { return [] }
        let clipped = windows.compactMap {
            (label: $0.label, lower: max(start, $0.start), upper: min(end, $0.end))
        }.filter { $0.upper > $0.lower }
        let primarySpans = clipped.filter { $0.label == primaryLabel }
        guard !primarySpans.isEmpty else { return [] }

        var simultaneousByLabel: [Int: TimeInterval] = [:]
        for span in clipped where span.label != primaryLabel {
            for primary in primarySpans {
                let overlap = min(span.upper, primary.upper) - max(span.lower, primary.lower)
                if overlap > 0 {
                    simultaneousByLabel[span.label, default: 0] += overlap
                }
            }
        }
        return simultaneousByLabel
            .filter { $0.value / captionDuration >= minimumSimultaneousSpeechShare }
            .sorted {
                if $0.value != $1.value { return $0.value > $1.value }
                return $0.key < $1.key
            }
            .prefix(maximumCoSpeakers)
            .map(\.key)
    }

    private static func timelineFrameFeatures(
        samples: [Int16],
        sampleRate: Int,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> [[Double]?] {
        let hop = max(1, Int((Double(sampleRate) * frameHopSeconds).rounded()))
        let window = max(hop, Int((Double(sampleRate) * 0.08).rounded()))
        let frameCount = max(1, ((samples.count - 1) / hop) + 1)
        var features: [[Double]?] = []
        features.reserveCapacity(frameCount)
        for frameIndex in 0..<frameCount {
            if Task.isCancelled { throw SpeakerDiarizationError.cancelled }
            let start = frameIndex * hop
            let end = min(samples.count, start + window)
            features.append(start < end ? frameFeatureVector(samples[start..<end]) : nil)
            if frameIndex.isMultiple(of: 128) {
                onProgress?(Double(frameIndex + 1) / Double(frameCount))
                await Task.yield()
            }
        }
        onProgress?(1)
        return features
    }

    private static func timedFeatureWindows(
        frameFeatures: [[Double]?],
        audioDuration: TimeInterval,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> [TimedFeatureVector] {
        let availableDuration = min(
            max(0, audioDuration),
            Double(frameFeatures.count) * frameHopSeconds
        )
        guard availableDuration > 0 else { return [] }
        let windowCount = max(
            1,
            Int(ceil(max(0, availableDuration - analysisWindowSeconds)
                / analysisWindowHopSeconds)) + 1
        )
        var windows: [TimedFeatureVector] = []
        windows.reserveCapacity(windowCount)
        for index in 0..<windowCount {
            if Task.isCancelled { throw SpeakerDiarizationError.cancelled }
            let start = Double(index) * analysisWindowHopSeconds
            let end = min(availableDuration, start + analysisWindowSeconds)
            if let vector = pooledFeatureVector(
                start: start,
                end: end,
                frameFeatures: frameFeatures
            ) {
                windows.append(
                    TimedFeatureVector(start: start, end: end, vector: vector)
                )
            }
            if index.isMultiple(of: 64) {
                onProgress?(Double(index + 1) / Double(windowCount))
                await Task.yield()
            }
        }
        onProgress?(1)
        return windows
    }

    private static func pooledFeatureVector(
        start: TimeInterval,
        end: TimeInterval,
        frameFeatures: [[Double]?]
    ) -> [Double]? {
        guard end > start, !frameFeatures.isEmpty else { return nil }
        let firstFrame = max(0, Int((start / frameHopSeconds).rounded(.down)))
        let lastFrame = min(
            frameFeatures.count - 1,
            Int((end / frameHopSeconds).rounded(.up))
        )
        guard firstFrame <= lastFrame else { return nil }
        let selected = frameFeatures[firstFrame...lastFrame].compactMap { $0 }
        guard let first = selected.first, !first.isEmpty else { return nil }
        let dimension = first.count
        var means = Array(repeating: 0.0, count: dimension)
        var squares = Array(repeating: 0.0, count: dimension)
        var count = 0
        for vector in selected where vector.count == dimension {
            count += 1
            for index in 0..<dimension {
                means[index] += vector[index]
                squares[index] += vector[index] * vector[index]
            }
        }
        guard count > 0 else { return nil }
        let divisor = Double(count)
        for index in 0..<dimension {
            means[index] /= divisor
            squares[index] = sqrt(max(0, (squares[index] / divisor) - means[index] * means[index]))
        }
        return means + squares
    }

    /// The subtitle-overlapping subset of the timeline windows, via one merged
    /// interval sweep over the (already start-sorted) candidates. Windows and
    /// intervals are both time-ordered, so this is a single two-pointer pass.
    private static func windowsOverlappingSubtitles(
        _ windows: [TimedFeatureVector],
        candidates: [SubtitleSegment]
    ) -> [TimedFeatureVector] {
        guard !candidates.isEmpty else { return windows }
        var mergedIntervals: [(start: TimeInterval, end: TimeInterval)] = []
        mergedIntervals.reserveCapacity(candidates.count)
        for segment in candidates {
            if let last = mergedIntervals.last, segment.start <= last.end {
                mergedIntervals[mergedIntervals.count - 1].end = max(last.end, segment.end)
            } else {
                mergedIntervals.append((segment.start, segment.end))
            }
        }
        var intervalIndex = 0
        return windows.filter { window in
            while intervalIndex < mergedIntervals.count,
                  mergedIntervals[intervalIndex].end <= window.start {
                intervalIndex += 1
            }
            guard intervalIndex < mergedIntervals.count else { return false }
            return mergedIntervals[intervalIndex].start < window.end
        }
    }

    private struct AcousticSpeechMask {
        let frameSeconds: TimeInterval
        let prefixSpeechCounts: [Int]

        func speechFraction(start: TimeInterval, end: TimeInterval) -> Double {
            guard end > start, prefixSpeechCounts.count > 1 else { return 0 }
            let frameCount = prefixSpeechCounts.count - 1
            let first = min(
                frameCount,
                max(0, Int((start / frameSeconds).rounded(.down)))
            )
            let upper = min(
                frameCount,
                max(first + 1, Int((end / frameSeconds).rounded(.up)))
            )
            guard upper > first else { return 0 }
            let speechCount = prefixSpeechCounts[upper] - prefixSpeechCounts[first]
            return Double(speechCount) / Double(upper - first)
        }
    }

    /// Direct fixed-frame WebRTC VAD pass. The source audio is already 16 kHz
    /// mono Int16, so this is one allocation for the prefix table and no
    /// per-frame sample copies.
    private static func acousticSpeechMask(
        samples: [Int16],
        sampleRate: Int
    ) -> AcousticSpeechMask? {
        guard VoiceInputWebRTCVADBackend.supportedSampleRates.contains(sampleRate),
              !samples.isEmpty else {
            return nil
        }
        let frameSampleCount = max(
            1,
            (sampleRate * acousticVADFrameMilliseconds) / 1_000
        )
        let frameCount = samples.count / frameSampleCount
        guard frameCount > 0 else { return nil }

        // Swift Testing and app subsystems may exercise separate WebRTC VAD
        // handles concurrently. Serialize this offline batch pass so any
        // backend-global scratch state cannot cross-contaminate a diarization
        // decision. Live microphone VAD remains independent.
        acousticVADLock.lock()
        defer { acousticVADLock.unlock() }
        guard let handle = AISSVoiceInputWebRTCVADCreate(
            Int32(sampleRate),
            Int32(VoiceInputWebRTCVADBackend.defaultMode)
        ) else {
            return nil
        }
        defer { AISSVoiceInputWebRTCVADDestroy(handle) }

        var prefix = Array(repeating: 0, count: frameCount + 1)
        let completed = samples.withUnsafeBufferPointer { buffer -> Bool in
            guard let baseAddress = buffer.baseAddress else { return false }
            for frameIndex in 0..<frameCount {
                let result = AISSVoiceInputWebRTCVADProcess(
                    handle,
                    baseAddress.advanced(by: frameIndex * frameSampleCount),
                    frameSampleCount
                )
                guard result >= 0 else { return false }
                prefix[frameIndex + 1] = prefix[frameIndex] + (result > 0 ? 1 : 0)
            }
            return true
        }
        guard completed else { return nil }
        return AcousticSpeechMask(
            frameSeconds: Double(frameSampleCount) / Double(sampleRate),
            prefixSpeechCounts: prefix
        )
    }

    private static func windowsPassingAcousticSpeech(
        _ windows: [TimedFeatureVector],
        mask: AcousticSpeechMask
    ) -> [TimedFeatureVector] {
        windows.filter {
            mask.speechFraction(start: $0.start, end: $0.end)
                >= minimumAcousticSpeechFraction
        }
    }

    private static func speakerLabel(
        start: TimeInterval,
        end: TimeInterval,
        windows: [TimedFeatureVector],
        labels: [Int]
    ) -> Int {
        guard !windows.isEmpty, windows.count == labels.count else { return 0 }
        let rangeEnd = max(start, end)
        var overlapByLabel: [Int: TimeInterval] = [:]
        for (index, window) in windows.enumerated() {
            let overlap = min(rangeEnd, window.end) - max(start, window.start)
            if overlap > 0 {
                overlapByLabel[labels[index], default: 0] += overlap
            }
        }
        if let best = overlapByLabel.max(by: { left, right in
            if left.value != right.value { return left.value < right.value }
            return left.key > right.key
        }) {
            return best.key
        }

        let midpoint = start + ((rangeEnd - start) * 0.5)
        return windows.indices.min(by: { left, right in
            let leftMidpoint = windows[left].start
                + ((windows[left].end - windows[left].start) * 0.5)
            let rightMidpoint = windows[right].start
                + ((windows[right].end - windows[right].start) * 0.5)
            return abs(midpoint - leftMidpoint) < abs(midpoint - rightMidpoint)
        }).map { labels[$0] } ?? 0
    }

    /// Raw (pre-standardization) mean vector and window count per cluster label.
    /// Raw is deliberate: it is the only representation that stays meaningful
    /// after this run's statistics are gone. See `SpeakerVoiceProfileLibrary`.
    private static func rawCentroidsByLabel(
        windows: [TimedFeatureVector],
        labels: [Int]
    ) -> [Int: SpeakerVoiceObservation] {
        guard windows.count == labels.count else { return [:] }
        var sums: [Int: [Double]] = [:]
        var counts: [Int: Int] = [:]
        for (index, window) in windows.enumerated() {
            let label = labels[index]
            guard !window.vector.isEmpty else { continue }
            if var running = sums[label] {
                guard running.count == window.vector.count else { continue }
                for dimension in running.indices { running[dimension] += window.vector[dimension] }
                sums[label] = running
                counts[label, default: 0] += 1
            } else {
                sums[label] = window.vector
                counts[label] = 1
            }
        }
        var centroids: [Int: SpeakerVoiceObservation] = [:]
        for (label, sum) in sums {
            let count = counts[label] ?? 0
            guard count > 0 else { continue }
            centroids[label] = SpeakerVoiceObservation(
                centroid: sum.map { $0 / Double(count) },
                windowCount: count
            )
        }
        return centroids
    }

    /// Matches this run's clusters against remembered voices.
    ///
    /// Both sides go through the identical transform — raw centroid, then this
    /// run's standardization, then unit length — so the cosine is computed inside
    /// one space. Greedy descending similarity keeps the pairing one-to-one, and
    /// `minimumReidentificationSimilarity` means an unfamiliar voice stays
    /// unmatched instead of stealing a remembered speaker's number.
    private static func reidentifiedSpeakerIDByLabel(
        clusterCentroids: [Int: SpeakerVoiceObservation],
        statistics: StandardizationStatistics?,
        profiles: SpeakerVoiceProfileLibrary
    ) -> [Int: Int] {
        guard let statistics, !clusterCentroids.isEmpty else { return [:] }
        let candidates = profiles.matchableProfiles(dimension: statistics.dimension)
        guard !candidates.isEmpty else { return [:] }

        var scored: [(label: Int, speakerID: Int, similarity: Double)] = []
        for (label, observation) in clusterCentroids {
            guard let liveVector = standardizedUnitVector(
                observation.centroid,
                statistics: statistics
            ) else { continue }
            for profile in candidates {
                guard let speakerID = Int(profile.speakerID),
                      (0..<maximumSpeakerCount).contains(speakerID),
                      let rememberedVector = standardizedUnitVector(
                          profile.centroid,
                          statistics: statistics
                      ) else { continue }
                let similarity = cosineSimilarity(liveVector, rememberedVector)
                guard similarity >= minimumReidentificationSimilarity else { continue }
                scored.append((label, speakerID, similarity))
            }
        }

        let ranked = scored.sorted {
            if $0.similarity != $1.similarity { return $0.similarity > $1.similarity }
            if $0.label != $1.label { return $0.label < $1.label }
            return $0.speakerID < $1.speakerID
        }
        var mapping: [Int: Int] = [:]
        var usedSpeakerIDs: Set<Int> = []
        for entry in ranked
        where mapping[entry.label] == nil && !usedSpeakerIDs.contains(entry.speakerID) {
            mapping[entry.label] = entry.speakerID
            usedSpeakerIDs.insert(entry.speakerID)
        }
        return mapping
    }

    private static func learnedObservations(
        clusterCentroids: [Int: SpeakerVoiceObservation],
        speakerIDByLabel: [Int: Int],
        assignedSpeakerIDs: Set<String>
    ) -> [String: SpeakerVoiceObservation] {
        var observations: [String: SpeakerVoiceObservation] = [:]
        for (label, observation) in clusterCentroids.sorted(by: { $0.key < $1.key }) {
            let speakerID = String(format: "%02d", speakerIDByLabel[label] ?? label)
            // Only remember voices that actually reached a subtitle, so a cluster
            // covering pure background audio never becomes a "speaker".
            guard assignedSpeakerIDs.contains(speakerID),
                  observation.isUsable else { continue }
            if let existing = observations[speakerID],
               existing.windowCount >= observation.windowCount {
                continue
            }
            observations[speakerID] = observation
        }
        return observations
    }

    private static func cosineSimilarity(_ left: [Double], _ right: [Double]) -> Double {
        guard left.count == right.count, !left.isEmpty else { return -1 }
        var dot = 0.0
        var leftNorm = 0.0
        var rightNorm = 0.0
        for index in left.indices {
            dot += left[index] * right[index]
            leftNorm += left[index] * left[index]
            rightNorm += right[index] * right[index]
        }
        let denominator = sqrt(leftNorm * rightNorm)
        guard denominator > 0.000_000_1 else { return -1 }
        return dot / denominator
    }

    private static func anchoredSpeakerIDMapping(
        windows: [TimedFeatureVector],
        labels: [Int],
        subtitles: [SubtitleSegment],
        learnedSpeakerIDByLabel: [Int: Int] = [:]
    ) -> [Int: Int] {
        guard windows.count == labels.count else { return [:] }
        var overlapByPair: [LabelSpeakerPair: TimeInterval] = [:]
        for subtitle in subtitles {
            guard let normalized = SpeakerPresentation.normalizedID(subtitle.speaker),
                  let speakerID = Int(normalized),
                  (0..<maximumSpeakerCount).contains(speakerID) else {
                continue
            }
            for (index, window) in windows.enumerated() {
                let overlap = min(subtitle.end, window.end)
                    - max(subtitle.start, window.start)
                if overlap > 0 {
                    let pair = LabelSpeakerPair(label: labels[index], speakerID: speakerID)
                    overlapByPair[pair, default: 0] += overlap
                }
            }
        }

        var mapping: [Int: Int] = [:]
        var usedSpeakerIDs: Set<Int> = []
        let rankedPairs = overlapByPair.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            if $0.key.label != $1.key.label { return $0.key.label < $1.key.label }
            return $0.key.speakerID < $1.key.speakerID
        }
        for (pair, _) in rankedPairs
        where mapping[pair.label] == nil && !usedSpeakerIDs.contains(pair.speakerID) {
            mapping[pair.label] = pair.speakerID
            usedSpeakerIDs.insert(pair.speakerID)
        }

        // Priority order, strongest first: an existing in-video speaker assignment,
        // then a remembered voice (화자학습), then first-appearance order. Without
        // stored profiles the middle step is empty and this behaves exactly as
        // before.
        for label in labels where mapping[label] == nil {
            guard let learned = learnedSpeakerIDByLabel[label],
                  !usedSpeakerIDs.contains(learned) else { continue }
            mapping[label] = learned
            usedSpeakerIDs.insert(learned)
        }

        var remainingSpeakerIDs = (0..<maximumSpeakerCount).filter {
            !usedSpeakerIDs.contains($0)
        }
        for label in labels where mapping[label] == nil {
            let next = remainingSpeakerIDs.isEmpty
                ? (usedSpeakerIDs.max() ?? -1) + 1
                : remainingSpeakerIDs.removeFirst()
            mapping[label] = next
            usedSpeakerIDs.insert(next)
        }
        return mapping
    }

    private struct LabelSpeakerPair: Hashable {
        let label: Int
        let speakerID: Int
    }

    /// The per-run centering/scaling that `standardizedUnitVectors` applies.
    ///
    /// Exposed so speaker learning can push a *stored* raw centroid through the
    /// exact same transform as this run's vectors. Comparing a remembered voice
    /// to a live cluster is only meaningful inside one shared space, and this run
    /// defines that space.
    private struct StandardizationStatistics {
        let dimension: Int
        let means: [Double]
        let deviations: [Double]
    }

    private static func standardizationStatistics(
        _ vectors: [[Double]]
    ) -> StandardizationStatistics? {
        guard let first = vectors.first, !first.isEmpty else { return nil }
        let dimension = first.count
        let compatible = vectors.filter { $0.count == dimension }
        guard !compatible.isEmpty else { return nil }
        var means = Array(repeating: 0.0, count: dimension)
        for vector in compatible {
            for index in 0..<dimension { means[index] += vector[index] }
        }
        for index in 0..<dimension { means[index] /= Double(compatible.count) }
        var deviations = Array(repeating: 0.0, count: dimension)
        for vector in compatible {
            for index in 0..<dimension {
                let delta = vector[index] - means[index]
                deviations[index] += delta * delta
            }
        }
        for index in 0..<dimension {
            deviations[index] = max(0.000_1, sqrt(deviations[index] / Double(compatible.count)))
        }
        return StandardizationStatistics(
            dimension: dimension,
            means: means,
            deviations: deviations
        )
    }

    private static func standardizedUnitVector(
        _ vector: [Double],
        statistics: StandardizationStatistics
    ) -> [Double]? {
        guard vector.count == statistics.dimension else { return nil }
        var normalized = (0..<statistics.dimension).map {
            (vector[$0] - statistics.means[$0]) / statistics.deviations[$0]
        }
        let norm = sqrt(normalized.reduce(0) { $0 + $1 * $1 })
        if norm > 0.000_001 {
            for index in normalized.indices { normalized[index] /= norm }
        }
        return normalized
    }

    private static func standardizedUnitVectors(_ vectors: [[Double]]) -> [[Double]] {
        guard let first = vectors.first, !first.isEmpty else { return vectors }
        guard let statistics = standardizationStatistics(vectors) else { return [] }
        return vectors
            .filter { $0.count == statistics.dimension }
            .compactMap { standardizedUnitVector($0, statistics: statistics) }
    }

    private struct ClusterResult {
        let labels: [Int]
        let score: Double
        let scoreByCount: [Int: Double]
        let clusterCount: Int
        let minorityWindowShare: Double
        let confidence: SpeakerDiarizationSeparationConfidence
    }

    private static func bestCluster(
        vectors: [[Double]],
        maximumSpeakers: Int
    ) -> ClusterResult {
        guard vectors.count >= 4,
              maximumSpeakers >= 2 else {
            return ClusterResult(
                labels: Array(repeating: 0, count: vectors.count),
                score: 0,
                scoreByCount: [:],
                clusterCount: 0,
                minorityWindowShare: 0,
                confidence: .indeterminate
            )
        }
        // The caller's cap is authoritative. A second hardcoded ceiling here
        // used to silently pin every run to 3 even when the caller asked for
        // more, which made `maximumSpeakerCount` look like a knob it was not.
        let maximum = min(maximumSpeakers, max(1, vectors.count / 2))
        var scoreByCount: [Int: Double] = [:]
        var best: (labels: [Int], score: Double, count: Int)?
        for count in 2...maximum {
            let labels = kMeans(vectors: vectors, clusterCount: count)
            guard Set(labels).count == count else { continue }
            let score = silhouetteScore(vectors: vectors, labels: labels)
            scoreByCount[count] = score
            if best == nil || score > (best?.score ?? -.infinity) {
                best = (labels, score, count)
            }
        }
        guard let best else {
            return ClusterResult(
                labels: Array(repeating: 0, count: vectors.count),
                score: 0,
                scoreByCount: scoreByCount,
                clusterCount: 0,
                minorityWindowShare: 0,
                confidence: .indeterminate
            )
        }
        // Best-effort: the winning k is kept unless the policy calls it garbage.
        let minorityShare = SpeakerDiarizationSeparationPolicy
            .minorityWindowShare(labels: best.labels)
        let confidence = SpeakerDiarizationSeparationPolicy.confidence(
            clusterScore: best.score,
            clusterCount: best.count,
            minorityWindowShare: minorityShare
        )
        return ClusterResult(
            labels: confidence == .indeterminate
                ? Array(repeating: 0, count: vectors.count)
                : best.labels,
            score: best.score,
            scoreByCount: scoreByCount,
            clusterCount: best.count,
            minorityWindowShare: minorityShare,
            confidence: confidence
        )
    }

    private static func kMeans(vectors: [[Double]], clusterCount: Int) -> [Int] {
        guard let first = vectors.first else { return [] }
        var centroids: [[Double]] = [first]
        while centroids.count < clusterCount {
            let next = vectors.max { left, right in
                minimumSquaredDistance(left, centroids) < minimumSquaredDistance(right, centroids)
            } ?? first
            centroids.append(next)
        }
        var labels = Array(repeating: 0, count: vectors.count)
        for _ in 0..<30 {
            let nextLabels = vectors.map { vector in
                centroids.indices.min {
                    squaredDistance(vector, centroids[$0]) < squaredDistance(vector, centroids[$1])
                } ?? 0
            }
            if nextLabels == labels, !Set(labels).isEmpty { break }
            labels = nextLabels
            for cluster in 0..<clusterCount {
                let members = vectors.enumerated().compactMap { index, vector in
                    labels[index] == cluster ? vector : nil
                }
                if !members.isEmpty {
                    centroids[cluster] = meanVector(members)
                }
            }
        }
        return labels
    }

    private static func silhouetteScore(vectors: [[Double]], labels: [Int]) -> Double {
        guard vectors.count == labels.count, vectors.count > 2 else { return 0 }
        let clusters = Dictionary(grouping: vectors.indices, by: { labels[$0] })
        guard clusters.count > 1 else { return 0 }
        let sampledIndices: [Int]
        if vectors.count <= 320 {
            sampledIndices = Array(vectors.indices)
        } else {
            let step = Double(vectors.count - 1) / 319.0
            sampledIndices = (0..<320).map { Int((Double($0) * step).rounded()) }
        }
        var total = 0.0
        for index in sampledIndices {
            let ownLabel = labels[index]
            let ownMembers = (clusters[ownLabel] ?? []).filter { $0 != index }
            let within = ownMembers.isEmpty
                ? 0
                : ownMembers.reduce(0) { $0 + sqrt(squaredDistance(vectors[index], vectors[$1])) }
                    / Double(ownMembers.count)
            var nearestOther = Double.infinity
            for (label, members) in clusters where label != ownLabel && !members.isEmpty {
                let distance = members.reduce(0) {
                    $0 + sqrt(squaredDistance(vectors[index], vectors[$1]))
                } / Double(members.count)
                nearestOther = min(nearestOther, distance)
            }
            let denominator = max(within, nearestOther)
            total += denominator > 0 && nearestOther.isFinite
                ? (nearestOther - within) / denominator
                : 0
        }
        return total / Double(max(1, sampledIndices.count))
    }

    private static func smooth(labels: [Int]) -> [Int] {
        guard labels.count >= 3 else { return labels }
        var smoothed = labels
        for index in 1..<(labels.count - 1) where labels[index - 1] == labels[index + 1] {
            smoothed[index] = labels[index - 1]
        }
        return smoothed
    }

    private static func stableFirstAppearanceLabels(_ labels: [Int]) -> [Int] {
        var mapping: [Int: Int] = [:]
        var next = 0
        return labels.map { label in
            if let mapped = mapping[label] { return mapped }
            defer { next += 1 }
            mapping[label] = next
            return next
        }
    }

    static func singleSpeakerResult(
        for subtitles: [SubtitleSegment],
        separationConfidence: SpeakerDiarizationSeparationConfidence = .indeterminate,
        analyzedWindowCount: Int = 0,
        subtitleWindowCount: Int = 0,
        speechWindowCount: Int = 0
    ) -> SpeakerDiarizationAnalysisResult {
        SpeakerDiarizationAnalysisResult(
            assignments: subtitles.map {
                SpeakerDiarizationAssignment(segmentID: $0.id, speakerID: "00")
            },
            speakerCount: subtitles.isEmpty ? 0 : 1,
            clusterScore: 0,
            analyzedSegmentCount: subtitles.count,
            analyzedWindowCount: analyzedWindowCount,
            subtitleWindowCount: subtitleWindowCount,
            speechWindowCount: speechWindowCount,
            separationConfidence: separationConfidence,
            selectedClusterCount: subtitles.isEmpty ? 0 : 1,
            minorityWindowShare: 0
        )
    }

    private static func meanVector(_ vectors: [[Double]]) -> [Double] {
        guard let first = vectors.first else { return [] }
        var result = Array(repeating: 0.0, count: first.count)
        for vector in vectors where vector.count == result.count {
            for index in result.indices { result[index] += vector[index] }
        }
        for index in result.indices { result[index] /= Double(vectors.count) }
        return result
    }

    private static func minimumSquaredDistance(
        _ vector: [Double],
        _ centroids: [[Double]]
    ) -> Double {
        centroids.map { squaredDistance(vector, $0) }.min() ?? .infinity
    }

    private static func squaredDistance(_ left: [Double], _ right: [Double]) -> Double {
        guard left.count == right.count else { return .infinity }
        return zip(left, right).reduce(0) { partial, pair in
            let delta = pair.0 - pair.1
            return partial + delta * delta
        }
    }
}
