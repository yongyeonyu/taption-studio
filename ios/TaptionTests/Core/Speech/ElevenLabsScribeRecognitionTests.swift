@preconcurrency import AVFoundation
import Foundation
import Testing
@testable import Taption

/// ELB1209A01: ElevenLabs Scribe is a second opt-in cloud provider in the
/// Cartesia frame. Every test uses a stand-in transport: nothing here reaches
/// the network, and the key is a made-up value.
@Suite struct ElevenLabsScribeRecognitionTests {
    private static let testKey = "test-user-key"

    private final class Calls: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [URLRequest] = []
        private var bodies: [Data] = []
        var count: Int { lock.withLock { requests.count } }
        var firstRequest: URLRequest? { lock.withLock { requests.first } }
        var firstBody: Data? { lock.withLock { bodies.first } }
        func record(_ request: URLRequest, _ body: Data) {
            lock.withLock { requests.append(request); bodies.append(body) }
        }
    }

    /// Shape of the documented response: words, spacing and an audio event,
    /// out of order, one word without times.
    private static let fixtureJSON = """
    {
      "language_code": "kor",
      "language_probability": 0.97,
      "text": "안녕하세요. (웃음) 오늘은 자막을 만들어 봅니다",
      "audio_duration_secs": 6.5,
      "words": [
        {"text": "오늘은", "type": "word", "start": 1.90, "end": 2.31, "speaker_id": "speaker_0", "logprob": -0.1},
        {"text": " ", "type": "spacing", "start": 1.20, "end": 1.90, "logprob": 0},
        {"text": "안녕하세요.", "type": "word", "start": 0.48, "end": 1.20, "speaker_id": "speaker_0", "logprob": -0.1},
        {"text": "(웃음)", "type": "audio_event", "start": 1.30, "end": 1.80, "logprob": -0.2},
        {"text": "자막을", "type": "word", "start": 2.31, "end": 2.80, "logprob": -0.1},
        {"text": "만들어", "type": "word", "start": 2.80, "end": 3.22, "logprob": -0.1},
        {"text": "봅니다", "type": "word", "start": 3.22, "end": 3.75, "logprob": -0.1},
        {"text": "흠", "type": "word", "start": null, "end": null, "logprob": -0.1}
      ]
    }
    """

    private static func audioFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ElevenLabsScribeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("extracted.wav")
        try Data("RIFF-fake-audio-bytes".utf8).write(to: url)
        return url
    }

    private static func runtime(
        status: Int = 200,
        body: String = fixtureJSON,
        calls: Calls,
        failure: Error? = nil
    ) -> ElevenLabsScribeRecognitionRuntime {
        ElevenLabsScribeRecognitionRuntime(transport: { request, bodyURL in
            calls.record(request, (try? Data(contentsOf: bodyURL)) ?? Data())
            if let failure { throw failure }
            let response = HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil
            )!
            return (Data(body.utf8), response)
        })
    }

    @Test func withoutAKeyNothingIsSent() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let calls = Calls()
        for key in [nil, "", "   "] as [String?] {
            await #expect(throws: CartesiaInkRecognitionError.missingKey) {
                _ = try await Self.runtime(calls: calls)
                    .transcribe(audioURL: audio, localeIdentifier: "ko-KR", apiKey: key)
            }
        }
        #expect(calls.count == 0)
    }

    @Test func onlySpokenWordsWithTimesBecomeSubtitleChunks() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let output = try await Self.runtime(calls: Calls())
            .transcribe(audioURL: audio, localeIdentifier: "ko-KR", apiKey: Self.testKey)
        // Spacing, the audio event and the untimed word are dropped; order is by time.
        #expect(output.wordCount == 5)
        #expect(output.chunks == [
            CartesiaInkChunk(startTime: 0.48, endTime: 1.20, text: "안녕하세요."),
            CartesiaInkChunk(startTime: 1.90, endTime: 3.75, text: "오늘은 자막을 만들어 봅니다")
        ])
        #expect(!output.chunks.contains { $0.text.contains("(웃음)") })
        #expect(output.languageCode == "ko")
        #expect(output.reportedDuration == 6.5)
    }

    @Test func theRequestCarriesTheDocumentedFieldsAndOnlyTheAudio() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let calls = Calls()
        _ = try await Self.runtime(calls: calls)
            .transcribe(audioURL: audio, localeIdentifier: "ko-KR", apiKey: Self.testKey)
        let request = try #require(calls.firstRequest)
        #expect(request.url == URL(string: "https://api.elevenlabs.io/v1/speech-to-text"))
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "xi-api-key") == Self.testKey)
        let body = String(decoding: try #require(calls.firstBody), as: UTF8.self)
        func field(_ name: String, _ value: String) -> Bool {
            body.contains("name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        #expect(field("model_id", "scribe_v3"))
        #expect(field("language_code", "ko"))
        #expect(field("timestamps_granularity", "word"))
        #expect(field("tag_audio_events", "false"))
        #expect(field("no_verbatim", "false"))
        #expect(field("diarize", "false"))
        #expect(body.contains("filename=\"audio.wav\""))
        #expect(!body.contains("extracted"))
        #expect(body.contains("RIFF-fake-audio-bytes"))
        #expect(!body.contains("keyterms"))
    }

    @Test func returnedLanguageCodesMapToTheAppsLocales() {
        #expect(ElevenLabsScribeAPI.localeIdentifier(forResponseLanguage: "kor") == "ko")
        #expect(ElevenLabsScribeAPI.localeIdentifier(forResponseLanguage: "eng") == "en")
        #expect(ElevenLabsScribeAPI.localeIdentifier(forResponseLanguage: "en") == "en")
        #expect(ElevenLabsScribeAPI.localeIdentifier(forResponseLanguage: "xyz") == nil)
        #expect(ElevenLabsScribeAPI.localeIdentifier(forResponseLanguage: nil) == nil)
    }

    @Test func failuresFallBackOnDeviceWithANoticeNamingElevenLabs() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let cases: [(Int, CartesiaInkRecognitionError, String)] = [
            (401, .unauthorized, AppUIStrings.elevenLabsFallbackUnauthorized),
            (429, .rateLimited, AppUIStrings.elevenLabsFallbackRateLimited),
            (504, .timedOut, AppUIStrings.elevenLabsFallbackTimedOut),
            (500, .server(status: 500), AppUIStrings.elevenLabsFallbackServer),
            (422, .rejected(status: 422), AppUIStrings.elevenLabsFallbackServer)
        ]
        for (status, expected, notice) in cases {
            do {
                _ = try await Self.runtime(status: status, body: "{\"detail\":[]}", calls: Calls())
                    .transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
                Issue.record("status \(status) should fail")
            } catch {
                #expect(error as? CartesiaInkRecognitionError == expected)
                #expect(CartesiaInkFallbackPolicy.decision(for: error, provider: .elevenLabsScribe)
                    == .runOnDevice(notice: notice, reason: expected.logToken))
            }
        }
        // Speech with no word times cannot be placed: it fails, then on device.
        await #expect(throws: CartesiaInkRecognitionError.noWordTimestamps) {
            _ = try await Self.runtime(
                body: "{\"language_code\":\"ko\",\"language_probability\":1,\"text\":\"말\",\"words\":[]}",
                calls: Calls()
            ).transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
        }
        // Stopping is not a failure: no fallback.
        #expect(CartesiaInkFallbackPolicy.decision(for: CancellationError(), provider: .elevenLabsScribe) == .stop)
        // The missing-key notice names the provider the user chose.
        #expect(CartesiaInkRecognitionError.missingKey.userMessage(for: .elevenLabsScribe)
            == AppUIStrings.elevenLabsFallbackMissingKey)
        #expect(CartesiaInkRecognitionError.missingKey.userMessage == AppUIStrings.cartesiaFallbackMissingKey)
    }

    // MARK: Providers share the frame but not their choice, consent or key

    private final class MemoryCredentials: CartesiaInkCredentialStoring, @unchecked Sendable {
        private let lock = NSLock()
        private var key: String?
        init(key: String? = nil) { self.key = key }
        func readKey() -> String? { lock.withLock { key } }
        func saveKey(_ key: String) throws { lock.withLock { self.key = key } }
        func deleteKey() throws { lock.withLock { key = nil } }
    }

    private static func stores(suite: String) throws -> [CloudSTTProvider: CartesiaInkSelectionStore] {
        let defaults = try #require(UserDefaults(suiteName: suite))
        return Dictionary(uniqueKeysWithValues: CloudSTTProvider.allCases.map {
            ($0, CartesiaInkSelectionStore(defaults: defaults, provider: $0))
        })
    }

    @Test func choosingOneProviderTurnsTheOtherOffAndConsentStaysPerProvider() throws {
        let suite = "ElevenLabsScribeTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let stores = try Self.stores(suite: suite)
        #expect(CloudSTTProviderSelection.selectedProvider(stores: stores) == nil)
        CloudSTTProviderSelection.select(.cartesiaInk, stores: stores)
        #expect(CloudSTTProviderSelection.selectedProvider(stores: stores) == .cartesiaInk)
        CloudSTTProviderSelection.select(.elevenLabsScribe, stores: stores)
        #expect(stores[.cartesiaInk]?.isCloudEngineSelected == false)
        #expect(CloudSTTProviderSelection.selectedProvider(stores: stores) == .elevenLabsScribe)

        let project = UUID()
        stores[.cartesiaInk]?.setConsent(true, projectID: project)
        #expect(stores[.elevenLabsScribe]?.isConsentGranted(projectID: project) == false)
        // Cartesia keeps the preference and Keychain names it shipped with.
        #expect(CartesiaInkSelectionStore.selectedKey == "finalier.cloudSTT.cartesia.selected.v1")
        #expect(CartesiaInkKeychainCredentialStore.service == "com.taption.studio.cloud-stt.cartesia-key")
        #expect(CartesiaInkKeychainCredentialStore(provider: .elevenLabsScribe).service
            == "com.taption.studio.cloud-stt.elevenlabs-key")
    }

    @MainActor
    private static func gate(
        suite: String,
        select provider: CloudSTTProvider?,
        cartesiaKey: String?,
        elevenLabsKey: String?,
        elevenLabsRuntime: ElevenLabsScribeRecognitionRuntime = .init()
    ) throws -> CartesiaInkRunGate {
        let stores = try Self.stores(suite: suite)
        if let provider { CloudSTTProviderSelection.select(provider, stores: stores) }
        return CartesiaInkRunGate(
            selection: try #require(stores[.cartesiaInk]),
            credentials: MemoryCredentials(key: cartesiaKey),
            runtime: CartesiaInkRecognitionRuntime(transport: { _, _ in
                Issue.record("Cartesia must not be called")
                throw URLError(.badServerResponse)
            }),
            elevenLabsSelection: try #require(stores[.elevenLabsScribe]),
            elevenLabsCredentials: MemoryCredentials(key: elevenLabsKey),
            elevenLabsRuntime: elevenLabsRuntime,
            connections: CloudSTTConnectionStore(defaults: try #require(UserDefaults(suiteName: suite)))
        )
    }

    @Test @MainActor func theGateRoutesWithTheChosenProvidersKeyAndConsent() throws {
        let suite = "ElevenLabsScribeTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let project = UUID()
        // Nothing chosen: on device, whatever keys exist.
        #expect(try Self.gate(suite: suite, select: nil, cartesiaKey: Self.testKey, elevenLabsKey: Self.testKey)
            .route(projectID: project, sendConfirmed: true) == .onDevice(.notSelected))
        // ElevenLabs chosen: a Cartesia key does not stand in for its key.
        let noKey = try Self.gate(suite: suite, select: .elevenLabsScribe, cartesiaKey: Self.testKey, elevenLabsKey: nil)
        #expect(noKey.selectedProvider == .elevenLabsScribe)
        #expect(noKey.route(projectID: project, sendConfirmed: true) == .onDevice(.keyRequired))
        // Consent given to Cartesia does not cover ElevenLabs.
        let ready = try Self.gate(suite: suite, select: .elevenLabsScribe, cartesiaKey: nil, elevenLabsKey: Self.testKey)
        ready.selections[.cartesiaInk]?.setConsent(true, projectID: project)
        #expect(ready.route(projectID: project, sendConfirmed: false)
            == .askBeforeSending(needsProjectConsent: true))
        ready.selections[.elevenLabsScribe]?.setConsent(true, projectID: project)
        #expect(ready.route(projectID: project, sendConfirmed: false)
            == .askBeforeSending(needsProjectConsent: false))
        #expect(ready.route(projectID: project, sendConfirmed: true) == .cloud)
    }

    @Test @MainActor func theGateSendsToElevenLabsAndLabelsTheChunks() async throws {
        let suite = "ElevenLabsScribeTests.\(UUID().uuidString)"
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ElevenLabsScribeTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let caf = directory.appendingPathComponent("WhisperRecognition-test.caf")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let file = try AVAudioFile(forWriting: caf, settings: format.settings)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 8_000))
        buffer.frameLength = 8_000
        try file.write(from: buffer)
        let wav = caf.deletingPathExtension()
            .appendingPathExtension(CloudSTTProvider.elevenLabsScribe.temporaryAudioExtension)

        let calls = Calls()
        let gate = try Self.gate(
            suite: suite, select: .elevenLabsScribe, cartesiaKey: nil, elevenLabsKey: Self.testKey,
            elevenLabsRuntime: Self.runtime(calls: calls)
        )
        let output = try await gate.transcribe(
            extractedAudioURL: caf, wavURL: wav, localeIdentifier: "ko-KR",
            mediaDurationSeconds: 6.5, provider: .elevenLabsScribe
        )
        #expect(calls.count == 1)
        #expect(output.chunks.map(\.text) == ["안녕하세요.", "오늘은 자막을 만들어 봅니다"])
        #expect(output.chunks.allSatisfy { $0.backend == .elevenLabsScribe && $0.isFinal })
        #expect(AppleSpeechAutoCaptionBackend.elevenLabsScribe.sourceLabel == "ElevenLabs Scribe")
        #expect(output.resolvedLocaleIdentifier == "ko")
    }

    @Test func theCatalogKeepsElevenLabsAnOptInCloudBackend() throws {
        let cloud = try #require(WhisperRecognitionBackendCatalog.descriptor(for: .elevenLabsScribe))
        #expect(cloud.networkPolicy == .networkRuntimeRequired)
        #expect(cloud.supportsTimestamps)
        #expect(!cloud.isPrimaryV1Candidate)
        #expect(WhisperRecognitionBackendCatalog.primaryBackendID == .whisperKit)
        #expect(!WhisperRecognitionBackendCatalog.v1RuntimeCandidates.contains { $0.id == .elevenLabsScribe })
        #expect(!WhisperRecognitionBackendSpikeCatalog.releaseCandidateIDs().contains(.elevenLabsScribe))
    }
}
