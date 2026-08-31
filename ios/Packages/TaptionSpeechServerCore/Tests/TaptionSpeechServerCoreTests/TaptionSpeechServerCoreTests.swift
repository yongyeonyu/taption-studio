import Testing
import Foundation
@testable import TaptionSpeechServerCore

struct TaptionSpeechServerCoreTests {
    @Test func pipelinePreservesRouteOrderOutputAndProvenance() async throws {
        let provenance = makeProvenance(purpose: "vad")
        let recognitionProvenance = makeProvenance(purpose: "recognition")
        let finalProvenance = makeProvenance(purpose: "packaging")
        let cue = TaptionSpeechServerCue(
            stableID: "cue-1",
            startFrame: 8,
            endFrameExclusive: 45,
            text: "안녕하세요",
            speakerID: "speaker-1"
        )
        let adapter = RecordingAdapter(
            vadResult: TaptionSpeechServerVADResult(
                speechRanges: [TaptionSpeechServerTimeRange(startSeconds: 0, endSeconds: 2)],
                provenance: provenance
            ),
            recognitionResult: TaptionSpeechServerRecognitionResult(
                drafts: [cue],
                provenance: recognitionProvenance
            ),
            finalResult: TaptionSpeechServerResult(
                cues: [cue],
                provenances: [provenance, recognitionProvenance, finalProvenance]
            )
        )
        let pipeline = TaptionSpeechServerPipeline(route: adapter)
        let request = makeRequest()
        let progressRecorder = ProgressRecorder()

        let result = try await pipeline.run(request: request) { event in
            progressRecorder.append(event.stage)
        }

        #expect(result.cues == [cue])
        #expect(result.provenances == [provenance, recognitionProvenance, finalProvenance])
        #expect(await adapter.calls == ["vad", "whisper", "packageAndRefine"])
        #expect(progressRecorder.values == [.vad, .vad, .whisper, .whisper, .packagingAndRefinement, .packagingAndRefinement, .completed])
    }

