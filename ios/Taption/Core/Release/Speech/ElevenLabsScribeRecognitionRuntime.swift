import Foundation

// ELB1209A01: ElevenLabs Scribe batch speech-to-text as the second opt-in
// cloud provider. Same frame as Cartesia Ink (FNR1207A01): the caller reads the
// user's key from the Keychain and passes it in; nothing here holds one.
//
// Facts used here come from ElevenLabs' API reference as read on 2026-12-12:
// `POST /v1/speech-to-text`, multipart, header `xi-api-key`, `model_id`
// `scribe_v3` is named there, `language_code` takes ISO-639-1 or ISO-639-3,
// `timestamps_granularity=word`, words carry `type` `word`/`spacing`/
// `audio_event` with optional `start`/`end` in seconds, file under 5 GB and at
// least 100 ms. The response `language_code` is described as ISO-639-3 while
// the example shows two letters, so both are read. Retention can be turned off
// only on enterprise accounts, so the app never claims the audio is not kept.
//
// Decisions (ELB1209A01 report): `no_verbatim` stays off so the subtitles keep
// what was said, like the on-device engine, and the filler-word cut still sees
// the fillers; `tag_audio_events` is off so tags never enter subtitle text;
// `diarize` is off because speakers stay with the on-device diarization. No
// automatic retry: a retry is a second charge.

nonisolated enum ElevenLabsScribeAPI {
    static let endpoint = URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!
    /// STTUNI1213: the list call the Settings connection check sends the key
    /// to. Measured 2026-12-13 with a made-up key: 401 `invalid_api_key`.
    static let connectionCheckEndpoint = URL(string: "https://api.elevenlabs.io/v1/models")!
    /// One constant. If the account rejects it, the run fails visibly and
    /// falls back to on-device; it never drops silently to an older model.
    static let model = "scribe_v3"
    static let keyHeader = "xi-api-key"
    static let requestTimeout: TimeInterval = 600

    /// ISO 639-3 codes the service may return, mapped to the two-letter code
    /// the app's locale identifiers use.
    static let threeLetterLanguages: [String: String] = [
        "kor": "ko", "eng": "en", "jpn": "ja", "zho": "zh", "cmn": "zh",
        "spa": "es", "fra": "fr", "deu": "de", "por": "pt", "hin": "hi",
        "ita": "it", "rus": "ru", "vie": "vi", "tha": "th", "ind": "id"
    ]

    /// The locale identifier for a returned language code, or nil when the
    /// code is not one the app can name (the requested locale is kept).
    static func localeIdentifier(forResponseLanguage code: String?) -> String? {
        guard let raw = code?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !raw.isEmpty else { return nil }
        if raw.count == 2, raw.allSatisfy(\.isLetter) { return raw }
        return threeLetterLanguages[raw]
    }
}

nonisolated struct ElevenLabsScribeWord: Equatable, Decodable, Sendable {
    let text: String
    let type: String?
    let start: TimeInterval?
    let end: TimeInterval?
    let speakerID: String?

    enum CodingKeys: String, CodingKey {
        case text, type, start, end
        case speakerID = "speaker_id"
    }
}

nonisolated struct ElevenLabsScribeResponse: Equatable, Decodable, Sendable {
    let text: String
    let languageCode: String?
    let languageProbability: Double?
    let words: [ElevenLabsScribeWord]?
    let audioDurationSeconds: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case text, words
        case languageCode = "language_code"
        case languageProbability = "language_probability"
        case audioDurationSeconds = "audio_duration_secs"
    }
}

