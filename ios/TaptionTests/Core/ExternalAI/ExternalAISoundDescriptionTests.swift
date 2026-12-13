import AVFoundation
import Foundation
import Testing
@testable import Taption

// FEAT-028 Phase 3 sound descriptions (ADR BYOA1213P3 decision 5): on-device
// detection, attachment to rows, the wording request and one-Undo apply. No
// test touches the network or a real key.
private final class KeyStore: ExternalAICredentialStoring, @unchecked Sendable {
    func readKey(for provider: AIProviderID) throws -> String? { "test-placeholder-key-not-real" }
    func saveKey(_ key: String, for provider: AIProviderID) throws {}
    func deleteKey(for provider: AIProviderID) throws {}
}

private final class HTTP: ExternalAIHTTPClient, @unchecked Sendable {
    let status: Int, body: String
    init(_ status: Int, _ body: String) { self.status = status; self.body = body }
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

private final class Describer: ExternalAISoundDescribing, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }
    func describeSounds(_ chunk: ExternalAISoundDescriptionChunk) async
        -> Result<[ExternalAISoundDescriptionCue], ExternalAITransportFailure> {
        lock.withLock { _calls += 1 }
        return .success(chunk.items.indices.map { .init(n: $0, cue: chunk.items[$0].kind == .laughter ? "웃음" : "박수") })
    }
}

private final class Consent: ExternalAIConsentStoring, @unchecked Sendable {
    let projectID = UUID()
    func isConsentGranted(projectID: UUID) -> Bool { projectID == self.projectID }
    func setConsent(_ granted: Bool, projectID: UUID) {}
}

private func window(_ start: TimeInterval, _ kind: SoundEventKind, _ value: Double) -> SoundClassificationWindow {
    SoundClassificationWindow(start: start, duration: 1, confidences: [kind: value])
}

private func row(_ start: TimeInterval, _ end: TimeInterval, _ text: String) -> ExternalAISoundDescriptionRow {
    ExternalAISoundDescriptionRow(id: UUID(), start: start, end: end, text: text)
}

