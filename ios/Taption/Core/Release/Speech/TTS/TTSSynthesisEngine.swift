import Foundation

/// A single synthesis request. All prosody knobs are normalized to
/// AVSpeechUtterance's documented ranges so the AV adapter can pass them through
/// unclamped, and the pure planners (rate-fit N8, prosody N11) can reason about
/// them without importing AVFoundation.
public nonisolated struct TTSSynthesisRequest: Equatable, Sendable {
    /// AVSpeechUtterance rate is on [0, 1] with a platform default ~0.5. We keep
    /// the same convention.
    public static let minRate: Float = 0.0
    public static let defaultRate: Float = 0.5
    public static let maxRate: Float = 1.0
    /// pitchMultiplier is on [0.5, 2.0], default 1.0.
    public static let minPitch: Float = 0.5
    public static let defaultPitch: Float = 1.0
    public static let maxPitch: Float = 2.0

    public var text: String
    /// Voice identifier resolved by `TTSVoiceCatalog`; nil = platform default.
    public var voiceID: String?
    public var languageBCP47: String?
    public var rate: Float
    public var pitchMultiplier: Float
    public var volume: Float
    /// Seconds of silence before/after this utterance (used for prosody pauses
    /// N11 and gap alignment N3).
    public var preUtteranceDelay: TimeInterval
    public var postUtteranceDelay: TimeInterval
    /// N10 — IPA notations to attach to ranges of `text` (UTF-16 offsets). When
    /// non-empty the AV adapter synthesizes from an attributed string so the
    /// voice honors the pronunciation dictionary.
    public var ipaSpans: [PronunciationIPASpan]

    public init(
        text: String,
        voiceID: String? = nil,
        languageBCP47: String? = nil,
        rate: Float = TTSSynthesisRequest.defaultRate,
        pitchMultiplier: Float = TTSSynthesisRequest.defaultPitch,
        volume: Float = 1.0,
        preUtteranceDelay: TimeInterval = 0,
        postUtteranceDelay: TimeInterval = 0,
        ipaSpans: [PronunciationIPASpan] = []
    ) {
        self.text = text
        self.voiceID = voiceID
        self.languageBCP47 = languageBCP47
        self.rate = TTSMath.clamp(rate, to: TTSSynthesisRequest.minRate...TTSSynthesisRequest.maxRate)
        self.pitchMultiplier = TTSMath.clamp(pitchMultiplier, to: TTSSynthesisRequest.minPitch...TTSSynthesisRequest.maxPitch)
        self.volume = TTSMath.clamp(volume, to: 0...1)
        self.preUtteranceDelay = max(0, preUtteranceDelay)
        self.postUtteranceDelay = max(0, postUtteranceDelay)
        self.ipaSpans = ipaSpans
    }
}

/// The rendered result of a synthesis request.
public nonisolated struct TTSSynthesisResult: Equatable, Sendable {
    /// On-disk audio (m4a/caf) for the utterance, or nil for a preview-only run.
    public let audioFileURL: URL?
    /// Actual synthesized duration in seconds — the real signal N8 length-fit and
    /// N13 timing recalibration consume.
    public let measuredDuration: TimeInterval
    /// The voice actually used (post-resolution), for waveform provenance (N9).
    public let voiceID: String?

    public init(audioFileURL: URL?, measuredDuration: TimeInterval, voiceID: String?) {
        self.audioFileURL = audioFileURL
        self.measuredDuration = measuredDuration
        self.voiceID = voiceID
    }
}

public nonisolated enum TTSSynthesisError: Error, Equatable, Sendable {
    case emptyText
    case voiceUnavailable
    case renderFailed(String)
    case cancelled
}

/// The synthesis surface. The concrete `AVSpeechTTSEngine` is device-verified;
/// planners and tests depend only on this protocol so the whole pipeline is
/// exercisable with a deterministic fake.
public protocol TTSSynthesizing: Sendable {
    /// Render `request` to an audio file and report its measured duration.
    func synthesize(_ request: TTSSynthesisRequest) async throws -> TTSSynthesisResult
    /// Speak `request` live (N5 preview / rehearsal) without producing a file.
    func speakPreview(_ request: TTSSynthesisRequest) async throws
    /// Stop any in-flight preview immediately.
    func stopPreview() async
}
