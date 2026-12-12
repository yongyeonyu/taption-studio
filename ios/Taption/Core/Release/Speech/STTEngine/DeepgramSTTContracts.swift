import Foundation

// MARK: - Relay configuration

/// Where the app finds FINALiER's own AI relay.
///
/// The provider key never ships in the bundle: the relay holds
/// `DEEPGRAM_API_KEY` as a Worker secret and the app only learns the relay's
/// base URL. This type is the single app-side owner of that host name, so a
/// grep for an external provider host in `ios/Taption` still finds nothing.
nonisolated enum STTEngineRelayConfiguration {
    /// Build setting (`FINALIER_AI_RELAY_BASE_URL`). Empty or absent means the
    /// relay is not deployed for this build, and the Deepgram engine reports
    /// itself unavailable instead of failing later.
    static let infoPlistKey = "FINALIER_AI_RELAY_BASE_URL"

    static var baseURL: URL? {
        guard let raw = Bundle.main.object(
            forInfoDictionaryKey: infoPlistKey
        ) as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false
        else { return nil }
        return url
    }

    static var isConfigured: Bool {
        baseURL != nil
    }

    /// `true` when the relay is configured and the Deepgram engine can appear
    /// as an available route. Availability is a build fact, not a probe: the
    /// app must never spend a request just to discover it.
    static var isDeepgramAvailable: Bool {
        isConfigured
    }

    /// STTENG1212: the engine choice stays out of Settings until the relay
    /// ships. A build without `FINALIER_AI_RELAY_BASE_URL` shows no row, and
    /// the routing policy then always starts the on-device engine.
    static func showsEngineChoice(relayConfigured: Bool) -> Bool {
        relayConfigured
    }

    static var showsEngineChoice: Bool {
        showsEngineChoice(relayConfigured: isConfigured)
    }
}

// MARK: - Request

/// One pre-recorded transcription request. The relay turns these fields into
/// Deepgram query parameters after it re-validates them against its own caps.
nonisolated struct DeepgramSTTRequest: Equatable, Sendable {
    /// Deepgram's current general model. Nova-3 is the only model that offers
    /// Korean together with multilingual code switching.
    var model: String = "nova-3"
    /// `multi` lets one recording mix Korean and English instead of forcing a
    /// single decoding language (Deepgram "Multilingual Codeswitching").
    var languageMode: String = "multi"
    /// Hints only bias detection; they never restrict it.
    var languageHints: [String] = ["ko", "en"]
    var smartFormat: Bool = true
    var punctuate: Bool = true
    /// Sentence-level utterances give the caption mapper whole sentences
    /// instead of raw word runs.
    var utterances: Bool = true

    /// The query items in a stable order so the request hash stays stable for
    /// the relay's idempotent cache.
    var queryItems: [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "model", value: model),
            URLQueryItem(name: "language", value: languageMode)
        ]
        for hint in languageHints where !hint.isEmpty {
            items.append(URLQueryItem(name: "language_hint", value: hint))
        }
        if smartFormat {
            items.append(URLQueryItem(name: "smart_format", value: "true"))
        }
        if punctuate {
            items.append(URLQueryItem(name: "punctuate", value: "true"))
        }
        if utterances {
            items.append(URLQueryItem(name: "utterances", value: "true"))
        }
        return items
    }
}

// MARK: - Response

/// The subset of Deepgram's pre-recorded response the app reads.
nonisolated struct DeepgramSTTWord: Decodable, Equatable, Sendable {
    let word: String
    let punctuatedWord: String?
    let start: Double
    let end: Double
    let confidence: Double?
    let speaker: Int?
    let language: String?

    private enum CodingKeys: String, CodingKey {
        case word
        case punctuatedWord = "punctuated_word"
        case start
        case end
        case confidence
        case speaker
        case language
    }

    /// The text the caption should show: the punctuated form when the model
    /// returned one, the raw token otherwise.
    var displayText: String {
        let punctuated = punctuatedWord?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return punctuated.isEmpty ? word : punctuated
    }
}

nonisolated struct DeepgramSTTUtterance: Decodable, Equatable, Sendable {
    let transcript: String
    let start: Double
    let end: Double
    let confidence: Double?
    let speaker: Int?
    let words: [DeepgramSTTWord]?
}

nonisolated struct DeepgramSTTAlternative: Decodable, Equatable, Sendable {
    let transcript: String?
    let confidence: Double?
    let words: [DeepgramSTTWord]?
}

