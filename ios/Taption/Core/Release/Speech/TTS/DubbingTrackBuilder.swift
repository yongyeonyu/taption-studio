import Foundation

/// N4 seam — translates subtitle text for foreign-language dubbing. The concrete
/// provider (Apple Translation framework, iOS 17.4+) is UI-session bound and
/// lands with the Translation feature; until then `IdentityTranslationProvider`
/// (a no-op) keeps the dub pipeline working for same-language tracks.
public protocol TranslationProviding: Sendable {
    func translate(_ text: String, to target: String, from source: String?) async throws -> String
}

/// Pass-through provider — returns the input unchanged. Used when no translation
/// is configured (same-language dub) and as the default in tests.
public nonisolated struct IdentityTranslationProvider: TranslationProviding {
    public init() {}
    public func translate(_ text: String, to target: String, from source: String?) async throws -> String {
        text
    }
}

/// The synthesized speech for one subtitle row.
public nonisolated struct DubbedSegment: Equatable, Sendable, Identifiable {
    public var id: UUID { segmentID }
    public let segmentID: UUID
    public let index: Int
    public let start: TimeInterval
    public let audioFileURL: URL?
    /// Actual synthesized length — the ground truth N13 recalibration consumes.
    public let measuredDuration: TimeInterval
    public let targetDuration: TimeInterval
    public let appliedRate: Float
    /// True when the row is too long to fit even at the fastest rate (N8 red).
    public let overflowsLimit: Bool

    public init(
        segmentID: UUID,
        index: Int,
        start: TimeInterval,
        audioFileURL: URL?,
        measuredDuration: TimeInterval,
        targetDuration: TimeInterval,
        appliedRate: Float,
        overflowsLimit: Bool
    ) {
        self.segmentID = segmentID
        self.index = index
        self.start = start
        self.audioFileURL = audioFileURL
        self.measuredDuration = measuredDuration
        self.targetDuration = targetDuration
        self.appliedRate = appliedRate
        self.overflowsLimit = overflowsLimit
    }
}

public nonisolated struct DubbingTrackResult: Equatable, Sendable {
    public let segments: [DubbedSegment]
    /// Segment IDs that overran their subtitle duration (editor marks red, N8).
    public let overflowSegmentIDs: [UUID]
    /// Measured synthesized durations keyed by segment — feeds N13 recalibration.
    public var measuredDurations: [UUID: TimeInterval] {
        Dictionary(uniqueKeysWithValues: segments.map { ($0.segmentID, $0.measuredDuration) })
    }

    public init(segments: [DubbedSegment], overflowSegmentIDs: [UUID]) {
        self.segments = segments
        self.overflowSegmentIDs = overflowSegmentIDs
    }
}

/// N4/N6 orchestration — renders a dub track from synthesis jobs, wiring together
/// pronunciation (N10), rate-fit (N8), and punctuation prosody (N11) before
/// synthesis, then reporting measured durations for timing recalibration (N13).
/// Depends only on `TTSSynthesizing`, so it is exercisable with a fake engine.
public nonisolated struct DubbingTrackBuilder: Sendable {
    public let synthesizer: any TTSSynthesizing
    public let rateFitter: TTSRateFitter
    public let pronunciation: PronunciationDictionary
    public let applyProsody: Bool

    public init(
        synthesizer: any TTSSynthesizing,
        rateFitter: TTSRateFitter = TTSRateFitter(),
        pronunciation: PronunciationDictionary = PronunciationDictionary(),
        applyProsody: Bool = true
    ) {
        self.synthesizer = synthesizer
        self.rateFitter = rateFitter
        self.pronunciation = pronunciation
        self.applyProsody = applyProsody
    }

    /// Render each job in order. A job that fails to synthesize is dropped from
    /// the track but never aborts the whole run.
    public func build(jobs: [TTSSynthesisJob], pronunciationLanguage: String?) async -> DubbingTrackResult {
        var dubbed: [DubbedSegment] = []
        var overflow: [UUID] = []

        for job in jobs {
            // N10 — apply the pronunciation dictionary to the spoken text.
            let annotated = PronunciationApplier.apply(pronunciation, to: job.spokenText, language: pronunciationLanguage)

            // N8 — fit the (respelled) text into the subtitle duration.
            let fit = rateFitter.fit(text: annotated.text, targetDuration: job.targetDuration)
            if fit.overflowsLimit { overflow.append(job.segmentID) }

            // N11 — whole-utterance prosody from the row's terminal intonation.
            let profile = applyProsody
                ? (TTSProsodyAnnotator.sentences(in: annotated.text).last?.kind.profile ?? .neutral)
                : .neutral

            let request = TTSSynthesisRequest(
                text: annotated.text,
                voiceID: job.voiceID,
                languageBCP47: job.languageBCP47,
                rate: fit.rate * profile.rateMultiplier,
                pitchMultiplier: profile.pitchMultiplier,
                postUtteranceDelay: profile.postUtteranceDelay,
                ipaSpans: annotated.ipaSpans
            )

            do {
                let result = try await synthesizer.synthesize(request)
                dubbed.append(DubbedSegment(
                    segmentID: job.segmentID,
                    index: job.index,
                    start: job.start,
                    audioFileURL: result.audioFileURL,
                    measuredDuration: result.measuredDuration,
                    targetDuration: job.targetDuration,
                    appliedRate: request.rate,
                    overflowsLimit: fit.overflowsLimit
                ))
            } catch {
                continue // skip a failed row; keep the rest of the track
            }
        }
        return DubbingTrackResult(segments: dubbed, overflowSegmentIDs: overflow)
    }
}
