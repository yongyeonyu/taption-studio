import Foundation

/// N5 — builds the utterance(s) for previewing a subtitle while editing (a
/// long-press rehearsal). Pure and testable. When the text carries IPA
/// pronunciation spans it stays a single attributed utterance (splitting would
/// invalidate the offsets); otherwise it splits into sentences so punctuation
/// prosody (N11) reads naturally. An optional rate fit (N8) lets the user
/// rehearse whether the line fits its on-screen duration.
public nonisolated enum TTSPreviewRequestBuilder {
    public static func requests(
        text: String,
        voiceID: String?,
        languageBCP47: String?,
        pronunciation: PronunciationDictionary = PronunciationDictionary(),
        pronunciationLanguage: String? = nil,
        applyProsody: Bool = true,
        rateFitter: TTSRateFitter? = nil,
        targetDuration: TimeInterval? = nil
    ) -> [TTSSynthesisRequest] {
        let annotated = PronunciationApplier.apply(pronunciation, to: text, language: pronunciationLanguage)
        guard !annotated.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        // Optional rate fit for timing rehearsal.
        let baseRate: Float = {
            guard let rateFitter, let targetDuration, targetDuration > 0 else {
                return TTSSynthesisRequest.defaultRate
            }
            return rateFitter.fit(text: annotated.text, targetDuration: targetDuration).rate
        }()

        // IPA spans present → keep one attributed utterance (offsets stay valid).
        if !annotated.ipaSpans.isEmpty {
            let profile = applyProsody
                ? (TTSProsodyAnnotator.sentences(in: annotated.text).last?.kind.profile ?? .neutral)
                : .neutral
            return [TTSSynthesisRequest(
                text: annotated.text,
                voiceID: voiceID,
                languageBCP47: languageBCP47,
                rate: baseRate * profile.rateMultiplier,
                pitchMultiplier: profile.pitchMultiplier,
                postUtteranceDelay: profile.postUtteranceDelay,
                ipaSpans: annotated.ipaSpans
            )]
        }

        // No IPA → split into sentences for per-sentence prosody.
        guard applyProsody else {
            return [TTSSynthesisRequest(text: annotated.text, voiceID: voiceID, languageBCP47: languageBCP47, rate: baseRate)]
        }
        let base = TTSSynthesisRequest(text: annotated.text, voiceID: voiceID, languageBCP47: languageBCP47, rate: baseRate)
        return TTSProsodyAnnotator.annotatedRequests(text: annotated.text, base: base)
    }
}

/// Thin driver that speaks the preview utterances in order and can be stopped.
/// Device-verified; the request construction is covered by
/// `TTSPreviewRequestBuilder` tests.
@MainActor
public final class TTSPreviewController {
    private let synthesizer: any TTSSynthesizing
    private var previewTask: Task<Void, Never>?

    public init(synthesizer: any TTSSynthesizing) {
        self.synthesizer = synthesizer
    }

    public var isPreviewing: Bool { previewTask != nil }

    /// Speak `requests` sequentially. Any in-flight preview is cancelled first.
    public func preview(_ requests: [TTSSynthesisRequest]) {
        cancel()
        guard !requests.isEmpty else { return }
        let synthesizer = self.synthesizer
        previewTask = Task { @MainActor [weak self] in
            for request in requests {
                if Task.isCancelled { break }
                try? await synthesizer.speakPreview(request)
            }
            self?.previewTask = nil
        }
    }

    public func cancel() {
        previewTask?.cancel()
        previewTask = nil
        let synthesizer = self.synthesizer
        Task { await synthesizer.stopPreview() }
    }
}
