@preconcurrency import AVFoundation
import Foundation

// FNR1207A01 (owner 2026-12-08, option B): cloud recognition as a beta,
// opt-in engine. On-device recognition stays the default. Audio leaves the
// device only when the user picked this engine, entered their own key,
// consented for the project and confirmed the send. Nothing here holds a key:
// the caller reads it from the Keychain and passes it in.
//
// Facts used here come from Cartesia's API documentation as read on
// 2026-12-08: batch endpoint `/stt`, model `ink-whisper`, word timestamps only
// when `timestamp_granularities[]=word` is sent, language defaults to English
// unless given. Limits and prices are not written here: none was confirmed.

nonisolated enum CartesiaInkAPI {
    static let endpoint = URL(string: "https://api.cartesia.ai/stt")!
    /// STTUNI1213: the list call the Settings connection check sends the key
    /// to. Measured 2026-12-13 with a made-up key: 401.
    static let connectionCheckEndpoint = URL(string: "https://api.cartesia.ai/voices?limit=1")!
    static let model = "ink-whisper"
    static let versionHeader = "Cartesia-Version"
    static let version = "2026-08-14"
    static let keyHeader = "X-API-Key"
    static let requestTimeout: TimeInterval = 600

    /// Two-letter language for the request. The service assumes English when
    /// none is sent, so Korean must be named.
    static func languageCode(forLocaleIdentifier identifier: String?) -> String? {
        guard let identifier, !identifier.isEmpty else { return nil }
        let code = Locale(identifier: identifier).language.languageCode?.identifier
            ?? identifier.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init)
        guard let code, code.count == 2 else { return nil }
        return code.lowercased()
    }
}

nonisolated struct CartesiaInkWord: Equatable, Decodable, Sendable {
    let word: String
    let start: TimeInterval
    let end: TimeInterval
}

nonisolated struct CartesiaInkResponse: Equatable, Decodable, Sendable {
    let text: String
    let language: String?
    let duration: TimeInterval?
    let words: [CartesiaInkWord]?
}

/// One subtitle-sized run of words, in media seconds.
nonisolated struct CartesiaInkChunk: Equatable, Sendable {
    let startTime: TimeInterval
    let endTime: TimeInterval
    let text: String
}

nonisolated struct CartesiaInkRecognitionOutput: Equatable, Sendable {
    let chunks: [CartesiaInkChunk]
    let wordCount: Int
    let languageCode: String?
    let reportedDuration: TimeInterval?
}

/// Each failure has its own cause so the user is told what happened. Every
/// one of them falls back to on-device recognition (`CartesiaInkFallbackPolicy`).
nonisolated enum CartesiaInkRecognitionError: Error, Equatable, Sendable {
    case missingKey
    case offline
    case unauthorized
    case rateLimited
    case timedOut
    case server(status: Int)
    case rejected(status: Int)
    case unreadableResponse
    case noWordTimestamps

    static func from(status: Int) -> CartesiaInkRecognitionError? {
        switch status {
        case 200 ..< 300: return nil
        case 401, 403: return .unauthorized
        case 429: return .rateLimited
        case 408, 504: return .timedOut
        case 500 ..< 600: return .server(status: status)
        default: return .rejected(status: status)
        }
    }

    static func from(transportError error: Error) -> CartesiaInkRecognitionError {
        if let known = error as? CartesiaInkRecognitionError { return known }
        guard let urlError = error as? URLError else { return .unreadableResponse }
        switch urlError.code {
        case .timedOut:
            return .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed,
             .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .internationalRoamingOff:
            return .offline
        default:
            return .unreadableResponse
        }
    }

    /// Closed token for logs. Never carries response text.
    var logToken: String {
        switch self {
        case .missingKey: return "missing_key"
        case .offline: return "offline"
        case .unauthorized: return "unauthorized"
        case .rateLimited: return "rate_limited"
        case .timedOut: return "timed_out"
        case .server: return "server_error"
        case .rejected: return "rejected"
        case .unreadableResponse: return "unreadable_response"
        case .noWordTimestamps: return "no_word_timestamps"
        }
    }

    /// English source of the one-line notice; the UI localizes it.
    var userMessage: String { userMessage(for: .cartesiaInk) }

    /// ELB1209A01: the notice names the provider that failed.
    func userMessage(for provider: CloudSTTProvider) -> String {
        let copy = provider.copy
        switch self {
        case .missingKey: return copy.fallbackMissingKey
        case .offline: return AppUIStrings.cartesiaFallbackOffline
        case .unauthorized: return copy.fallbackUnauthorized
        case .rateLimited: return copy.fallbackRateLimited
        case .timedOut: return copy.fallbackTimedOut
        case .server, .rejected, .unreadableResponse, .noWordTimestamps:
            return copy.fallbackServer
        }
    }
}

