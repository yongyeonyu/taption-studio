import AVFoundation
import CryptoKit
import Foundation
#if canImport(DeviceCheck)
import DeviceCheck
#endif

// MARK: - Transport protocol

/// Test seam for the Deepgram route. Tests inject a stub; the app uses
/// `DeepgramSTTRelayClient`, which is the only type that performs a request.
nonisolated protocol DeepgramSTTTranscribing: Sendable {
    func transcribe(
        audioFileURL: URL,
        request: DeepgramSTTRequest
    ) async throws -> DeepgramSTTTranscription
}

// MARK: - Audio preparation

/// Turns the extracted 16 kHz mono CAF into a WAV the provider accepts.
///
/// The extractor already produces 16-bit PCM at 16 kHz; this only changes the
/// container, so no resampling path and no quality loss are involved.
nonisolated enum DeepgramSTTAudioPreparer {
    static let sampleRate: Double = 16_000
    static let channelCount: AVAudioChannelCount = 1

    static func waveFile(
        from audioURL: URL,
        in directory: URL,
        fileManager: FileManager = .default
    ) throws -> URL {
        let input: AVAudioFile
        do {
            input = try AVAudioFile(forReading: audioURL)
        } catch {
            throw DeepgramSTTError.audioPreparationFailed
        }
        guard abs(input.processingFormat.sampleRate - sampleRate) < 0.5,
              input.processingFormat.channelCount == channelCount
        else {
            throw DeepgramSTTError.audioPreparationFailed
        }
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        do {
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
        } catch {
            throw DeepgramSTTError.audioPreparationFailed
        }
        let outputURL = directory.appendingPathComponent(
            "FinalierDeepgram-\\(UUID().uuidString).wav"
        )
        do {
            let output = try AVAudioFile(forWriting: outputURL, settings: settings)
            guard let buffer = AVAudioPCMBuffer(
                pcmFormat: input.processingFormat,
                frameCapacity: 16_384
            ) else {
                throw DeepgramSTTError.audioPreparationFailed
            }
            input.framePosition = 0
            while input.framePosition < input.length {
                try input.read(into: buffer, frameCount: 16_384)
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
            }
        } catch let error as DeepgramSTTError {
            try? fileManager.removeItem(at: outputURL)
            throw error
        } catch {
            try? fileManager.removeItem(at: outputURL)
            throw DeepgramSTTError.audioPreparationFailed
        }
        return outputURL
    }

    /// The exact byte count the send confirmation summarises.
    static func byteCount(of fileURL: URL) -> Int {
        let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize ?? 0
    }
}

// MARK: - Error body

private nonisolated struct DeepgramSTTRelayErrorBody: Decodable {
    let error: String?
    let code: String?
}

// MARK: - Client

