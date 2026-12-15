import Foundation
import Testing
import TaptionSpeechPolicy
import UIKit
@testable import Taption

@MainActor
struct PencilZigzagCaptureTests {
    /// Builds a valid zigzag stroke across `xMin...xMax` with 3 reversals
    /// separated by 0.20 s (within `PencilStrokeClassificationPolicy.zigzagReversalIntervalSeconds`).
    private func makeZigzagSamples(xMin: Double, xMax: Double, y: Double = 20) -> [PencilStrokeSample] {
        [
            PencilStrokeSample(time: 0.00, x: xMin, y: y),
            PencilStrokeSample(time: 0.15, x: xMax, y: y + 4),
            PencilStrokeSample(time: 0.35, x: xMin, y: y - 4),
            PencilStrokeSample(time: 0.55, x: xMax, y: y + 3),
            PencilStrokeSample(time: 0.75, x: xMin, y: y - 2)
        ]
    }

    @Test func settingDefaultsToDisabledAndPersistsPerDevice() throws {
        let suiteName = "finalier.test.zigzag.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PencilZigzagSettingStore(defaults: defaults)
        #expect(store.isEnabled == false)

        store.isEnabled = true
        let reloaded = PencilZigzagSettingStore(defaults: defaults)
        #expect(reloaded.isEnabled == true)
    }

    @Test func disabledCaptureViewIgnoresHitTestingAndEmitsNoIntent() {
        let view = PencilZigzagCaptureUIView(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
        view.isCaptureEnabled = false
        view.originX = 0
        view.pointsPerFrame = 0.5
        view.totalFrames = 600

        var emitted: [SpeechCleanupFrameRange] = []
        view.onZigzagFrames = { emitted.append($0) }

        #expect(view.hitTest(CGPoint(x: 100, y: 20), with: nil) == nil)
        view.ingestSamples(makeZigzagSamples(xMin: 60, xMax: 140))
        let intent = view.completeStroke(laneHeight: 44)
        #expect(intent == .unrecognized)
        #expect(emitted.isEmpty)
    }

    @Test func enabledCaptureViewAcceptsPencilOnlyAndPassesFingersThrough() {
        #expect(PencilZigzagCaptureUIView.shouldAccept(touchType: .pencil, isCaptureEnabled: true) == true)
        #expect(PencilZigzagCaptureUIView.shouldAccept(touchType: .direct, isCaptureEnabled: true) == false)
        #expect(PencilZigzagCaptureUIView.shouldAccept(touchType: .indirect, isCaptureEnabled: true) == false)
        #expect(PencilZigzagCaptureUIView.shouldAccept(touchType: .pencil, isCaptureEnabled: false) == false)
    }

    @Test func zigzagStrokeEmitsScrubRangeAndSelectsSpeechCleanupCandidates() async throws {
        let revision = SpeechCleanupRevision(subtitles: 1, speech: 1, timeline: 1)
        let input = SpeechCleanupInput(
            cues: [
                SpeechCleanupCue(id: UUID(), range: SpeechCleanupFrameRange(start: 0, end: 30), text: "음..."),
                SpeechCleanupCue(id: UUID(), range: SpeechCleanupFrameRange(start: 30, end: 120), text: "오늘은 편집 얘기")
            ],
            speechRegions: [
                SpeechCleanupFrameRange(start: 30, end: 120),
                SpeechCleanupFrameRange(start: 300, end: 600)
            ],
            totalFrames: 600,
            fps: 30,
            revision: revision
        )
        let coordinator = SpeechCleanupCoordinator()
        coordinator.dependencies = SpeechCleanupCoordinator.Dependencies(
            snapshot: { .ready(input) },
            currentRevision: { revision },
            applyCutPlan: { _ in .applied(removedFrames: 0) },
            undo: { true }
        )
        coordinator.present()
        await coordinator.waitForDetection()
        coordinator.clearSelection()

        let silence = try #require(coordinator.state?.candidates.first { $0.kind == .longSilence })
        let stripWidth = 300.0
        let pointsPerFrame = stripWidth / Double(input.totalFrames) // 0.5 pt/frame
        let xStart = Double(silence.range.start + silence.range.length / 4) * pointsPerFrame
        let xEnd = Double(silence.range.start + (silence.range.length * 3) / 4) * pointsPerFrame

        let view = PencilZigzagCaptureUIView(frame: CGRect(x: 0, y: 0, width: stripWidth, height: 44))
        view.isCaptureEnabled = true
        view.originX = 0
        view.pointsPerFrame = pointsPerFrame
        view.totalFrames = input.totalFrames
        view.onZigzagFrames = { range in
            coordinator.scrub(range)
        }

        view.ingestSamples(makeZigzagSamples(xMin: xStart, xMax: xEnd))
        let intent = view.completeStroke(laneHeight: 44)

        guard case .zigzag = intent else {
            Issue.record("expected .zigzag intent, got \(intent)")
            return
        }
        #expect(coordinator.state?.selectedIDs == [silence.id])
        #expect(view.samples.isEmpty)
    }

    @Test func verticalCutAndCancelledStrokesDoNotEmitZigzagRange() {
        let view = PencilZigzagCaptureUIView(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
        view.isCaptureEnabled = true
        view.originX = 0
        view.pointsPerFrame = 0.5
        view.totalFrames = 600

        var zigzagRanges: [SpeechCleanupFrameRange] = []
        var cuts: [Double] = []
        view.onZigzagFrames = { zigzagRanges.append($0) }
        view.onVerticalCut = { x, _ in cuts.append(x) }

        // Upright vertical cut stroke (length >= 36 pt, <= 0.6 s).
        view.ingestSamples([
            PencilStrokeSample(time: 0.0, x: 120, y: 2),
            PencilStrokeSample(time: 0.1, x: 120, y: 22),
            PencilStrokeSample(time: 0.2, x: 120, y: 42)
        ])
        let intent = view.completeStroke(laneHeight: 44)
        #expect(intent == .verticalCut(x: 120, angleCorrected: false))
        #expect(zigzagRanges.isEmpty)
        #expect(cuts == [120])

        // Cancelled zigzag stroke emits nothing.
        view.ingestSamples(makeZigzagSamples(xMin: 60, xMax: 140))
        view.cancelActiveStroke()
        #expect(view.completeStroke(laneHeight: 44) == .unrecognized)
        #expect(zigzagRanges.isEmpty)
    }
}