nonisolated struct DeepgramSTTChannel: Decodable, Equatable, Sendable {
    let alternatives: [DeepgramSTTAlternative]?
}

nonisolated struct DeepgramSTTResults: Decodable, Equatable, Sendable {
    let channels: [DeepgramSTTChannel]?
    let utterances: [DeepgramSTTUtterance]?
}

nonisolated struct DeepgramSTTMetadata: Decodable, Equatable, Sendable {
    let duration: Double?
    let requestID: String?

    private enum CodingKeys: String, CodingKey {
        case duration
        case requestID = "request_id"
    }
}

nonisolated struct DeepgramSTTResponse: Decodable, Equatable, Sendable {
    let metadata: DeepgramSTTMetadata?
    let results: DeepgramSTTResults?

    var words: [DeepgramSTTWord] {
        results?.channels?.first?.alternatives?.first?.words ?? []
    }

    var utterances: [DeepgramSTTUtterance] {
        results?.utterances ?? []
    }
}

// MARK: - App-side result

/// What the recognition run consumes. Timestamps are absolute media seconds
/// (the extractor starts at 0), so no shift is applied anywhere later.
nonisolated struct DeepgramSTTTranscription: Equatable, Sendable {
    let chunks: [AppleSpeechTranscriptionChunk]
    let mediaDuration: TimeInterval
    let requestID: String?
    let wordCount: Int
    let detectedLanguages: [String]

    init(
        chunks: [AppleSpeechTranscriptionChunk],
        mediaDuration: TimeInterval,
        requestID: String?,
        wordCount: Int,
        detectedLanguages: [String]
    ) {
        self.chunks = chunks
        self.mediaDuration = mediaDuration
        self.requestID = requestID
        self.wordCount = wordCount
        self.detectedLanguages = detectedLanguages
    }
}

// MARK: - Errors

nonisolated enum DeepgramSTTError: Error, Equatable, Sendable {
    /// This build has no relay URL, so no request can be made at all.
    case relayNotConfigured
    /// The extracted audio could not be turned into an uploadable WAV file.
    case audioPreparationFailed
    /// The relay refused the device token or assertion (HTTP 401/403).
    case notAuthorized
    /// The relay's monthly credit stop is engaged (HTTP 503 `budget_paused`).
    case budgetPaused
    /// The relay's or provider's rate limit engaged (HTTP 429).
    case rateLimited
    /// The recording exceeds the relay's per-request cap.
    case recordingTooLong(seconds: Int)
    /// Any other non-2xx answer, with the relay's stable error code.
    case service(status: Int, code: String)
    /// The request never reached a response (offline, timeout, DNS).
    case transport
    /// A 2xx body that did not decode into the expected shape.
    case invalidResponse
    /// The provider transcribed nothing usable.
    case emptyTranscript
}


// MARK: - Parsing