    @Test func requestValidationRejectsMissingRuntimeConfiguration() async {
        let adapter = RecordingAdapter.empty
        let pipeline = TaptionSpeechServerPipeline(route: adapter)
        let request = TaptionSpeechServerRequest(
            jobID: "",
            mediaURL: URL(fileURLWithPath: "/tmp/input.mp4"),
            durationSeconds: 1,
            sourceFPS: 30,
            modelID: "openai_whisper-small",
            preprocessingMode: "canonical",
            windowStrategyID: "adaptiveWindow"
        )

        do {
            _ = try await pipeline.run(request: request)
            Issue.record("Expected request validation to fail")
        } catch let error as TaptionSpeechServerError {
            #expect(error == .invalidRequest)
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
        #expect(await adapter.calls.isEmpty)
    }

    @Test func provenanceSortsForStableCacheKey() {
        let provenance = TaptionSpeechAnalysisProvenance(
            purpose: "recognition",
            strategyID: "adaptiveWindow",
            strategyVersion: "1",
            generatedByCommitSHA: "abc",
            timingDomain: "seconds",
            components: [
                TaptionSpeechAnalysisComponent(role: "whisper", engineID: "WhisperKit", engineVersion: "1"),
                TaptionSpeechAnalysisComponent(role: "vad", engineID: "WebRTCVAD", engineVersion: "1")
            ],
            parameters: [
                TaptionSpeechAnalysisParameter(key: "z", value: "2"),
                TaptionSpeechAnalysisParameter(key: "a", value: "1")
            ]
        )

        #expect(provenance.components.map(\.role) == ["vad", "whisper"])
        #expect(provenance.parameters.map(\.key) == ["a", "z"])
        #expect(provenance.cacheKeyComponent.contains("a=1&z=2"))
    }

    @Test func cueUsesSharedCanonicalFrameQuantizer() throws {
        let cue = try TaptionSpeechServerCue(
            stableID: "cue-quantized",
            startSeconds: 0.25,
            endSeconds: 1.5,
            fps: 30,
            text: "안녕하세요"
        )

        #expect(cue.startFrame == 7)
        #expect(cue.endFrameExclusive == 45)
    }

    @Test func pipelineRejectsEmptyFinalOutput() async throws {
        let provenance = makeProvenance(purpose: "vad")
        let recognitionProvenance = makeProvenance(purpose: "recognition")
        let adapter = RecordingAdapter(
            vadResult: TaptionSpeechServerVADResult(
                speechRanges: [],
                provenance: provenance
            ),
            recognitionResult: TaptionSpeechServerRecognitionResult(
                drafts: [],
                provenance: recognitionProvenance
            ),
            finalResult: TaptionSpeechServerResult(
                cues: [],
                provenances: [provenance, recognitionProvenance]
            )
        )

        do {
            _ = try await TaptionSpeechServerPipeline(route: adapter).run(request: makeRequest())
            Issue.record("Expected empty output to fail")
        } catch let error as TaptionSpeechServerError {
            #expect(error == .emptyOutput)
        }
        #expect(await adapter.calls == ["vad", "whisper", "packageAndRefine"])
    }

    @Test func pipelineDoesNotCallRuntimeWhenAlreadyCancelled() async throws {
        let adapter = RecordingAdapter.empty
        let pipeline = TaptionSpeechServerPipeline(route: adapter)
        let task = Task {
            try await pipeline.run(request: makeRequest())
        }
        task.cancel()

        do {
            _ = try await task.value
            Issue.record("Expected cancellation")
        } catch is CancellationError {
            // Expected: cancellation is checked before the first route call.
        }
        #expect(await adapter.calls.isEmpty)
    }

    private func makeRequest() -> TaptionSpeechServerRequest {
        TaptionSpeechServerRequest(
            jobID: "job-1",
            mediaURL: URL(fileURLWithPath: "/tmp/input.mp4"),
            durationSeconds: 2,
            sourceFPS: 30,
            requestedLanguage: "ko",
            modelID: "openai_whisper-small",
            preprocessingMode: "canonical",
            windowStrategyID: "adaptiveWindow"
        )
    }

    private func makeProvenance(purpose: String) -> TaptionSpeechAnalysisProvenance {
        TaptionSpeechAnalysisProvenance(
            purpose: purpose,
            strategyID: "adaptiveWindow",
            strategyVersion: "1",
            generatedByCommitSHA: "abc",
            timingDomain: "seconds",
            components: [TaptionSpeechAnalysisComponent(
                role: purpose,
                engineID: "test",
                engineVersion: "1"
            )]
        )
    }
}

private actor RecordingAdapter: TaptionSpeechServerRouteAdapter {
    static let empty = RecordingAdapter(
        vadResult: TaptionSpeechServerVADResult(
            speechRanges: [],
            provenance: TaptionSpeechAnalysisProvenance(
                purpose: "vad",
                strategyID: "test",
                strategyVersion: "1",
                generatedByCommitSHA: "abc",
                timingDomain: "seconds",
                components: [TaptionSpeechAnalysisComponent(role: "vad", engineID: "test", engineVersion: "1")]
            )
        ),
        recognitionResult: TaptionSpeechServerRecognitionResult(
            drafts: [],
            provenance: TaptionSpeechAnalysisProvenance(
                purpose: "recognition",
                strategyID: "test",
                strategyVersion: "1",
                generatedByCommitSHA: "abc",
                timingDomain: "seconds",
                components: [TaptionSpeechAnalysisComponent(role: "recognition", engineID: "test", engineVersion: "1")]
            )
        ),
        finalResult: TaptionSpeechServerResult(cues: [], provenances: [])
    )

    private let vadResult: TaptionSpeechServerVADResult
    private let recognitionResult: TaptionSpeechServerRecognitionResult
    private let finalResult: TaptionSpeechServerResult
    private(set) var calls: [String] = []

    init(
        vadResult: TaptionSpeechServerVADResult,
        recognitionResult: TaptionSpeechServerRecognitionResult,
        finalResult: TaptionSpeechServerResult
    ) {
        self.vadResult = vadResult
        self.recognitionResult = recognitionResult
        self.finalResult = finalResult
    }

    func runVAD(request: TaptionSpeechServerRequest) async throws -> TaptionSpeechServerVADResult {
        calls.append("vad")
        return vadResult
    }

    func runWhisper(
        request: TaptionSpeechServerRequest,
        vad: TaptionSpeechServerVADResult
    ) async throws -> TaptionSpeechServerRecognitionResult {
        calls.append("whisper")
        return recognitionResult
    }

    func packageAndRefine(
        request: TaptionSpeechServerRequest,
        vad: TaptionSpeechServerVADResult,
        recognition: TaptionSpeechServerRecognitionResult
    ) async throws -> TaptionSpeechServerResult {
        calls.append("packageAndRefine")
        return finalResult
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var storedValues: [TaptionSpeechServerStage] = []

    var values: [TaptionSpeechServerStage] {
        lock.lock()
        defer { lock.unlock() }
        return storedValues
    }

    func append(_ value: TaptionSpeechServerStage) {
        lock.lock()
        storedValues.append(value)
        lock.unlock()
    }
}
