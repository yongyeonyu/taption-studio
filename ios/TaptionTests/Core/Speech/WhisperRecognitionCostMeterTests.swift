import Foundation
import Testing
@testable import Taption

struct WhisperRecognitionCostMeterTests {
    @MainActor
    @Test func aggregatedPublisherCallbacksDoNotMultiplyTranscriptionWork() async throws {
        let jobID = UUID()
        let plan = WhisperRecognitionProgressivePlanner.plan(
            jobID: jobID, duration: 40, windowDuration: 8,
            performanceProfile: .balancedFirstProof,
            windowStrategy: .aggregatedContextWindow, vadWindowPolicy: .disabled
        )
        let meter = WhisperRecognitionCostMeter(jobID: jobID, sourceDuration: 40)
        let (stream, continuation) = AsyncThrowingStream<
            WhisperRecognitionProgressiveSnapshotPacket, Error
        >.makeStream()
        let publisher = WhisperRecognitionAggregatedDecodePublisher(
            jobID: jobID, plan: plan, packagingProfile: .forLanguageTag("en-US"),
            localeIdentifier: "en-US", mediaDuration: 40, clipAudioCacheElapsed: 0,
            vadElapsed: 0, audioPreprocessingMetrics: nil, costMeter: meter,
            continuation: continuation
        )
        for (index, window) in plan.decodeWindows.enumerated() {
            publisher.beginDecodeWindow(
                window, isFinalDecodeWindow: index == plan.decodeWindows.count - 1,
                startedAt: ProcessInfo.processInfo.systemUptime, extractionElapsed: 0,
                governorState: .idle,
                governorDecision: WhisperRecognitionResourceGovernorDecision(
                    profile: .balancedFirstProof, policyID: "standard", isThrottled: false
                ), promptContextCharacterCount: 0, promptTokenCount: 0
            )
            let segments = [WhisperRecognitionDecodedSegment(
                start: 0, end: window.decodeRange.duration, text: "A complete sentence.", wordTokenCount: 4
            )]
            publisher.ingestDiscoveredSegments(segments)
            meter.record(.transcription, elapsed: 1, inputAudioSeconds: window.decodeRange.duration)
            publisher.finishDecodeWindow(segments: segments, timings: nil, transcriptionElapsed: 1)
        }
        continuation.finish()
        var publications = 0
        for try await _ in stream { publications += 1 }
        let summary = meter.snapshot()
        #expect(publications == plan.windows.count)
        #expect(summary.completedWindowCount == plan.windows.count)
        #expect(summary.transcriptionCalls == plan.decodeWindows.count)
        #expect(summary.phaseSeconds[.transcription] == Double(plan.decodeWindows.count))
        #expect((summary.phaseSeconds[.packaging] ?? 0) > 0)
    }

    @Test func batchAndRetryCostsCountCallsInsteadOfReplayedWindows() {
        let meter = WhisperRecognitionCostMeter(jobID: UUID(), sourceDuration: 32, startedAt: 100)
        let windows = [UUID(), UUID(), UUID(), UUID()]
        meter.record(.transcription, elapsed: 3, inputAudioSeconds: 32)
        windows.forEach(meter.completeWindow)
        // A retry is real work. Re-emitting its UI windows is not more work.
        meter.record(.transcription, elapsed: 2, inputAudioSeconds: 8)
        windows.forEach(meter.completeWindow)
        meter.record(.packaging, elapsed: 0.5)
        let summary = meter.snapshot(at: 110)
        #expect(summary.transcriptionCalls == 2)
        #expect(summary.submittedAudioSeconds == 40)
        #expect(summary.completedWindowCount == 4)
        #expect(summary.phaseSeconds[.transcription] == 5)
        #expect(summary.phaseSeconds[.packaging] == 0.5)
        #expect(summary.wallSeconds == 10)
        #expect(meter.snapshot(at: 110) == summary)
    }

    @Test func invalidTimingCannotPoisonAJobSummary() {
        let meter = WhisperRecognitionCostMeter(jobID: UUID(), sourceDuration: .nan, startedAt: 100)
        for elapsed in [Double.nan, .infinity, -1] {
            meter.record(.transcription, elapsed: elapsed, inputAudioSeconds: elapsed)
        }
        meter.record(.checkpointWait, elapsed: 4)
        let summary = meter.snapshot(at: 99)
        #expect(summary.wallSeconds == 0)
        #expect(summary.phaseSeconds[.transcription] == 0)
        #expect(summary.phaseSeconds[.checkpointWait] == 4)
        #expect(summary.submittedAudioSeconds == 0)
        #expect(summary.transcriptionCalls == 3)
    }

    @Test func cancellationFinalizationRejectsLateCallbackCosts() {
        let meter = WhisperRecognitionCostMeter(jobID: UUID(), sourceDuration: 32, startedAt: 100)
        meter.record(.transcription, elapsed: 2, inputAudioSeconds: 8)
        meter.finish(status: "cancelled")
        let before = meter.snapshot(at: 110)
        meter.record(.transcription, elapsed: 5, inputAudioSeconds: 8)
        meter.completeWindow(UUID())
        meter.finish(status: "completed")
        #expect(meter.snapshot(at: 110) == before)
    }

    @Test func prewarmElapsedIsSeparateFromRecognitionWaitAndVerification() {
        let result = WhisperKitRecognitionPreparationResult(
            elapsed: 244, cacheHit: false, joinedInFlight: true,
            recognitionWaitElapsed: 0.2, checksumElapsed: 0.01, recognitionSource: "prewarm_task"
        )
        #expect(result.costFields["recognition_prepare_wait_elapsed_sec"] == .double(0.2))
        #expect(result.costFields["model_checksum_elapsed_sec"] == .double(0.01))
        #expect(result.costFields["model_prepare_joined_in_flight"] == .bool(true))
        #expect(result.elapsed == 244)
    }
}
