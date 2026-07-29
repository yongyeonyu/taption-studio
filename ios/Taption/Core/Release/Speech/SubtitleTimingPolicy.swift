import Foundation

/// Named constant set for the S2 (timing accuracy) + S3 (split/merge) subtitle
/// post-processing stage.
///
/// Every tunable value in the stage lives here. Nothing in
/// `SubtitleTimingRefinementPipeline`, `SubtitleLinguisticBoundaryAnalyzer` or
/// the packaging splitter is allowed to hardcode a threshold, because the
/// planned S3-L3 personalization layer learns these numbers from the owner's
/// own split/merge edits and has to be able to write a new value in one place.
///
/// What is deliberately **not** here: the L1 packaging constants (CPS, target /
/// hard-max characters, min / max duration, short-gap merge window, line-break
/// suffixes). Those already exist as the vendored, SHA256-pinned
/// `TaptionSubtitlePolicy` bundle surfaced through
/// `WhisperSubtitlePackagingProfile`. Duplicating them here would create a
/// second source of truth for the same rule, so the pipeline takes both a
/// `SubtitleTimingPolicy` (this file, S2 + L2) and a
/// `WhisperSubtitlePackagingProfile` (the pinned bundle, L1).
nonisolated struct SubtitleTimingPolicy: Equatable, Sendable {
    // MARK: S2 ① — WhisperKit word timestamps (DTW)

    /// Whether the decoder is asked for word-level timestamps at all.
    ///
    /// This only expresses intent. The runtime additionally requires the loaded
    /// CoreML text decoder to expose `alignment_heads_weights`
    /// (`TextDecoding.supportsWordTimestamps`); without alignment heads
    /// WhisperKit silently produces no `WordTiming` values, so the runtime
    /// fails closed to segment timings instead of pretending it snapped.
    let requestsWordTimestamps: Bool

    /// A cue edge this close to a word boundary snaps onto it.
    let wordBoundarySnapMaximumSeconds: TimeInterval

    /// DTW word timings below this probability are not used as snap targets.
    /// Low-probability alignments are exactly the ones that drift.
    let wordBoundaryMinimumProbability: Double

    // MARK: S2 ② — VAD speech-edge snapping

    /// A cue edge this close to a VAD speech-range edge snaps onto it.
    /// Deliberately tighter than the word-boundary window: VAD edges are
    /// energy-derived, not lexical, so they are the weaker evidence.
    let speechEdgeSnapMaximumSeconds: TimeInterval

    /// Head-room kept in front of a speech onset when a cue start snaps to it,
    /// so the first phoneme is never clipped by the caption appearing late.
    let speechEdgeLeadInSeconds: TimeInterval

    /// Hold time kept after a speech offset when a cue end snaps to it.
    let speechEdgeLeadOutSeconds: TimeInterval

    // MARK: Shared safety rails

    /// Hard cap on how far any single edge may move across the whole stage.
    /// Recognized timing stays authoritative; this is a refinement, not a
    /// re-timing.
    let maximumEdgeShiftSeconds: TimeInterval

    /// Minimum silence forced between two consecutive cues. `0` keeps abutting
    /// captions abutting, which is what the current pipeline produces.
    let minimumCueSeparationSeconds: TimeInterval

    /// Restore `profile.minDurationSec` when snapping shortened a cue.
    let restoresMinimumDurationAfterSnap: Bool

    /// Clamp back to `profile.hardMaxDurationSec` when snapping lengthened a
    /// cue past it. Never shortens a cue that was already over the cap before
    /// the stage ran.
    let capsMaximumDurationAfterSnap: Bool

    /// Extend a cue that snapping pushed above `profile.maxCPS`, but only into
    /// space that is already free before the next cue.
    let repairsCPSAfterSnap: Bool

    // MARK: S3 L2 — Apple NaturalLanguage split points

    /// Whether sentence/clause boundaries participate in split-point choice.
    let usesLinguisticBoundaries: Bool

    /// A sentence boundary only breaks a line once the current line already
    /// carries this many compact characters.
    let sentenceBoundaryMinimumCompactChars: Int

    /// A clause boundary only breaks a line once the current line already
    /// carries this many compact characters.
    let clauseBoundaryMinimumCompactChars: Int

    /// Never break when doing so would leave a tail shorter than this.
    let linguisticMinimumTailCompactChars: Int

    // MARK: S2 ③ — frame quantization

    /// Whether every produced edge is pushed through the contract 13/14
    /// rounding rule (`FrameClockSync.frame(for:fps:mode:.nearest)` and back).
    /// Quantization additionally requires the caller to supply the timeline
    /// FPS; there is no default frame rate, per the A-1 fail-closed rule.
    let quantizesToFrameGrid: Bool

    // MARK: S3 ④ — adjacent identical-text merge

    /// Whether two neighbouring cues carrying the exact same sentence collapse
    /// into one cue.
    ///
    /// This exists because a decoder that loops repeats one sentence back to
    /// back, and the L1 short-gap merge cannot remove it: L1 refuses as soon as
    /// the pair crosses `merge_maximum_gap_sec`, ends on a strong terminal
    /// suffix, or would double the character budget (an identical pair counts
    /// its text twice there). The rule here is text-first instead of
    /// budget-first, and only ever removes an exact repeat.
    let mergesIdenticalAdjacentText: Bool

    /// Two identical cues merge only when they overlap or are separated by at
    /// most this gap. Farther apart is treated as deliberately repeated speech
    /// ("네, 네") and is never merged.
    let identicalTextMergeMaximumGapSeconds: TimeInterval

    /// Whether the identity comparison folds case. Folding is locale-aware
    /// (`folding(options:locale:)` with the recognition language), so Turkish
    /// dotted/dotless I is not mangled and CJK is unaffected. Nothing else is
    /// folded: punctuation, diacritics and character width stay significant, so
    /// two cues that differ by anything except spacing and case are different
    /// sentences and never merge.
    let identicalTextMergeFoldsCase: Bool

    /// Ships enabled with conservative windows. Both snap windows are far
    /// below the shortest caption the L1 policy can emit (`min_duration_sec`
    /// 0.3s), so a snap can never swallow a neighbouring caption.
    static let shippingDefault = SubtitleTimingPolicy(
        requestsWordTimestamps: true,
        wordBoundarySnapMaximumSeconds: 0.25,
        wordBoundaryMinimumProbability: 0.35,
        speechEdgeSnapMaximumSeconds: 0.20,
        speechEdgeLeadInSeconds: 0.06,
        speechEdgeLeadOutSeconds: 0.12,
        maximumEdgeShiftSeconds: 0.35,
        minimumCueSeparationSeconds: 0,
        restoresMinimumDurationAfterSnap: true,
        capsMaximumDurationAfterSnap: true,
        repairsCPSAfterSnap: true,
        usesLinguisticBoundaries: true,
        sentenceBoundaryMinimumCompactChars: 8,
        clauseBoundaryMinimumCompactChars: 9,
        linguisticMinimumTailCompactChars: 4,
        quantizesToFrameGrid: true,
        mergesIdenticalAdjacentText: true,
        identicalTextMergeMaximumGapSeconds: 1.0,
        identicalTextMergeFoldsCase: true
    )

    /// Everything off. `AISS_SUBTITLE_TIMING_POLICY=0` resolves to this, and so
    /// does every code path that has not opted in.
    static let disabled = SubtitleTimingPolicy(
        requestsWordTimestamps: false,
        wordBoundarySnapMaximumSeconds: 0,
        wordBoundaryMinimumProbability: 1,
        speechEdgeSnapMaximumSeconds: 0,
        speechEdgeLeadInSeconds: 0,
        speechEdgeLeadOutSeconds: 0,
        maximumEdgeShiftSeconds: 0,
        minimumCueSeparationSeconds: 0,
        restoresMinimumDurationAfterSnap: false,
        capsMaximumDurationAfterSnap: false,
        repairsCPSAfterSnap: false,
        usesLinguisticBoundaries: false,
        sentenceBoundaryMinimumCompactChars: .max,
        clauseBoundaryMinimumCompactChars: .max,
        linguisticMinimumTailCompactChars: .max,
        quantizesToFrameGrid: false,
        mergesIdenticalAdjacentText: false,
        identicalTextMergeMaximumGapSeconds: 0,
        identicalTextMergeFoldsCase: false
    )

    /// True when the stage would change anything at all.
    var isActive: Bool {
        self != .disabled
    }

    /// Machine-readable constant table. Pinned by a focused test and attached to
    /// the probe record, so a device log states which constants produced it.
    var automationFields: [String: AutomationLogValue] {
        [
            "requests_word_timestamps": .bool(requestsWordTimestamps),
            "word_boundary_snap_max_sec": .double(wordBoundarySnapMaximumSeconds),
            "word_boundary_min_probability": .double(wordBoundaryMinimumProbability),
            "speech_edge_snap_max_sec": .double(speechEdgeSnapMaximumSeconds),
            "speech_edge_lead_in_sec": .double(speechEdgeLeadInSeconds),
            "speech_edge_lead_out_sec": .double(speechEdgeLeadOutSeconds),
            "max_edge_shift_sec": .double(maximumEdgeShiftSeconds),
            "min_cue_separation_sec": .double(minimumCueSeparationSeconds),
            "restores_min_duration": .bool(restoresMinimumDurationAfterSnap),
            "caps_max_duration": .bool(capsMaximumDurationAfterSnap),
            "repairs_cps": .bool(repairsCPSAfterSnap),
            "uses_linguistic_boundaries": .bool(usesLinguisticBoundaries),
            "sentence_boundary_min_chars": .int(sentenceBoundaryMinimumCompactChars),
            "clause_boundary_min_chars": .int(clauseBoundaryMinimumCompactChars),
            "linguistic_min_tail_chars": .int(linguisticMinimumTailCompactChars),
            "quantizes_to_frame_grid": .bool(quantizesToFrameGrid),
            "merges_identical_adjacent_text": .bool(mergesIdenticalAdjacentText),
            "identical_text_merge_max_gap_sec": .double(identicalTextMergeMaximumGapSeconds),
            "identical_text_merge_folds_case": .bool(identicalTextMergeFoldsCase)
        ]
    }
}

/// Process-wide kill switch for the whole S2 + S3 post-processing stage.
///
/// Same `getenv` shape as `AISS_WHISPER_AGGREGATED_DECODE` and
/// `AISS_WAVEFORM_PARALLEL_DECODE`, with the polarity the owner set: the stage
/// ships **on**, and `AISS_SUBTITLE_TIMING_POLICY=0` returns the recognition
/// output to the pre-S2 behaviour without a rebuild.
nonisolated enum SubtitleTimingPolicyGate {
    static let environmentKey = "AISS_SUBTITLE_TIMING_POLICY"

    /// Pure resolver, so the switch is testable without touching the process
    /// environment. Unset and unrecognized values keep the shipping policy;
    /// only an explicit off value disables it.
    static func resolvedPolicy(_ rawValue: String?) -> SubtitleTimingPolicy {
        guard let rawValue else { return .shippingDefault }
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "0", "false", "no", "off", "disabled":
            return .disabled
        default:
            return .shippingDefault
        }
    }

    static let production: SubtitleTimingPolicy = {
        guard let raw = getenv(environmentKey) else { return .shippingDefault }
        return resolvedPolicy(String(cString: raw))
    }()
}
