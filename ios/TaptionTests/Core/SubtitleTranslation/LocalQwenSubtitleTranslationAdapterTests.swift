import Foundation
import TaptionSpeechRuntimeKit
import Testing
@testable import Taption

// The app target compiles with `default-isolation = MainActor`, so the
// adapter and its runtime protocol are main-actor isolated. The suite has to
// run there too (the sibling `SubtitleLearningProposalCoordinatorTests` already
// does) rather than leaving each test to hop across the boundary.
@MainActor
@Suite("Local Qwen subtitle translation adapter")
struct LocalQwenSubtitleTranslationAdapterTests {
    @Test
    func validRuntimeProposalIsReturnedWithMatchingProvenance() async throws {
        let request = Self.makeRequest()
        let runtime = FakeRuntime(proposal: Self.makeProposal(for: request))
        let adapter = LocalQwenSubtitleTranslationAdapter(
            runtime: runtime,
            modelID: .qwen3_1_7b_4bit
        )

        let proposal = try await adapter.translate(request: request)

        #expect(proposal == Self.makeProposal(for: request))
        let state = await adapter.state
        guard case .completed(let provenance) = state else {
            Issue.record("A valid proposal must finish in the completed state")
            return
        }
        #expect(provenance.modelID == .qwen3_1_7b_4bit)
        #expect(provenance.modelRevision == AIModelCatalogStore
            .descriptor(for: .qwen3_1_7b_4bit)?.revision)
        #expect(provenance.requestID == request.requestID)
        #expect(provenance.generationID == request.generationID)
        #expect(provenance.sourceRevision == request.sourceRevision)
        #expect(provenance.providerID == request.providerID)
        #expect(provenance.sourceCueIDs == request.sourceSegments.map(\.id))
        #expect(provenance.sourceCueCount == request.sourceSegments.count)
        #expect(await runtime.unloadCount == 0)
    }

    @Test
    func malformedOrStaleProposalIsRejectedWithoutACompletedState() async {
        let request = Self.makeRequest()
        let invalid = Self.makeProposal(
            for: request,
            requestID: "different-request"
        )
        let runtime = FakeRuntime(proposal: invalid)
        let adapter = LocalQwenSubtitleTranslationAdapter(
            runtime: runtime,
            modelID: .qwen3_1_7b_4bit
        )

        do {
            _ = try await adapter.translate(request: request)
            Issue.record("A stale proposal must be rejected")
        } catch let error as LocalQwenSubtitleTranslationAdapterError {
            #expect(error == .invalidProposal)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }

        let state = await adapter.state
        guard case .failed(let provenance, let error) = state else {
            Issue.record("A rejected proposal must finish in the failed state")
            return
        }
        #expect(error == .invalidProposal)
        #expect(provenance?.requestID == request.requestID)
        #expect(provenance?.sourceCueIDs == request.sourceSegments.map(\.id))
    }

    @Test
    func explicitCancellationRejectsLateRuntimeResult() async throws {
        let request = Self.makeRequest()
        let runtime = FakeRuntime(
            proposal: Self.makeProposal(for: request),
            delayNanoseconds: 50_000_000
        )
        let adapter = LocalQwenSubtitleTranslationAdapter(
            runtime: runtime,
            modelID: .qwen3_1_7b_4bit
        )
        let task = Task {
            do {
                return Result<SubtitleTranslationProposal, Error>.success(
                    try await adapter.translate(request: request)
                )
            } catch {
                return Result<SubtitleTranslationProposal, Error>.failure(error)
            }
        }

        for _ in 0..<50 {
            if await runtime.started { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        await adapter.cancel()
        let result = await task.value

        guard case .failure(let error) = result else {
            Issue.record("A cancelled run must not return a proposal")
            return
        }
        #expect((error as? LocalQwenSubtitleTranslationAdapterError) == .cancelled)
        let state = await adapter.state
        guard case .cancelled(let provenance) = state else {
            Issue.record("Cancellation must remain the terminal adapter state")
            return
        }
        #expect(provenance.requestID == request.requestID)
        #expect(await runtime.unloadCount == 1)
    }

    @Test
    func secondRunIsRejectedWhileTheFirstRunIsActive() async throws {
        let request = Self.makeRequest()
        let runtime = FakeRuntime(
            proposal: Self.makeProposal(for: request),
            delayNanoseconds: 50_000_000
        )
        let adapter = LocalQwenSubtitleTranslationAdapter(
            runtime: runtime,
            modelID: .qwen3_1_7b_4bit
        )
        let firstRun = Task {
            try? await adapter.translate(request: request)
        }

        for _ in 0..<50 {
            if await runtime.started { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        do {
            _ = try await adapter.translate(request: request)
            Issue.record("A concurrent run must be rejected")
        } catch let error as LocalQwenSubtitleTranslationAdapterError {
            #expect(error == .busy)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        await adapter.cancel()
        _ = await firstRun.value
    }

    @Test
    func progressIsClampedAndOnlyValidatedCompletionReachesOne() async throws {
        let request = Self.makeRequest()
        let runtime = FakeRuntime(
            proposal: Self.makeProposal(for: request),
            progressValues: [-1, 0.4, 2]
        )
        let adapter = LocalQwenSubtitleTranslationAdapter(
            runtime: runtime,
            modelID: .qwen3_1_7b_4bit
        )
        let progress = ProgressRecorder()

        _ = try await adapter.translate(request: request) { value in
            progress.append(value)
        }

        #expect(progress.values == [0, 0.4, 1, 1])
    }

    private static func makeRequest(
        sourceSegments: [SubtitleSegment] = makeSegments(),
        providerID: SubtitleTranslationProviderID = .apple
    ) -> SubtitleTranslationRequest {
        SubtitleTranslationRequest(
            requestID: "request-local-qwen",
            generationID: "generation-local-qwen",
            sourceRevision: 12,
            sourceLanguage: .init(
                languageTag: "en-US",
                origin: .recognitionMetadata
            ),
            targetLanguageTag: "ko-KR",
            providerID: providerID,
            outputStyle: .translatedOnly,
            sourceSegments: sourceSegments
        )
    }

    private static func makeProposal(
        for request: SubtitleTranslationRequest,
        requestID: String? = nil
    ) -> SubtitleTranslationProposal {
        SubtitleTranslationProposal(
            requestID: requestID ?? request.requestID,
            generationID: request.generationID,
            sourceRevision: request.sourceRevision,
            sourceLanguage: request.sourceLanguage,
            targetLanguageTag: request.targetLanguageTag,
            providerID: request.providerID,
            outputStyle: request.outputStyle,
            sourceSegments: request.sourceSegments,
            cues: request.sourceSegments.map {
                SubtitleTranslationProposalCue(
                    cueID: $0.id,
                    translatedText: "번역 \($0.index)"
                )
            }
        )
    }

    // Default-argument expressions are evaluated in a nonisolated context, so
    // this fixture builder cannot be main-actor isolated — it only assembles
    // value literals and touches no isolated state.
    // REL1116ALL: batches refer to cues by batch-local index, never by UUID.
    @Test
    func batchOutputIsMappedBackToCueIDsByIndex() throws {
        let request = Self.makeRequest()
        let batch = request.sourceSegments
        let prompt = try LocalLLMTranslationRuntime.makePrompt(for: batch, request: request)
        #expect(!prompt.contains(batch[0].id.uuidString))

        let cues = try LocalLLMTranslationRuntime.makeCues(
            from: #"{"cues":[{"index":2,"translatedText":"B"},{"index":1,"translatedText":"A"}]}"#,
            batch: batch
        )
        #expect(cues.map(\.cueID) == batch.map(\.id))
        #expect(cues.map(\.translatedText) == ["A", "B"])

        #expect(throws: LocalLLMTranslationRuntime.RuntimeError.invalidModelOutput) {
            _ = try LocalLLMTranslationRuntime.makeCues(
                from: #"{"cues":[{"index":1,"translatedText":"A"},{"index":1,"translatedText":"B"}]}"#,
                batch: batch
            )
        }
    }

    private nonisolated static func makeSegments() -> [SubtitleSegment] {
        [
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000101")!,
                index: 1,
                start: 1,
                end: 2,
                text: "Hello",
                speaker: "Speaker 1",
                source: "fixture"
            ),
            SubtitleSegment(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000102")!,
                index: 2,
                start: 3,
                end: 4,
                text: "Taption",
                speaker: "Speaker 2",
                source: "fixture"
            )
        ]
    }
}

/// The app target compiles with `default-isolation = MainActor`, so
/// `LocalSubtitleTranslationRuntimeProtocol` is main-actor isolated and an
/// `actor` cannot adopt it. A `@MainActor final class` is the matching shape
/// for a test double: its state is only ever touched from the test's own
/// main-actor context.
@MainActor
private final class FakeRuntime: LocalSubtitleTranslationRuntimeProtocol {
    let proposal: SubtitleTranslationProposal
    let delayNanoseconds: UInt64
    let progressValues: [Double]
    private(set) var unloadCount = 0
    private(set) var started = false

    init(
        proposal: SubtitleTranslationProposal,
        delayNanoseconds: UInt64 = 0,
        progressValues: [Double] = []
    ) {
        self.proposal = proposal
        self.delayNanoseconds = delayNanoseconds
        self.progressValues = progressValues
    }

    func translate(
        request _: SubtitleTranslationRequest,
        modelID _: AIModelID,
        rootURL _: URL?,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> SubtitleTranslationProposal {
        started = true
        for value in progressValues {
            onProgress?(value)
        }
        if delayNanoseconds > 0 {
            try await Task.sleep(nanoseconds: delayNanoseconds)
        }
        return proposal
    }

    func unload() {
        unloadCount += 1
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var recordedValues: [Double] = []

    var values: [Double] {
        lock.withLock { recordedValues }
    }

    func append(_ value: Double) {
        lock.withLock { recordedValues.append(value) }
    }
}
