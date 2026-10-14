import Foundation
import Testing
@testable import Taption

@MainActor
struct WhisperRecognitionEmptyGapRecoveryRunnerTests {
    private func row(_ start: Double, _ end: Double, _ text: String = "Speech") -> WhisperRecognitionDraftRow {
        .init(id: UUID(), start: start, end: end, text: text, confidence: 0.95,
              state: .stableDraft, sourceWindowID: UUID())
    }

    private func output(_ rows: [WhisperRecognitionDraftRow]) -> WhisperRecognitionSTT2TranscriptionOutput {
        .init(rows: rows, wordTimings: [], elapsed: 0.01, preparedRangeCount: 1, speechAnalysisProvenances: [])
    }

    @Test func selectedSTT2RunsOneFinitePrimaryPassThenOnlyCandidateVerification() async throws {
        let windows = WhisperRecognitionEmptyGapPolicy.windows(enabled: true, rows: [], protectedRanges: [], duration: 60, fps: 30)
        var calls: [String] = []
        let result = try await WhisperRecognitionEmptyGapRunner.run(windows: windows, baseline: [],
            checkpoint: {}, protectedRanges: { [] },
            primary: { range in
                calls.append("primary:\(Int(range.start))")
                return output([row(range.start + 1, range.start + 2)])
            }, releasePrimary: { calls.append("release") }, secondary: { range in
                calls.append("secondary:\(Int(range.start))")
                #expect(range.duration == 1)
                return output([row(range.start, range.end)])
            }, progress: { _, _, _ in })
        #expect(calls == ["primary:0", "primary:30", "release", "secondary:1", "secondary:31"])
        #expect(result.rows.count == 2 && result.primaryWindowCount == 2 && result.verificationWindowCount == 2)
        #expect(result.rows.map(\.start) == [1, 31])
    }

    @Test func disabledSelectionNeverCallsEitherDecoder() async throws {
        var calls = 0
        let plan = WhisperRecognitionEmptyGapPolicy.windows(enabled: false, rows: [], protectedRanges: [], duration: 60, fps: 30)
        let result = try await WhisperRecognitionEmptyGapRunner.run(windows: plan, baseline: [],
            checkpoint: {}, protectedRanges: { [] }, primary: { _ in calls += 1; return output([]) },
            releasePrimary: {}, secondary: { _ in calls += 1; return output([]) }, progress: { _, _, _ in })
        #expect(calls == 0 && result.rows.isEmpty)
    }

    @Test func actualEmptyRecognitionDoesNotTriggerSTT2OrInventACaption() async throws {
        var secondaryCalls = 0
        let result = try await WhisperRecognitionEmptyGapRunner.run(
            windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: [],
            checkpoint: {}, protectedRanges: { [] }, primary: { _ in output([]) }, releasePrimary: {},
            secondary: { _ in secondaryCalls += 1; return output([]) }, progress: { _, _, _ in })
        #expect(result.rows.isEmpty && secondaryCalls == 0 && result.candidateCount == 0)
    }

    @Test func disagreementDoesNotPublishUnverifiedPrimaryTextOrRetry() async throws {
        var calls = 0
        let result = try await WhisperRecognitionEmptyGapRunner.run(
            windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: [],
            checkpoint: {}, protectedRanges: { [] }, primary: { _ in calls += 1; return output([row(1, 2, "Primary")]) },
            releasePrimary: {}, secondary: { _ in calls += 1; return output([row(1, 2, "Different")]) },
            progress: { _, _, _ in })
        #expect(calls == 2 && result.rows.isEmpty && result.rawSecondaryRows.count == 1)
    }

    @Test func runnerForwardsIndependentWordEvidenceWithoutChangingRecoveredTextOrIdentity() async throws {
        let recovered = row(1, 2, "Recovered words")
        let result = try await WhisperRecognitionEmptyGapRunner.run(
            windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: [],
            checkpoint: {}, protectedRanges: { [] }, primary: { _ in output([recovered]) },
            releasePrimary: {}, secondary: { _ in
                .init(rows: [row(0, 3, "Before recovered words after")], wordTimings: [
                    .init(text: "Before", start: 0, end: 0.5, probability: 0.95),
                    .init(text: " recovered words", start: 1, end: 2, probability: 0.95),
                    .init(text: " after", start: 2.5, end: 3, probability: 0.95)
                ], elapsed: 0.01, preparedRangeCount: 1, speechAnalysisProvenances: [])
            }, progress: { _, _, _ in })
        #expect(result.rows.map(\.id) == [recovered.id])
        #expect(result.rows.map(\.text) == [recovered.text])
        #expect(result.primaryWindowCount == 1 && result.verificationWindowCount == 1)
    }