/// What to do after a cloud run did not produce subtitles.
nonisolated enum CartesiaInkFallbackPolicy {
    enum Decision: Equatable, Sendable {
        /// Run the on-device engine and show `notice` in one quiet line.
        case runOnDevice(notice: String, reason: String)
        /// The user stopped the run: no fallback, no notice.
        case stop
    }

    static func decision(for error: Error, provider: CloudSTTProvider = .cartesiaInk) -> Decision {
        if error is CancellationError { return .stop }
        if let urlError = error as? URLError, urlError.code == .cancelled { return .stop }
        let mapped = CartesiaInkRecognitionError.from(transportError: error)
        return .runOnDevice(notice: mapped.userMessage(for: provider), reason: mapped.logToken)
    }
}

nonisolated enum CartesiaInkRequestBuilder {
    static func contentType(forFileExtension ext: String) -> String {
        switch ext.lowercased() {
        case "wav": return "audio/wav"
        case "m4a", "mp4": return "audio/mp4"
        case "mp3": return "audio/mpeg"
        case "flac": return "audio/flac"
        default: return "application/octet-stream"
        }
    }

    static func request(apiKey: String, boundary: String) -> URLRequest {
        var request = URLRequest(url: CartesiaInkAPI.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = CartesiaInkAPI.requestTimeout
        request.setValue(apiKey, forHTTPHeaderField: CartesiaInkAPI.keyHeader)
        request.setValue(CartesiaInkAPI.version, forHTTPHeaderField: CartesiaInkAPI.versionHeader)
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
        field("model", CartesiaInkAPI.model)
        if let languageCode { field("language", languageCode) }
        field("timestamp_granularities[]", "word")
        let ext = (fileName as NSString).pathExtension
        text += "--\(boundary)\r\n"
        text += "Content-Disposition: form-data; name=\"file\"; filename=\"audio.\(ext)\"\r\n"
        text += "Content-Type: \(contentType(forFileExtension: ext))\r\n\r\n"
        return Data(text.utf8)
    }

    static func epilogue(boundary: String) -> Data {
        Data("\r\n--\(boundary)--\r\n".utf8)
    }

    /// Writes the multipart body next to the audio so a long recording is
    /// streamed from disk instead of held in memory. The body carries the
    /// extracted audio only: no video, no file name, no project name.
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
        try output.write(contentsOf: epilogue(boundary: boundary))
    }
}

/// Groups word timestamps into subtitle-sized chunks. Word times are kept as
/// the service returned them; downstream timing refinement owns the rest.
nonisolated enum CartesiaInkChunkMapper {
    static let maximumChunkDuration: TimeInterval = 6
    static let maximumChunkCharacters = 42
    static let splitGap: TimeInterval = 0.6
    private static let sentenceEnders: Set<Character> = [".", "?", "!", "。", "？", "！", "…"]

    static func chunks(from words: [CartesiaInkWord]) -> [CartesiaInkChunk] {
        var result: [CartesiaInkChunk] = []
        var current: [CartesiaInkWord] = []
        var currentCharacters = 0

        func flush() {
            guard let first = current.first, let last = current.last else { return }
            let text = current.map(\.word).joined(separator: " ")
            result.append(CartesiaInkChunk(
                startTime: first.start, endTime: max(last.end, first.start), text: text
            ))
            current.removeAll(keepingCapacity: true)
            currentCharacters = 0
        }

        let cleaned = words
            .filter { $0.start.isFinite && $0.end.isFinite }
            .map { CartesiaInkWord(
                word: $0.word.trimmingCharacters(in: .whitespacesAndNewlines),
                start: max(0, $0.start), end: max(0, $0.end)
            ) }
            .filter { !$0.word.isEmpty }
            .sorted { $0.start < $1.start }

        for word in cleaned {
            if let first = current.first, let last = current.last {
                let gap = word.start - last.end
                let duration = word.end - first.start
                let characters = currentCharacters + 1 + word.word.count
                if gap >= splitGap || duration > maximumChunkDuration || characters > maximumChunkCharacters {
                    flush()
                }
            }
            currentCharacters += (current.isEmpty ? 0 : 1) + word.word.count
            current.append(word)
            if let lastCharacter = word.word.last, sentenceEnders.contains(lastCharacter) {
                flush()
            }
        }
        flush()
        return result
    }
}

/// Sends the request body file and returns the raw response. Tests inject a
/// stand-in; nothing in the test suite reaches the network.
typealias CartesiaInkTransport =
    @Sendable (_ request: URLRequest, _ bodyFileURL: URL) async throws -> (Data, HTTPURLResponse)