/// Posts the prepared WAV to FINALiER's relay.
///
/// No provider host or key is named here: the relay is the only endpoint, and
/// it is the one that talks to Deepgram with its Worker secret.
nonisolated struct DeepgramSTTRelayClient: DeepgramSTTTranscribing {
    /// Mirrors `BugReportPostHogSender`: the transport is a `@Sendable`
    /// closure, so this type stays Sendable without holding a session.
    typealias Transport = @Sendable (URLRequest, URL) async throws -> (Data, URLResponse)

    private let baseURL: URL?
    private let authorizer: STTEngineRelayAuthorizing
    private let transport: Transport

    init(
        baseURL: URL? = STTEngineRelayConfiguration.baseURL,
        authorizer: STTEngineRelayAuthorizing = STTEngineRelayAuthorizer.shared,
        transport: @escaping Transport = DeepgramSTTRelayClient.defaultTransport
    ) {
        self.baseURL = baseURL
        self.authorizer = authorizer
        self.transport = transport
    }

    static let defaultTransport: Transport = { request, fileURL in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 120
        // A 20-minute recording uploads in one request; processing plus upload
        // must not be cut off by the default resource timeout.
        configuration.timeoutIntervalForResource = 900
        configuration.httpMaximumConnectionsPerHost = 1
        configuration.urlCache = nil
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        return try await session.upload(for: request, fromFile: fileURL)
    }

    func transcribe(
        audioFileURL: URL,
        request: DeepgramSTTRequest
    ) async throws -> DeepgramSTTTranscription {
        guard let baseURL else { throw DeepgramSTTError.relayNotConfigured }
        var components = URLComponents(
            url: baseURL.appendingPathComponent("v1/stt/transcribe"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = request.queryItems
        guard let url = components?.url else {
            throw DeepgramSTTError.relayNotConfigured
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        let headers = try await authorizer.authorizationHeaders(
            payloadFileURL: audioFileURL,
            path: url.path,
            baseURL: baseURL
        )
        for (name, value) in headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(urlRequest, audioFileURL)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DeepgramSTTError.transport
        }
        guard let http = response as? HTTPURLResponse else {
            throw DeepgramSTTError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw Self.error(from: http.statusCode, body: data)
        }
        return try DeepgramSTTResponseParser.transcription(from: data)
    }

    static func error(from status: Int, body: Data) -> DeepgramSTTError {
        let decoded = try? JSONDecoder().decode(DeepgramSTTRelayErrorBody.self, from: body)
        let code = decoded?.code ?? decoded?.error ?? ""
        switch status {
        case 401, 403:
            return .notAuthorized
        case 413:
            return .recordingTooLong(seconds: 0)
        case 429:
            return .rateLimited
        case 503 where code == "budget_paused":
            return .budgetPaused
        default:
            return .service(status: status, code: code)
        }
    }
}

// MARK: - Relay authorization

/// Supplies the short-lived relay credential for one request.
nonisolated protocol STTEngineRelayAuthorizing: Sendable {
    func authorizationHeaders(
        payloadFileURL: URL,
        path: String,
        baseURL: URL
    ) async throws -> [String: String]
}

/// App Attest device identity, in the contract of `tools/finalier-ai-relay`
/// (`src/app-attest.js`):
///
/// - `POST /v1/challenge` returns a signed one-time challenge (base64url, 32 bytes).
/// - Once per install the key is registered with `POST /v1/attest`
///   `{ keyId, attestation, challenge }`; the attestation's client data hash is
///   SHA-256 of the decoded challenge bytes.
/// - Every request carries `x-finalier-key-id`, `x-finalier-challenge` and
///   `x-finalier-assertion`, an assertion over SHA-256(body | challenge bytes).
///
/// Nothing here is a provider key, and the app bundle holds no relay secret.
actor STTEngineRelayAuthorizer: STTEngineRelayAuthorizing {
    static let shared = STTEngineRelayAuthorizer()

    private static let keyIDDefaultsKey = "finalier.aiRelay.attestKeyID"
    private static let registeredDefaultsKey = "finalier.aiRelay.attestKeyRegistered"
    private var registrationTask: Task<String, Error>?

    func authorizationHeaders(
        payloadFileURL: URL,
        path: String,
        baseURL: URL
    ) async throws -> [String: String] {
        let keyID = try await registeredKeyID(baseURL: baseURL)
        let challenge = try await Self.fetchChallenge(baseURL: baseURL)
        guard let challengeBytes = Self.base64URLDecoded(challenge) else {
            throw DeepgramSTTError.invalidResponse
        }
        let clientDataHash = try Self.requestClientDataHash(
            payloadFileURL: payloadFileURL,
            challengeBytes: challengeBytes
        )
        let assertion = try await Self.generateAssertion(
            keyID: keyID,
            clientDataHash: clientDataHash
        )
        return [
            "X-Finalier-Key-Id": keyID,
            "X-Finalier-Challenge": challenge,
            "X-Finalier-Assertion": assertion
        ]
    }

    // MARK: Registration

    private func registeredKeyID(baseURL: URL) async throws -> String {
        let defaults = UserDefaults.standard
        if let stored = defaults.string(forKey: Self.keyIDDefaultsKey), !stored.isEmpty,
           defaults.bool(forKey: Self.registeredDefaultsKey) {
            return stored
        }
        if let registrationTask {
            return try await registrationTask.value
        }
        let task = Task { [baseURL] in
            try await Self.registerDevice(baseURL: baseURL)
        }
        registrationTask = task
        defer { registrationTask = nil }
        return try await task.value
    }

    private static func registerDevice(baseURL: URL) async throws -> String {
        let keyID = try await attestKeyID()
        let challenge = try await fetchChallenge(baseURL: baseURL)
        guard let challengeBytes = base64URLDecoded(challenge) else {
            throw DeepgramSTTError.invalidResponse
        }
        let attestation: String
        #if canImport(DeviceCheck)
        do {
            let object = try await DCAppAttestService.shared.attestKey(
                keyID,
                clientDataHash: sha256(data: challengeBytes)
            )
            attestation = object.base64EncodedString()
        } catch {
            throw DeepgramSTTError.notAuthorized
        }
        #else
        throw DeepgramSTTError.notAuthorized
        #endif

        var request = URLRequest(url: baseURL.appendingPathComponent("v1/attest"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "keyId": keyID,
            "attestation": attestation,
            "challenge": challenge
        ])
        let response: URLResponse
        do {
            (_, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw DeepgramSTTError.transport
        }
        guard let http = response as? HTTPURLResponse else {
            throw DeepgramSTTError.invalidResponse
        }
        // 409: this key was registered before (for example by another relay
        // feature), which is the state this call wanted.
        guard (200..<300).contains(http.statusCode) || http.statusCode == 409 else {
            throw DeepgramSTTError.notAuthorized
        }
        UserDefaults.standard.set(true, forKey: registeredDefaultsKey)
        return keyID
    }

    private static func attestKeyID() async throws -> String {
        if let stored = UserDefaults.standard.string(forKey: keyIDDefaultsKey),
           !stored.isEmpty {
            return stored
        }
        #if canImport(DeviceCheck)
        let service = DCAppAttestService.shared
        guard service.isSupported else { throw DeepgramSTTError.notAuthorized }
        let keyID: String
        do {
            keyID = try await service.generateKey()
        } catch {
            throw DeepgramSTTError.notAuthorized
        }
        UserDefaults.standard.set(keyID, forKey: keyIDDefaultsKey)
        return keyID
        #else
        throw DeepgramSTTError.notAuthorized
        #endif
    }

    private static func fetchChallenge(baseURL: URL) async throws -> String {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/challenge"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw DeepgramSTTError.transport
        }
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let body = try? JSONDecoder().decode(ChallengeBody.self, from: data),
              !body.challenge.isEmpty else {
            throw DeepgramSTTError.invalidResponse
        }
        return body.challenge
    }

    private static func generateAssertion(
        keyID: String,
        clientDataHash: Data
    ) async throws -> String {
        #if canImport(DeviceCheck)
        do {
            let assertion = try await DCAppAttestService.shared.generateAssertion(
                keyID,
                clientDataHash: clientDataHash
            )
            return assertion.base64EncodedString()
        } catch {
            throw DeepgramSTTError.notAuthorized
        }
        #else
        throw DeepgramSTTError.notAuthorized
        #endif
    }

    private nonisolated struct ChallengeBody: Decodable {
        let challenge: String
    }

    // MARK: Client data

    /// SHA-256(body | challenge bytes): the relay's `verifyAssertion` input.
    /// The WAV is streamed, so a 20-minute recording is never held in memory.
    static func requestClientDataHash(
        payloadFileURL: URL,
        challengeBytes: Data
    ) throws -> Data {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: payloadFileURL)
        } catch {
            throw DeepgramSTTError.audioPreparationFailed
        }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let maybeChunk = try? handle.read(upToCount: 1 << 20)
            guard let chunk = maybeChunk ?? nil, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        hasher.update(data: challengeBytes)
        return Data(hasher.finalize())
    }

    /// Base64url without padding, as the relay issues challenges.
    static func base64URLDecoded(_ text: String) -> Data? {
        var base64 = text
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder == 1 { return nil }
        if remainder > 0 { base64 += String(repeating: "=", count: 4 - remainder) }
        return Data(base64Encoded: base64)
    }

    // MARK: Hashing

    static func sha256(data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }
}
