import AVFoundation
import Foundation

/// AVFoundation-backed synthesizer (N1). Builds the voice catalog from installed
/// voices + Personal Voice authorization, renders utterances to disk, and speaks
/// live previews (N5). Device-verified: the pure planners depend on
/// `TTSSynthesizing`, so all timing/fallback logic is tested against a fake and
/// this class only owns the AVFoundation plumbing.
@MainActor
public final class AVSpeechTTSEngine: NSObject, TTSSynthesizing {
    private let synthesizer = AVSpeechSynthesizer()
    private var previewContinuation: CheckedContinuation<Void, Error>?

    public override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Catalog

    /// Snapshot the installed voices and current Personal Voice authorization.
    public func availableCatalog() -> TTSVoiceCatalog {
        let voices = AVSpeechSynthesisVoice.speechVoices().map { voice -> TTSVoiceDescriptor in
            TTSVoiceDescriptor(
                id: voice.identifier,
                kind: Self.isPersonal(voice) ? .personal : .system,
                name: voice.name,
                languageBCP47: voice.language
            )
        }
        return TTSVoiceCatalog(
            voices: voices,
            personalVoiceAuthorization: Self.currentPersonalVoiceAuthorization()
        )
    }

    /// Prompt for Personal Voice access (N1 permission flow). No-op pre-iOS 17.
    @discardableResult
    public func requestPersonalVoiceAccess() async -> TTSPersonalVoiceAuthorization {
        guard #available(iOS 17.0, *) else { return .unsupported }
        let status = await AVSpeechSynthesizer.requestPersonalVoiceAuthorization()
        return Self.map(status)
    }

    private static func isPersonal(_ voice: AVSpeechSynthesisVoice) -> Bool {
        guard #available(iOS 17.0, *) else { return false }
        return voice.voiceTraits.contains(.isPersonalVoice)
    }

    private static func currentPersonalVoiceAuthorization() -> TTSPersonalVoiceAuthorization {
        guard #available(iOS 17.0, *) else { return .unsupported }
        return map(AVSpeechSynthesizer.personalVoiceAuthorizationStatus)
    }

    @available(iOS 17.0, *)
    private static func map(_ status: AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus) -> TTSPersonalVoiceAuthorization {
        switch status {
        case .authorized: return .authorized
        case .denied: return .denied
        case .unsupported: return .unsupported
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    private func utterance(for request: TTSSynthesisRequest) -> AVSpeechUtterance {
        let utterance = Self.baseUtterance(for: request)
        if let voiceID = request.voiceID, let voice = AVSpeechSynthesisVoice(identifier: voiceID) {
            utterance.voice = voice
        } else if let language = request.languageBCP47 {
            utterance.voice = AVSpeechSynthesisVoice(language: language)
        }
        utterance.rate = request.rate
        utterance.pitchMultiplier = request.pitchMultiplier
        utterance.volume = request.volume
        utterance.preUtteranceDelay = request.preUtteranceDelay
        utterance.postUtteranceDelay = request.postUtteranceDelay
        return utterance
    }

    /// Build the utterance from a plain string, or an attributed string carrying
    /// IPA notations (N10) when the request has pronunciation spans.
    private static func baseUtterance(for request: TTSSynthesisRequest) -> AVSpeechUtterance {
        guard !request.ipaSpans.isEmpty else {
            return AVSpeechUtterance(string: request.text)
        }
        let attributed = NSMutableAttributedString(string: request.text)
        let fullLength = attributed.length
        for span in request.ipaSpans {
            let range = NSRange(location: span.location, length: span.length)
            // Guard against spans that fall outside the string (defensive).
            guard range.location >= 0, range.location + range.length <= fullLength else { continue }
            attributed.addAttribute(
                NSAttributedString.Key(rawValue: AVSpeechSynthesisIPANotationAttribute),
                value: span.ipa,
                range: range
            )
        }
        return AVSpeechUtterance(attributedString: attributed)
    }

    // MARK: - TTSSynthesizing

    public func synthesize(_ request: TTSSynthesisRequest) async throws -> TTSSynthesisResult {
        let trimmed = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TTSSynthesisError.emptyText }

        let utterance = utterance(for: request)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("tts-\(UUID().uuidString).caf", isDirectory: false)

        return try await withCheckedThrowingContinuation { continuation in
            var audioFile: AVAudioFile?
            var totalFrames: AVAudioFramePosition = 0
            var sampleRate: Double = 0
            var resumed = false

            func finish(_ result: Result<TTSSynthesisResult, Error>) {
                guard !resumed else { return }
                resumed = true
                continuation.resume(with: result)
            }

            synthesizer.write(utterance) { buffer in
                guard let pcm = buffer as? AVAudioPCMBuffer else {
                    finish(.failure(TTSSynthesisError.renderFailed("non-PCM buffer")))
                    return
                }
                // A zero-length buffer is the terminal sentinel from AVFoundation.
                if pcm.frameLength == 0 {
                    let duration = sampleRate > 0 ? Double(totalFrames) / sampleRate : 0
                    finish(.success(TTSSynthesisResult(
                        audioFileURL: audioFile == nil ? nil : outputURL,
                        measuredDuration: duration,
                        voiceID: utterance.voice?.identifier
                    )))
                    return
                }
                do {
                    if audioFile == nil {
                        sampleRate = pcm.format.sampleRate
                        audioFile = try AVAudioFile(
                            forWriting: outputURL,
                            settings: pcm.format.settings,
                            commonFormat: pcm.format.commonFormat,
                            interleaved: pcm.format.isInterleaved
                        )
                    }
                    try audioFile?.write(from: pcm)
                    totalFrames += AVAudioFramePosition(pcm.frameLength)
                } catch {
                    finish(.failure(TTSSynthesisError.renderFailed(error.localizedDescription)))
                }
            }
        }
    }

    public func speakPreview(_ request: TTSSynthesisRequest) async throws {
        let trimmed = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw TTSSynthesisError.emptyText }
        stopPreview()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            previewContinuation = continuation
            synthesizer.speak(utterance(for: request))
        }
    }

    public func stopPreview() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        previewContinuation?.resume(throwing: TTSSynthesisError.cancelled)
        previewContinuation = nil
    }
}

extension AVSpeechTTSEngine: AVSpeechSynthesizerDelegate {
    public nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            self.previewContinuation?.resume()
            self.previewContinuation = nil
        }
    }

    public nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            self.previewContinuation?.resume()
            self.previewContinuation = nil
        }
    }
}