actor CartesiaInkRecognitionRuntime {
    private let transport: CartesiaInkTransport

    init(transport: @escaping CartesiaInkTransport = CartesiaInkRecognitionRuntime.urlSessionTransport) {
        self.transport = transport
    }

    static let urlSessionTransport: CartesiaInkTransport = { request, bodyFileURL in
        let (data, response) = try await URLSession.shared.upload(for: request, fromFile: bodyFileURL)
        guard let http = response as? HTTPURLResponse else {
            throw CartesiaInkRecognitionError.unreadableResponse
        }
        return (data, http)
    }

    /// `apiKey` nil or blank throws `.missingKey` before anything is read or sent.
    func transcribe(
        audioURL: URL,
        localeIdentifier: String?,
        apiKey: String?
    ) async throws -> CartesiaInkRecognitionOutput {
        guard let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else {
            throw CartesiaInkRecognitionError.missingKey
        }
        try Task.checkCancellation()
        let boundary = "finalier-\(UUID().uuidString)"
        let bodyURL = audioURL.deletingLastPathComponent()
            .appendingPathComponent("cartesia-body-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: bodyURL) }
        try CartesiaInkRequestBuilder.writeBody(
            audioURL: audioURL,
            languageCode: CartesiaInkAPI.languageCode(forLocaleIdentifier: localeIdentifier),
            boundary: boundary,
            to: bodyURL
        )
        let request = CartesiaInkRequestBuilder.request(apiKey: key, boundary: boundary)

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await transport(request, bodyURL)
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
        guard let decoded = try? JSONDecoder().decode(CartesiaInkResponse.self, from: data) else {
            throw CartesiaInkRecognitionError.unreadableResponse
        }
        let words = decoded.words ?? []
        // Speech without word times cannot be placed on the timeline. Silence
        // (no text and no words) is a valid, empty result.
        if words.isEmpty, !decoded.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw CartesiaInkRecognitionError.noWordTimestamps
        }
        return CartesiaInkRecognitionOutput(
            chunks: CartesiaInkChunkMapper.chunks(from: words),
            wordCount: words.count,
            languageCode: decoded.language,
            reportedDuration: decoded.duration
        )
    }
}

/// The recognizer's extracted audio is a CAF file, which the service does not
/// list. This rewrites it as 16-bit PCM WAV at the same rate and channels:
/// audio only, nothing from the video.
nonisolated enum CartesiaInkAudioPackager {
    static func writeWAV(from sourceURL: URL, to outputURL: URL) throws {
        let input = try AVAudioFile(forReading: sourceURL)
        let format = input.processingFormat
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let output = try AVAudioFile(
            forWriting: outputURL,
            settings: settings,
            commonFormat: format.commonFormat,
            interleaved: format.isInterleaved
        )
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_768) else {
            throw CartesiaInkRecognitionError.unreadableResponse
        }
        while input.framePosition < input.length {
            try Task.checkCancellation()
            try input.read(into: buffer)
            guard buffer.frameLength > 0 else { break }
            try output.write(from: buffer)
        }
    }
}

/// Ink supplies word times but no comparable confidence. Only repair visible
/// corruption when the second pass independently preserves the surrounding text.
nonisolated enum CartesiaWhisperReview {
    static func suspect(_ text: String) -> Bool {
        if text.contains("�") { return true }
        let words = text.split(whereSeparator: { $0.isWhitespace })
        for width in 1...3 where words.count >= width * 3 {
            for i in 0...(words.count - width * 3) {
                let first = words[i..<(i + width)]
                if first.elementsEqual(words[(i + width)..<(i + 2 * width)]),
                   first.elementsEqual(words[(i + 2 * width)..<(i + 3 * width)]) {
                    return true
                }
            }
        }
        return false
    }

    static func accepts(_ original: String, _ proposed: String) -> Bool {
        guard suspect(original), !suspect(proposed) else { return false }
        let a = original.filter { $0.isLetter || $0.isNumber }
        let b = proposed.filter { $0.isLetter || $0.isNumber }
        guard b.count >= 4, b.count <= a.count + 2, b.count * 2 >= a.count else { return false }
        // Keep all numbers and require the same ordered text except for a
        // small number of insertions. A generic transcript must never win.
        guard a.filter(\.isNumber) == b.filter(\.isNumber) else { return false }
        if original.contains("�") {
            let diff = b.difference(from: a)
            return diff.removals.isEmpty && diff.insertions.count == 1
        }
        let words = original.split(whereSeparator: { $0.isWhitespace })
        for width in 1...3 where words.count >= width * 3 {
            for i in 0...(words.count - width * 3) {
                let unit = words[i..<(i + width)]
                guard unit.elementsEqual(words[(i + width)..<(i + 2 * width)]),
                      unit.elementsEqual(words[(i + 2 * width)..<(i + 3 * width)]) else { continue }
                var end = i + 3 * width
                while end + width <= words.count, unit.elementsEqual(words[end..<(end + width)]) {
                    end += width
                }
                let collapsed = (words[..<(i + width)] + words[end...]).joined(separator: " ")
                if collapsed.filter({ $0.isLetter || $0.isNumber }) == b { return true }
            }
        }
        return false
    }
}