    @Test func lateCancellationDiscardsPrimaryOutputAndReleasesBeforeAnySTT2Call() async {
        var checkpoints = 0
        var releases = 0
        var secondaryCalls = 0
        do {
            _ = try await WhisperRecognitionEmptyGapRunner.run(
                windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: [],
                checkpoint: { checkpoints += 1; if checkpoints == 2 { throw CancellationError() } },
                protectedRanges: { [] }, primary: { _ in output([row(1, 2)]) },
                releasePrimary: { releases += 1 }, secondary: { _ in secondaryCalls += 1; return output([]) },
                progress: { _, _, _ in })
            Issue.record("Cancelled recognition unexpectedly returned a publishable result")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(releases == 1 && secondaryCalls == 0)
    }

    @Test func primaryFailurePreservesBaselineAndReleasesItsModel() async {
        struct DecodeFailure: Error {}
        let baseline = [row(5, 6, "Keep")]
        var releases = 0
        var secondaryCalls = 0
        do {
            _ = try await WhisperRecognitionEmptyGapRunner.run(
                windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: baseline,
                checkpoint: {}, protectedRanges: { [] }, primary: { _ in throw DecodeFailure() },
                releasePrimary: { releases += 1 }, secondary: { _ in secondaryCalls += 1; return output([]) },
                progress: { _, _, _ in })
            Issue.record("Failed primary decode unexpectedly returned a publishable result")
        } catch { #expect(error is DecodeFailure) }
        #expect(baseline[0].text == "Keep" && releases == 1 && secondaryCalls == 0)
    }

    @Test func editsDuringVerificationProtectEarlierAcceptedWindowsToo() async throws {
        var protected: [RecognitionTimeRange] = []
        var secondaryCalls = 0
        let result = try await WhisperRecognitionEmptyGapRunner.run(
            windows: [.init(startFrame: 0, endFrame: 900, fps: 30), .init(startFrame: 900, endFrame: 1800, fps: 30)],
            baseline: [], checkpoint: {}, protectedRanges: { protected },
            primary: { range in output([row(range.start + 1, range.start + 2)]) }, releasePrimary: {},
            secondary: { range in
                secondaryCalls += 1
                if secondaryCalls == 2 { protected = [.init(start: 1, end: 2)] }
                return output([row(range.start, range.end)])
            }, progress: { _, _, _ in })
        #expect(result.rows.map(\.start) == [31])
    }

    @Test func editBeforeVerificationAvoidsTheExtraDecoderCall() async throws {
        var protected: [RecognitionTimeRange] = []
        var secondaryCalls = 0
        let result = try await WhisperRecognitionEmptyGapRunner.run(
            windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: [],
            checkpoint: {}, protectedRanges: { protected }, primary: { _ in output([row(1, 2)]) },
            releasePrimary: { protected = [.init(start: 1, end: 2)] },
            secondary: { _ in secondaryCalls += 1; return output([]) }, progress: { _, _, _ in })
        #expect(secondaryCalls == 0 && result.rows.isEmpty && result.verificationWindowCount == 0)
    }

    @Test func fullComparisonHandoffUsesTwoModelLoadsWithIdenticalVerifiedCues() async throws {
        let cue = row(1, 2, "Recovered")
        let window = WhisperRecognitionEmptyGapWindow(startFrame: 0, endFrame: 90, fps: 30)
        let words = [SubtitleWordTiming(text: "Recovered", start: 1, end: 2, probability: 0.95)]
        var resident: String?
        var loads: [String] = []
        func load(_ model: String) {
            #expect(resident == nil || resident == model, "Core ML graphs must never overlap")
            if resident == nil { loads.append(model); resident = model }
        }
        func primary(_ range: WhisperRecognitionSTT2RecheckRange) -> WhisperRecognitionSTT2TranscriptionOutput {
            load("STT1")
            #expect(range.start == 0 && range.end == 3)
            return .init(rows: [cue], wordTimings: words, elapsed: 0.01,
                         preparedRangeCount: 1, speechAnalysisProvenances: [])
        }
        func secondary(_ range: WhisperRecognitionSTT2RecheckRange) -> WhisperRecognitionSTT2TranscriptionOutput {
            load("STT2")
            #expect(range.start == 1 && range.end == 2 && range.sourceRowIDs == [cue.id])
            return output([row(1, 2, "Recovered")])
        }
        // Independent old schedule: full primary, full secondary, then recovery.
        load("STT1"); resident = nil
        load("STT2"); resident = nil
        let old = try await WhisperRecognitionEmptyGapRunner.run(
            windows: [window], baseline: [], checkpoint: {}, protectedRanges: { [] },
            primary: primary, releasePrimary: { resident = nil }, secondary: secondary, progress: { _, _, _ in })
        #expect(loads == ["STT1", "STT2", "STT1", "STT2"])
        resident = nil
        loads = []
        load("STT1") // Existing full-primary model is resident.
        let staged = try await WhisperRecognitionEmptyGapRunner.prepare(
            windows: [window], baseline: [], checkpoint: {}, protectedRanges: { [] },
            primary: primary, releasePrimary: { resident = nil }, progress: { _, _, _ in })
        #expect(resident == nil)
        load("STT2") // The full comparison runs before candidate verification.
        let result = try await WhisperRecognitionEmptyGapRunner.verify(
            staged, checkpoint: {}, protectedRanges: { [] }, secondary: secondary, progress: { _, _, _ in })
        #expect(loads == ["STT1", "STT2"])
        #expect(result.rows == old.rows && result.rows.map(\.id) == [cue.id])
        #expect(result.rows.map(\.text) == ["Recovered"] && result.rows.map(\.start) == [1])
        #expect(result.wordTimings == words && result.primaryWindowCount == 1 && result.verificationWindowCount == 1)
        // Deliberately different independent evidence must reject the cue.
        let disagreement = try await WhisperRecognitionEmptyGapRunner.verify(
            staged, checkpoint: {}, protectedRanges: { [] }, secondary: { _ in output([row(1, 2, "Different")]) },
            progress: { _, _, _ in })
        #expect(disagreement.rows.isEmpty)
    }

    @Test func stagedScanRechecksCancellationAndEditsAfterFullComparison() async throws {
        let staged = try await WhisperRecognitionEmptyGapRunner.prepare(
            windows: [.init(startFrame: 0, endFrame: 90, fps: 30)], baseline: [],
            checkpoint: {}, protectedRanges: { [] }, primary: { _ in output([row(1, 2)]) },
            releasePrimary: {}, progress: { _, _, _ in })
        var calls = 0
        do {
            _ = try await WhisperRecognitionEmptyGapRunner.verify(
                staged, checkpoint: { throw CancellationError() }, protectedRanges: { [] },
                secondary: { _ in calls += 1; return output([]) }, progress: { _, _, _ in })
            Issue.record("Stale prepared candidates must not publish after cancellation")
        } catch { #expect(error is CancellationError) }
        let edited = try await WhisperRecognitionEmptyGapRunner.verify(
            staged, checkpoint: {}, protectedRanges: { [.init(start: 1, end: 2)] },
            secondary: { _ in calls += 1; return output([]) }, progress: { _, _, _ in })
        #expect(calls == 0 && edited.rows.isEmpty && edited.verificationWindowCount == 0)
    }

    @Test func preparedScanRejectsChangedRequestModelFramesRowsAndSelectiveMode() {
        let request = UUID()
        let baseline = [row(5, 6)]
        let context = WhisperPreparedEmptyGapRecovery(
            requestID: request, secondaryModelID: .largeV3TurboSTT2, fps: 30, windows: [], baseline: baseline,
            scan: nil, failureReason: "decode_failed", resourceBlocked: false, elapsed: 1
        )
        func matches(_ id: UUID? = nil, model: WhisperRecognitionModelID = .largeV3TurboSTT2,
                     fps: Double = 30, rows: [WhisperRecognitionDraftRow]? = nil,
                     windows: [WhisperRecognitionEmptyGapWindow] = [],
                     mode: String = "full_comparison") -> Bool {
            context.matches(requestID: id ?? request, secondaryModelID: model, fps: fps,
                            baseline: rows ?? baseline, windows: windows, mode: mode)
        }
        #expect(matches() && !context.needsSecondaryModel)
        #expect(!matches(UUID()))
        #expect(!matches(model: .appleSpeechTranscriber))
        #expect(!matches(fps: 29.97))
        #expect(!matches(rows: [row(5, 6, "Edited")]))
        #expect(!matches(mode: "selective"))
        #expect(!matches(windows: [.init(startFrame: 0, endFrame: 30, fps: 30)]))
    }

}
