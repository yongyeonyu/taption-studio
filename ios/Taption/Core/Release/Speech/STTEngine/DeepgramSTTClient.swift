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

/// App Attest device identity, as the external AI policy requires.
///
/// One attestation per install: `DCAppAttestService` generates a key, the relay
/// verifies the attestation against Apple's root and issues a short-lived
/// device token. Every request then carries an assertion over the payload's
/// SHA-256 plus a one-time nonce. Nothing here is a provider key, and the app
/// bundle holds no long-lived relay secret.
actor STTEngineRelayAuthorizer: STTEngineRelayAuthorizing {
    static let shared = STTEngineRelayAuthorizer()

    private let keyIDDefaultsKey = "finalier.aiRelay.attestKeyID"
    private var deviceToken: String?
    private var deviceTokenExpiry: Date?
    private var registrationTask: Task<(token: String, expiry: Date), Error>?

    func authorizationHeaders(
        payloadFileURL: URL,
        path: String,
        baseURL: URL
    ) async throws -> [String: String] {
        let token = try await validDeviceToken(baseURL: baseURL)
        let keyID = try await attestKeyID()
        let payloadHash = try Self.sha256(ofFileAt: payloadFileURL)
        let nonce = UUID().uuidString
        let clientDataHash = Self.sha256(
            data: payloadHash + Data(nonce.utf8)
        )
        let assertion = try await generateAssertion(
            keyID: keyID,
            clientDataHash: clientDataHash
        )
        return [
            "Authorization": "Bearer \(token)",
            "X-Finalier-Path": path,
            "X-Finalier-Key-Id": keyID,
            "X-Finalier-Nonce": nonce,
            "X-Finalier-Assertion": assertion
        ]
    }

    // MARK: Token

    private func validDeviceToken(baseURL: URL) async throws -> String {
        if let deviceToken, let deviceTokenExpiry, deviceTokenExpiry > Date() {
            return deviceToken
        }
        if let registrationTask {
            let result = try await registrationTask.value
            deviceToken = result.token
            deviceTokenExpiry = result.expiry
            return result.token
        }
        let task = Task { [baseURL] in
            try await Self.registerDevice(baseURL: baseURL)
        }
        registrationTask = task
        do {
            let result = try await task.value
            registrationTask = nil
            deviceToken = result.token
            deviceTokenExpiry = result.expiry
            return result.token
        } catch {
            registrationTask = nil
            throw error
        }
    }

    private func attestKeyID() async throws -> String {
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

    private func generateAssertion(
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

    /// One challenge → attestation → 24-hour device token.
    private static func registerDevice(
        baseURL: URL
    ) async throws -> (token: String, expiry: Date) {
        let challengeURL = baseURL.appendingPathComponent("v1/attest/challenge")
        let challengeData: Data
        do {
            (challengeData, _) = try await URLSession.shared.data(from: challengeURL)
        } catch {
            throw DeepgramSTTError.transport
        }
        guard let challenge = try? JSONDecoder().decode(
            ChallengeBody.self,
            from: challengeData
        ), !challenge.challenge.isEmpty else {
            throw DeepgramSTTError.invalidResponse
        }
        let keyID = try await sharedAttestKeyID()
        let clientDataHash = Self.sha256(data: Data(challenge.challenge.utf8))
        let attestation: String
        #if canImport(DeviceCheck)
        do {
            let object = try await DCAppAttestService.shared.attestKey(
                keyID,
                clientDataHash: clientDataHash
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
            "challenge": challenge.challenge
        ])
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw DeepgramSTTError.transport
        }
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw DeepgramSTTError.notAuthorized
        }
        guard let body = try? JSONDecoder().decode(TokenBody.self, from: data),
              !body.token.isEmpty else {
            throw DeepgramSTTError.invalidResponse
        }
        let lifetime = max(60, body.expiresIn ?? 86_400)
        return (body.token, Date().addingTimeInterval(TimeInterval(lifetime)))
    }

    private static func sharedAttestKeyID() async throws -> String {
        if let stored = UserDefaults.standard.string(
            forKey: "finalier.aiRelay.attestKeyID"
        ), !stored.isEmpty {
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
        UserDefaults.standard.set(keyID, forKey: "finalier.aiRelay.attestKeyID")
        return keyID
        #else
        throw DeepgramSTTError.notAuthorized
        #endif
    }

    private nonisolated struct ChallengeBody: Decodable {
        let challenge: String
    }

    private nonisolated struct TokenBody: Decodable {
        let token: String
        let expiresIn: Int?

        private enum CodingKeys: String, CodingKey {
            case token
            case expiresIn = "expires_in"
        }
    }

    // MARK: Hashing

    static func sha256(ofFileAt url: URL) throws -> Data {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: url)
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
        return Data(hasher.finalize())
    }

    static func sha256(data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }
}