nonisolated enum DeepgramSTTResponseParser {
    /// Decodes the relay body and maps it into caption chunks.
    static func transcription(from data: Data) throws -> DeepgramSTTTranscription {
        let response: DeepgramSTTResponse
        do {
            response = try JSONDecoder().decode(DeepgramSTTResponse.self, from: data)
        } catch {
            throw DeepgramSTTError.invalidResponse
        }
        // A body without Deepgram's `results` is not a transcript at all (for
        // example a proxy page or a changed contract), not an empty one.
        guard response.results != nil else { throw DeepgramSTTError.invalidResponse }
        let chunks = DeepgramSTTChunkBuilder.chunks(from: response)
        guard !chunks.isEmpty else { throw DeepgramSTTError.emptyTranscript }
        let words = response.words
        let languages = Set(
            words.compactMap { $0.language?.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        )
        return DeepgramSTTTranscription(
            chunks: chunks,
            mediaDuration: response.metadata?.duration ?? 0,
            requestID: response.metadata?.requestID,
            wordCount: words.count,
            detectedLanguages: languages.sorted()
        )
    }
}

// MARK: - Chunk building

/// Turns Deepgram words/utterances into the same chunk shape the existing
/// caption mapper already understands, so packaging, timing policy and the
/// editable subtitle track stay one path for every engine.
nonisolated enum DeepgramSTTChunkBuilder {
    /// Sentence-level chunks. An utterance is used as-is; raw words are grouped
    /// when the provider returned no utterance segment.
    static func chunks(from response: DeepgramSTTResponse) -> [AppleSpeechTranscriptionChunk] {
        let utterances = response.utterances.filter {
            !normalizedText($0.transcript).isEmpty
        }
        if !utterances.isEmpty {
            return utterances
                .compactMap { chunk(from: $0) }
                .sorted(by: ordered)
        }
        return lineChunks(from: response.words)
    }

    static func chunk(from utterance: DeepgramSTTUtterance) -> AppleSpeechTranscriptionChunk? {
        let text = normalizedText(utterance.transcript)
        guard !text.isEmpty else { return nil }
        return AppleSpeechTranscriptionChunk(
            startTime: clampedStart(utterance.start),
            endTime: clampedEnd(start: utterance.start, end: utterance.end),
            text: text,
            isFinal: true,
            confidence: utterance.confidence,
            speaker: speakerLabel(utterance.speaker),
            backend: .deepgramExternal,
            localeIdentifier: dominantLanguage(in: utterance.words)
        )
    }

    /// Groups raw words into readable lines. The language packaging policy
    /// re-packages them afterwards, so these boundaries only need to keep every
    /// word inside a sane sentence window.
    static func lineChunks(
        from words: [DeepgramSTTWord],
        maximumLineDuration: TimeInterval = 7,
        maximumSilence: TimeInterval = 0.9,
        maximumCharacters: Int = 80
    ) -> [AppleSpeechTranscriptionChunk] {
        var chunks: [AppleSpeechTranscriptionChunk] = []
        var current: [DeepgramSTTWord] = []
        var currentCharacters = 0

        func flush() {
            guard !current.isEmpty else { return }
            let text = normalizedText(
                current.map(\.displayText).joined(separator: " ")
            )
            defer {
                current = []
                currentCharacters = 0
            }
            guard !text.isEmpty else { return }
            let start = clampedStart(current[0].start)
            let end = clampedEnd(start: current[0].start, end: current[current.count - 1].end)
            let confidences = current.compactMap(\.confidence)
            let confidence = confidences.isEmpty
                ? nil
                : confidences.reduce(0, +) / Double(confidences.count)
            chunks.append(
                AppleSpeechTranscriptionChunk(
                    startTime: start,
                    endTime: end,
                    text: text,
                    isFinal: true,
                    confidence: confidence,
                    speaker: speakerLabel(current.compactMap(\.speaker).first),
                    backend: .deepgramExternal,
                    localeIdentifier: dominantLanguage(in: current)
                )
            )
        }

        for word in words {
            let token = word.displayText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !token.isEmpty, word.end.isFinite, word.start.isFinite else { continue }
            if let last = current.last {
                let gap = word.start - last.end
                let duration = word.end - (current.first?.start ?? word.start)
                let exceedsCharacters = currentCharacters + token.count > maximumCharacters
                if gap > maximumSilence
                    || duration > maximumLineDuration
                    || exceedsCharacters {
                    flush()
                }
            }
            current.append(word)
            currentCharacters += token.count + 1
        }
        flush()
        return chunks.sorted(by: ordered)
    }

    private static func ordered(
        _ lhs: AppleSpeechTranscriptionChunk,
        _ rhs: AppleSpeechTranscriptionChunk
    ) -> Bool {
        if lhs.startTime != rhs.startTime { return lhs.startTime < rhs.startTime }
        return lhs.endTime < rhs.endTime
    }

    private static func normalizedText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func clampedStart(_ start: Double) -> TimeInterval {
        guard start.isFinite, start > 0 else { return 0 }
        return start
    }

    private static func clampedEnd(start: Double, end: Double) -> TimeInterval {
        let safeStart = clampedStart(start)
        guard end.isFinite, end > safeStart else { return safeStart + 0.01 }
        return end
    }

    /// Deepgram diarization numbers speakers from 0; the app's existing
    /// speaker attribute is a display label. No diarization is requested for
    /// the STT engine, so this stays nil unless the relay later enables it.
    private static func speakerLabel(_ speaker: Int?) -> String? {
        guard let speaker else { return nil }
        return "S\(speaker + 1)"
    }

    private static func dominantLanguage(in words: [DeepgramSTTWord]?) -> String? {
        guard let words else { return nil }
        var counts: [String: Int] = [:]
        for word in words {
            guard let language = word.language?.trimmingCharacters(in: .whitespaces),
                  !language.isEmpty else { continue }
            counts[language, default: 0] += 1
        }
        return counts.max { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        }?.key
    }
}