nonisolated enum ElevenLabsScribeRequestBuilder {
    static func request(apiKey: String, boundary: String) -> URLRequest {
        var request = URLRequest(url: ElevenLabsScribeAPI.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = ElevenLabsScribeAPI.requestTimeout
        request.setValue(apiKey, forHTTPHeaderField: ElevenLabsScribeAPI.keyHeader)
        request.setValue(
            "multipart/form-data; boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )
        return request
    }

    static func preamble(boundary: String, languageCode: String?, fileName: String) -> Data {
        var text = ""
        func field(_ name: String, _ value: String) {
            text += "--\(boundary)\r\n"
            text += "Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
        }
        field("model_id", ElevenLabsScribeAPI.model)
        if let languageCode { field("language_code", languageCode) }
        field("timestamps_granularity", "word")
        field("diarize", "false")
        field("tag_audio_events", "false")
        field("no_verbatim", "false")
        let ext = (fileName as NSString).pathExtension
        text += "--\(boundary)\r\n"
        text += "Content-Disposition: form-data; name=\"file\"; filename=\"audio.\(ext)\"\r\n"
        text += "Content-Type: \(CartesiaInkRequestBuilder.contentType(forFileExtension: ext))\r\n\r\n"
        return Data(text.utf8)
    }

    /// Streams the multipart body from disk; extracted audio only.
    static func writeBody(
        audioURL: URL,
        languageCode: String?,
        boundary: String,
        to bodyURL: URL,
        fileManager: FileManager = .default
    ) throws {
        fileManager.createFile(atPath: bodyURL.path, contents: nil)
        let output = try FileHandle(forWritingTo: bodyURL)
        defer { try? output.close() }
        try output.write(contentsOf: preamble(
            boundary: boundary, languageCode: languageCode, fileName: audioURL.lastPathComponent
        ))
        let input = try FileHandle(forReadingFrom: audioURL)
        defer { try? input.close() }
        while let block = try input.read(upToCount: 1 << 20), !block.isEmpty {
            try output.write(contentsOf: block)
        }
        try output.write(contentsOf: CartesiaInkRequestBuilder.epilogue(boundary: boundary))
    }
}

nonisolated enum ElevenLabsScribeWordMapper {
    /// Spoken words with usable times, in the shape the shared chunk mapper
    /// takes. Spacing and audio-event entries never become subtitle text.
    static func words(from response: ElevenLabsScribeResponse) -> [CartesiaInkWord] {
        (response.words ?? []).compactMap { word in
            guard (word.type ?? "word") == "word",
                  let start = word.start, let end = word.end,
                  start.isFinite, end.isFinite, start >= 0, end >= 0 else { return nil }
            return CartesiaInkWord(word: word.text, start: start, end: end)
        }
    }
}

actor ElevenLabsScribeRecognitionRuntime {
    private let transport: CartesiaInkTransport
    private let usesDefaultURLSessionTransport: Bool

    init() {
        self.transport = CartesiaInkRecognitionRuntime.urlSessionTransport
        self.usesDefaultURLSessionTransport = true
    }

    init(transport: @escaping CartesiaInkTransport) {
        self.transport = transport
        self.usesDefaultURLSessionTransport = false
    }

    /// `apiKey` nil or blank throws `.missingKey` before anything is read or sent.
    func transcribe(
        audioURL: URL,
        localeIdentifier: String?,
        apiKey: String?,
        onProgress: CloudSTTProgressHandler? = nil
    ) async throws -> CartesiaInkRecognitionOutput {
        guard let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else {
            throw CartesiaInkRecognitionError.missingKey
        }
        try Task.checkCancellation()
        onProgress?(CloudSTTProgressUpdate(
            phase: .buildingRequest,
            fraction: CloudSTTProgressCurve.buildingRequestFraction
        ))
        let boundary = "finalier-\(UUID().uuidString)"
        let bodyURL = audioURL.deletingLastPathComponent()
            .appendingPathComponent("elevenlabs-body-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: bodyURL) }
        try ElevenLabsScribeRequestBuilder.writeBody(
            audioURL: audioURL,
            languageCode: CartesiaInkAPI.languageCode(forLocaleIdentifier: localeIdentifier),
            boundary: boundary,
            to: bodyURL
        )
        let request = ElevenLabsScribeRequestBuilder.request(apiKey: key, boundary: boundary)

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await CloudSTTUploadExecution.perform(
                request: request,
                bodyURL: bodyURL,
                transport: transport,
                usesDefaultURLSessionTransport: usesDefaultURLSessionTransport,
                onProgress: onProgress
            )
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            throw CartesiaInkRecognitionError.from(transportError: error)
        }
        try Task.checkCancellation()
        if let failure = CartesiaInkRecognitionError.from(status: response.statusCode) {
            throw failure
        }
        onProgress?(CloudSTTProgressUpdate(
            phase: .decodingResponse,
            fraction: CloudSTTProgressCurve.decodingFraction
        ))
        guard let decoded = try? JSONDecoder().decode(ElevenLabsScribeResponse.self, from: data) else {
            throw CartesiaInkRecognitionError.unreadableResponse
        }
        let words = ElevenLabsScribeWordMapper.words(from: decoded)
        // Speech without word times cannot be placed on the timeline. Silence
        // (no text and no words) is a valid, empty result.
        if words.isEmpty, !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw CartesiaInkRecognitionError.noWordTimestamps
        }
        return CartesiaInkRecognitionOutput(
            chunks: CartesiaInkChunkMapper.chunks(from: words),
            wordCount: words.count,
            languageCode: ElevenLabsScribeAPI.localeIdentifier(forResponseLanguage: decoded.languageCode),
            reportedDuration: decoded.audioDurationSeconds,
            words: words
        )
    }
}