@MainActor
struct ExternalAISoundDescriptionTests {
    @Test func confidentNearbyWindowsMergeAndBlipsAreDropped() {
        let events = SoundEventMerger.events(from: [
            window(0, .laughter, 0.9), window(0.5, .laughter, 0.7), window(1.8, .laughter, 0.8), // one event 0–2.8
            window(5, .laughter, 0.3),                                                          // not confident
            window(8, .applause, 0.95),                                                         // 1 s event
            SoundClassificationWindow(start: 12, duration: 0.4, confidences: [.music: 0.9])     // too short
        ])
        #expect(events == [
            SoundEvent(kind: .laughter, start: 0, end: 2.8, confidence: 0.9),
            SoundEvent(kind: .applause, start: 8, end: 9, confidence: 0.95)
        ])
    }

    @Test func everyMappedLabelIsKnownToTheBuiltInClassifier() throws {
        let known = try SoundEventDetector.knownClassifierLabels()
        for kind in SoundEventKind.allCases {
            #expect(kind.classifierLabels.isSubset(of: known), "\(kind): \(kind.classifierLabels.subtracting(known))")
        }
    }

    @Test func detectorReadsRealAudioOnTheDeviceAndFindsNoSoundInSilence() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("silence-\(UUID().uuidString).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 44_100 * 4))
        buffer.frameLength = 44_100 * 4
        try file.write(from: buffer)
        let events = try await SoundEventDetector.detect(in: AVURLAsset(url: url))
        #expect(events.isEmpty)

        let video = AVMutableComposition()
        await #expect(throws: SoundEventDetectionError.noAudioTrack) {
            try await SoundEventDetector.detect(in: video)
        }
    }

    @Test func eventsAttachToTheOverlappingOrNearestRowOncePerRow() {
        let a = row(0, 2, "hello"), b = row(2, 4, "[music] on"), c = row(4, 6, "funny"), d = row(10, 12, "later")
        let snapshot = ExternalAISoundDescriptionSnapshot(
            sourceRevision: 1, language: "en",
            events: [
                SoundEvent(kind: .laughter, start: 4.5, end: 5.5, confidence: 0.9),  // overlaps c
                SoundEvent(kind: .applause, start: 5, end: 6, confidence: 0.9),      // c already taken
                SoundEvent(kind: .music, start: 2, end: 4, confidence: 0.9),         // only b overlaps and it is bracketed; a touches it
                SoundEvent(kind: .applause, start: 12.3, end: 13.3, confidence: 0.9),// 0.3 s after d
                SoundEvent(kind: .cheering, start: 20, end: 21, confidence: 0.9)     // nothing nearby
            ],
            rows: [a, b, c, d]
        )
        #expect(snapshot.items.map(\.rowID) == [a.id, c.id, d.id])
        #expect(snapshot.items.map(\.kind) == [.music, .laughter, .applause])
    }

    @Test func cueOutsideTheContractIsRejectedAndUnusableCuesAreDropped() throws {
        let chunk = ExternalAISoundDescriptionChunk(language: "ko", items: [
            .init(rowID: UUID(), kind: .laughter, text: "재밌다"),
            .init(rowID: UUID(), kind: .applause, text: "감사합니다"),
            .init(rowID: UUID(), kind: .music, text: "시작")
        ])
        #expect(ExternalAISoundDescriptionTask.changes(from: [.init(n: 3, cue: "x")], for: chunk) == nil)
        #expect(ExternalAISoundDescriptionTask.changes(from: [.init(n: 0, cue: "a"), .init(n: 0, cue: "b")], for: chunk) == nil)
        let changes = try #require(ExternalAISoundDescriptionTask.changes(from: [
            .init(n: 0, cue: " 웃음 "),
            .init(n: 1, cue: "[박수]"),
            .init(n: 2, cue: String(repeating: "음", count: 30))
        ], for: chunk))
        #expect(changes.map(\.after) == ["[웃음] 재밌다"])
    }

    @Test func requestCarriesSoundKindAndLineOnly() throws {
        let item = ExternalAISoundDescriptionItem(rowID: UUID(), kind: .laughter, text: "재밌다")
        let request = try ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(200, ""))
            .soundDescriptionRequest(.init(language: "ko", items: [item]), key: "k")
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        let content = try #require(messages.first?["content"] as? String)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(content.utf8)) as? [String: Any])
        let sounds = try #require(payload["sounds"] as? [[String: Any]])
        #expect(sounds.count == 1 && Set(sounds[0].keys) == ["n", "sound", "line"])
        #expect(sounds[0]["sound"] as? String == "laughter")
        #expect(!String(decoding: request.httpBody!, as: UTF8.self).contains(item.rowID.uuidString))
    }

    @Test func outcomeAcceptsOnlyACompleteAnswer() async {
        let chunk = ExternalAISoundDescriptionChunk(language: nil, items: [])
        func outcome(_ status: Int, _ body: String) async -> Result<[ExternalAISoundDescriptionCue], ExternalAITransportFailure> {
            await ExternalAIClaudeTransport(credentials: KeyStore(), http: HTTP(status, body)).describeSounds(chunk)
        }
        func message(_ stop: String) -> String {
            #"{"content":[{"type":"text","text":"{\"cues\":[{\"n\":0,\"cue\":\"laughs\"}]}"}],"stop_reason":"\#(stop)"}"#
        }
        #expect(await outcome(200, message("end_turn")) == .success([.init(n: 0, cue: "laughs")]))
        #expect(await outcome(200, message("max_tokens")) == .failure(.unexpectedResponse))
        #expect(await outcome(401, #"{"error":{"type":"authentication_error"}}"#) == .failure(.invalidCredential))
    }

    @Test func detectedCuesApplyAsOneUndoAndKeepTiming() async throws {
        let model = ContentViewModel(previewMode: true)
        let first = SubtitleSegment(index: 1, start: 0, end: 2, text: "that is funny")
        let second = SubtitleSegment(index: 2, start: 2, end: 4, text: "thank you all")
        let third = SubtitleSegment(index: 3, start: 4, end: 6, text: "next")
        model.subtitles = [first, second, third]

        let consent = Consent()
        let describer = Describer()
        let session = ExternalAISoundDescriptionSession(
            consent: consent, describer: describer,
            detect: { _ in [
                SoundEvent(kind: .laughter, start: 0.5, end: 1.5, confidence: 0.9),
                SoundEvent(kind: .applause, start: 2.5, end: 3.5, confidence: 0.9)
            ] }
        )
        session.document = .init(
            captions: model.subtitles, revision: 1, language: "ko", projectID: consent.projectID,
            bulkEdit: SubtitleBulkTextEditBridge { model.applySubtitleBulkTextEdits($0, kind: $1) },
            audio: SoundEventAudioSourceBridge { AVMutableComposition() }
        )
        #expect(session.snapshot == nil)
        session.coordinator.prepare()
        #expect(session.coordinator.state == .idle)

        session.findSounds()
        await session.waitForDetection()
        #expect(describer.calls == 0)
        #expect(session.snapshot?.items.map(\.rowID) == [first.id, second.id])

        session.coordinator.prepare()
        session.coordinator.confirmSend()
        await session.coordinator.waitForRun()
        guard case .proposalReady(let proposal) = session.coordinator.state else {
            Issue.record("expected a proposal, got \(session.coordinator.state)")
            return
        }
        session.coordinator.accept(Set(proposal.changes.map(\.id)))
        #expect(session.coordinator.state == .applied(count: 2))
        #expect(model.subtitles.map(\.text) == ["[웃음] that is funny", "[박수] thank you all", "next"])
        #expect(model.subtitles.map(\.start) == [0, 2, 4] && model.subtitles.map(\.end) == [2, 4, 6])
        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles.map(\.text) == [first.text, second.text, third.text])

        // Any edit after detection: find again before anything can be sent.
        session.document.revision = 2
        #expect(session.snapshot == nil)
    }
}
