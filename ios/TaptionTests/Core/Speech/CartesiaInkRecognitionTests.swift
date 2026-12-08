import Foundation
import Testing
@testable import Taption

/// FNR1207A01: the cloud engine is opt-in and falls back to on-device
/// recognition. Every test uses a stand-in transport: nothing here reaches
/// the network, and the key is a made-up value.
@Suite struct CartesiaInkRecognitionTests {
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

    /// Shape of the documented batch response with word timestamps.
    private static let fixtureJSON = """
    {
      "type": "transcript",
      "request_id": "fixture",
      "text": "안녕하세요. 오늘은 자막을 만들어 봅니다 그리고 내보냅니다",
      "language": "ko",
      "duration": 9.5,
      "words": [
        {"word": "안녕하세요.", "start": 0.48, "end": 1.20},
        {"word": "오늘은", "start": 1.90, "end": 2.31},
        {"word": "자막을", "start": 2.31, "end": 2.80},
        {"word": "만들어", "start": 2.80, "end": 3.22},
        {"word": "봅니다", "start": 3.22, "end": 3.75},
        {"word": "그리고", "start": 5.10, "end": 5.52},
        {"word": "내보냅니다", "start": 5.52, "end": 6.40}
      ]
    }
    """

    private static func audioFile() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("CartesiaInkTests-\(UUID().uuidString)", isDirectory: true)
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
    ) -> CartesiaInkRecognitionRuntime {
        CartesiaInkRecognitionRuntime(transport: { request, bodyURL in
            calls.record(request, (try? Data(contentsOf: bodyURL)) ?? Data())
            if let failure { throw failure }
            let response = HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil
            )!
            return (Data(body.utf8), response)
        })
    }

    // MARK: 1. No key

    @Test func withoutAKeyNothingIsSentAndTheEngineReadsKeyRequired() async throws {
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
        #expect(CartesiaInkRoutePolicy.availability(hasKey: false) == .keyRequired)
        // Selected but no key: the run is the on-device run.
        #expect(CartesiaInkRoutePolicy.route(
            isSelected: true, hasKey: false, projectID: UUID(),
            hasProjectConsent: true, sendConfirmed: true
        ) == .onDevice(.keyRequired))
        #expect(!CartesiaInkRoutePolicy.canSelect(hasKey: false, transferConfirmed: true))
    }

    // MARK: 2. Normal response

    @Test func aNormalResponseBecomesChunksWithTheWordTimes() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let calls = Calls()
        let output = try await Self.runtime(calls: calls)
            .transcribe(audioURL: audio, localeIdentifier: "ko-KR", apiKey: Self.testKey)

        #expect(output.wordCount == 7)
        #expect(output.languageCode == "ko")
        #expect(output.reportedDuration == 9.5)
        // Sentence end, then a 1.35 s pause: three chunks, times untouched.
        #expect(output.chunks == [
            CartesiaInkChunk(startTime: 0.48, endTime: 1.20, text: "안녕하세요."),
            CartesiaInkChunk(startTime: 1.90, endTime: 3.75, text: "오늘은 자막을 만들어 봅니다"),
            CartesiaInkChunk(startTime: 5.10, endTime: 6.40, text: "그리고 내보냅니다")
        ])
        for (earlier, later) in zip(output.chunks, output.chunks.dropFirst()) {
            #expect(earlier.endTime <= later.startTime)
        }
    }

    @Test func theRequestNamesTheModelKoreanAndWordTimestampsAndCarriesOnlyAudio() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let calls = Calls()
        _ = try await Self.runtime(calls: calls)
            .transcribe(audioURL: audio, localeIdentifier: "ko-KR", apiKey: Self.testKey)

        let request = try #require(calls.firstRequest)
        #expect(calls.count == 1)
        #expect(request.url == URL(string: "https://api.cartesia.ai/stt"))
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "X-API-Key") == Self.testKey)
        #expect(request.value(forHTTPHeaderField: "Cartesia-Version") == "2026-08-14")
        #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)

        let body = String(decoding: try #require(calls.firstBody), as: UTF8.self)
        #expect(body.contains("name=\"model\"\r\n\r\nink-whisper\r\n"))
        #expect(body.contains("name=\"language\"\r\n\r\nko\r\n"))
        #expect(body.contains("name=\"timestamp_granularities[]\"\r\n\r\nword\r\n"))
        #expect(body.contains("filename=\"audio.wav\""))
        #expect(body.contains("RIFF-fake-audio-bytes"))
        // No source file name, no key in the body.
        #expect(!body.contains("extracted"))
        #expect(!body.contains(Self.testKey))
        // The body file is removed after the call.
        let leftovers = try FileManager.default
            .contentsOfDirectory(atPath: audio.deletingLastPathComponent().path)
        #expect(leftovers == ["extracted.wav"])
    }

    @Test func languageIsOmittedOnlyWhenUnknownAndWordsAreCleaned() {
        #expect(CartesiaInkAPI.languageCode(forLocaleIdentifier: "ko-KR") == "ko")
        #expect(CartesiaInkAPI.languageCode(forLocaleIdentifier: "en_US") == "en")
        #expect(CartesiaInkAPI.languageCode(forLocaleIdentifier: "ja") == "ja")
        #expect(CartesiaInkAPI.languageCode(forLocaleIdentifier: nil) == nil)
        #expect(CartesiaInkAPI.languageCode(forLocaleIdentifier: "") == nil)

        let chunks = CartesiaInkChunkMapper.chunks(from: [
            CartesiaInkWord(word: "  ", start: 0, end: 0.1),
            CartesiaInkWord(word: "second", start: 1.0, end: 1.4),
            CartesiaInkWord(word: "first", start: 0.5, end: 0.9),
            CartesiaInkWord(word: "bad", start: .nan, end: 2)
        ])
        #expect(chunks == [CartesiaInkChunk(startTime: 0.5, endTime: 1.4, text: "first second")])
        #expect(CartesiaInkChunkMapper.chunks(from: []).isEmpty)
    }

    @Test func aLongRunOfWordsIsSplitByLengthAndDuration() {
        let words = (0 ..< 40).map {
            CartesiaInkWord(word: "word\($0)", start: Double($0) * 0.5, end: Double($0) * 0.5 + 0.45)
        }
        let chunks = CartesiaInkChunkMapper.chunks(from: words)
        #expect(chunks.count > 1)
        for chunk in chunks {
            #expect(chunk.text.count <= CartesiaInkChunkMapper.maximumChunkCharacters)
            #expect(chunk.endTime - chunk.startTime <= CartesiaInkChunkMapper.maximumChunkDuration)
        }
        #expect(chunks.map(\.text).joined(separator: " ") == words.map(\.word).joined(separator: " "))
    }

    @Test func silenceIsAnEmptyResultAndTextWithoutWordTimesIsAFailure() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let silent = try await Self.runtime(body: "{\"text\": \"\", \"words\": []}", calls: Calls())
            .transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
        #expect(silent.chunks.isEmpty)
        await #expect(throws: CartesiaInkRecognitionError.noWordTimestamps) {
            _ = try await Self.runtime(body: "{\"text\": \"말은 있는데 시각이 없음\"}", calls: Calls())
                .transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
        }
        await #expect(throws: CartesiaInkRecognitionError.unreadableResponse) {
            _ = try await Self.runtime(body: "<html>", calls: Calls())
                .transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
        }
    }

    // MARK: 3. Failures fall back to on-device recognition

    @Test func everyFailureHasItsOwnCauseAndFallsBackOnDevice() async throws {
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        let cases: [(status: Int, failure: Error?, expected: CartesiaInkRecognitionError)] = [
            (401, nil, .unauthorized),
            (403, nil, .unauthorized),
            (429, nil, .rateLimited),
            (500, nil, .server(status: 500)),
            (503, nil, .server(status: 503)),
            (504, nil, .timedOut),
            (400, nil, .rejected(status: 400)),
            (200, URLError(.timedOut), .timedOut),
            (200, URLError(.notConnectedToInternet), .offline),
            (200, URLError(.networkConnectionLost), .offline),
            (200, URLError(.badServerResponse), .unreadableResponse)
        ]
        var notices: [String: String] = [:]
        for item in cases {
            var thrown: Error?
            do {
                _ = try await Self.runtime(status: item.status, calls: Calls(), failure: item.failure)
                    .transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
            } catch {
                thrown = error
            }
            let error = try #require(thrown)
            #expect(error as? CartesiaInkRecognitionError == item.expected)
            guard case let .runOnDevice(notice, reason) = CartesiaInkFallbackPolicy.decision(for: error) else {
                Issue.record("\(item.expected) must fall back to on-device recognition")
                continue
            }
            #expect(!notice.isEmpty)
            #expect(reason == item.expected.logToken)
            notices[reason] = notice
        }
        // No network, 401, 429, timeout and 5xx each tell the user something different.
        let distinct = Set(["offline", "unauthorized", "rate_limited", "timed_out", "server_error"]
            .compactMap { notices[$0] })
        #expect(distinct.count == 5)
        // The missing key also falls back, with its own notice.
        #expect(CartesiaInkFallbackPolicy.decision(for: CartesiaInkRecognitionError.missingKey)
            == .runOnDevice(notice: AppUIStrings.cartesiaFallbackMissingKey, reason: "missing_key"))
    }

    @Test func aRunTheUserStoppedDoesNotFallBack() async throws {
        #expect(CartesiaInkFallbackPolicy.decision(for: CancellationError()) == .stop)
        #expect(CartesiaInkFallbackPolicy.decision(for: URLError(.cancelled)) == .stop)
        let audio = try Self.audioFile()
        defer { try? FileManager.default.removeItem(at: audio.deletingLastPathComponent()) }
        await #expect(throws: CancellationError.self) {
            _ = try await Self.runtime(calls: Calls(), failure: URLError(.cancelled))
                .transcribe(audioURL: audio, localeIdentifier: "ko", apiKey: Self.testKey)
        }
    }

    // MARK: 4. The existing on-device path is unchanged; cloud is never the default

    @Test func aFreshInstallNeverRoutesToTheCloud() throws {
        let suite = "CartesiaInkTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CartesiaInkSelectionStore(defaults: defaults)
        let project = UUID()
        #expect(!store.isCloudEngineSelected)
        #expect(!store.isConsentGranted(projectID: project))
        // Even with a key, consent and a confirmed send, an unselected engine stays on device.
        #expect(CartesiaInkRoutePolicy.route(
            isSelected: store.isCloudEngineSelected, hasKey: true, projectID: project,
            hasProjectConsent: true, sendConfirmed: true
        ) == .onDevice(.notSelected))
    }

    @Test func theCloudRouteNeedsSelectionKeyProjectAndAConfirmedSend() {
        let project = UUID()
        func route(_ selected: Bool, _ key: Bool, _ id: UUID?, _ consent: Bool, _ confirmed: Bool)
            -> CartesiaInkRoutePolicy.Route {
            CartesiaInkRoutePolicy.route(
                isSelected: selected, hasKey: key, projectID: id,
                hasProjectConsent: consent, sendConfirmed: confirmed
            )
        }
        #expect(route(true, true, nil, true, true) == .onDevice(.noProject))
        #expect(route(true, true, project, false, false) == .askBeforeSending(needsProjectConsent: true))
        #expect(route(true, true, project, true, false) == .askBeforeSending(needsProjectConsent: false))
        #expect(route(true, true, project, true, true) == .cloud)
        // Exhaustive: `.cloud` appears only when all of them hold.
        for selected in [false, true] {
            for key in [false, true] {
                for id in [nil, project] as [UUID?] {
                    for consent in [false, true] {
                        for confirmed in [false, true] {
                            let isCloud = route(selected, key, id, consent, confirmed) == .cloud
                            #expect(isCloud == (selected && key && id != nil && confirmed))
                        }
                    }
                }
            }
        }
        #expect(CartesiaInkRoutePolicy.canSelect(hasKey: true, transferConfirmed: true))
        #expect(!CartesiaInkRoutePolicy.canSelect(hasKey: true, transferConfirmed: false))
    }

    @Test func consentIsPerProjectAndTheChoiceIsKeptOnThisDevice() throws {
        let suite = "CartesiaInkTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CartesiaInkSelectionStore(defaults: defaults)
        let first = UUID(), second = UUID()
        store.setConsent(true, projectID: first)
        store.isCloudEngineSelected = true
        let reopened = CartesiaInkSelectionStore(defaults: try #require(UserDefaults(suiteName: suite)))
        #expect(reopened.isCloudEngineSelected)
        #expect(reopened.isConsentGranted(projectID: first))
        #expect(!reopened.isConsentGranted(projectID: second))
        reopened.setConsent(false, projectID: first)
        reopened.isCloudEngineSelected = false
        #expect(!store.isConsentGranted(projectID: first))
        #expect(!store.isCloudEngineSelected)
    }

    @Test func theCatalogKeepsOnDeviceRecognitionPrimary() throws {
        let cloud = try #require(WhisperRecognitionBackendCatalog.descriptor(for: .cartesiaInk))
        #expect(cloud.networkPolicy == .networkRuntimeRequired)
        #expect(cloud.supportsTimestamps)
        #expect(!cloud.supportsStreaming)
        #expect(!cloud.isPrimaryV1Candidate)
        #expect(WhisperRecognitionBackendCatalog.primaryBackendID == .whisperKit)
        #expect(WhisperRecognitionBackendCatalog.primary.id == .whisperKit)
        #expect(!WhisperRecognitionBackendCatalog.v1RuntimeCandidates.contains { $0.id == .cartesiaInk })
        #expect(WhisperRecognitionBackendCatalog.cloudOptInBackends.map(\.id) == [.cartesiaInk])
        #expect(!WhisperRecognitionBackendSpikeCatalog.releaseCandidateIDs().contains(.cartesiaInk))
        // No recognition model the user can pick maps to the cloud backend.
        #expect(!WhisperRecognitionModelID.allCases.map(\.rawValue).contains { $0.contains("cartesia") })
    }

    @Test func theKeyIsNormalizedBeforeItIsStored() {
        #expect(CartesiaInkKeychainCredentialStore.normalized("  abc123  ") == "abc123")
        #expect(CartesiaInkKeychainCredentialStore.normalized("") == nil)
        #expect(CartesiaInkKeychainCredentialStore.normalized("two words") == nil)
        #expect(CartesiaInkKeychainCredentialStore.normalized(String(repeating: "k", count: 513)) == nil)
    }

    @Test func theSendSummaryStatesAudioOnly() {
        #expect(CartesiaInkSendSummary.sendsExtractedAudioOnly)
        #expect(!CartesiaInkSendSummary.sendsVideo)
        #expect(!CartesiaInkSendSummary.sendsFileOrProjectName)
        #expect(CartesiaInkSendSummary.destinationName == "Cartesia")
    }
}
