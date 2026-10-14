import Foundation
import Testing
@testable import Taption

@Suite(.serialized)
struct SubtitleVideoExportEvaluationScheduleTests {
    @Test func boundariesPreserveOverlapsGapsAndFinalFrame() {
        let spans = [0..<10, 5..<7, 20..<30, 39..<40]
        let schedule = SubtitleVideoExportEvaluationSchedule(
            boundaries: spans.flatMap { [$0.lowerBound, $0.upperBound] } + [-1, 500, 5],
            totalFrames: 40, animates: false)
        // Independent full-frame oracle: the later-starting overlapping cue wins.
        let expected = (0..<40).map { frame in spans.lastIndex(where: { $0.contains(frame) }) ?? -1 }
        var actual = [Int]()
        var frame = 0
        var evaluations = 0
        while frame < 40 {
            let cue = spans.lastIndex(where: { $0.contains(frame) }) ?? -1
            let next = schedule.nextFrame(after: frame, hasVisibleCue: cue >= 0)
            actual += Array(repeating: cue, count: next - frame)
            evaluations += 1
            frame = next
        }
        #expect(actual == expected)
        #expect(evaluations == 7)
        #expect(actual[7] == 0 && actual[30] == -1 && actual[39] == 3)
    }

    @Test func animatedAvatarKeepsEveryFrameAndRejectsStaticShortcut() {
        var settings = SubtitleStyleSettings()
        settings.setSpeakerAvatarCharacter(SpeakerAvatarBuiltInPacks.defaultCharacter, for: 0)
        settings.setSpeakerAvatarPlaybackMode(.automatic, for: 0)
        let cue = SubtitleSegment(index: 1, start: 0, end: 4, text: "Animated speaker",
            speaker: "00", speakerLineAssignments: ["00"])
        let total = 240
        let expected = (0..<total).map {
            SubtitleVideoExportRenderer.renderedCue(for: cue, settings: settings,
                projectFrame: $0, fps: 60_000.0 / 1_001).renderSignature
        }
        func evaluate(animates: Bool) -> [String] {
            let schedule = SubtitleVideoExportEvaluationSchedule(boundaries: [0, total], totalFrames: total, animates: animates)
            var actual = [String]()
            var frame = 0
            while frame < total {
                let value = SubtitleVideoExportRenderer.renderedCue(for: cue, settings: settings,
                    projectFrame: frame, fps: 60_000.0 / 1_001).renderSignature
                let next = schedule.nextFrame(after: frame, hasVisibleCue: true)
                actual += Array(repeating: value, count: next - frame)
                frame = next
            }
            return actual
        }
        #expect(Set(expected).count > 1)
        #expect(evaluate(animates: true) == expected)
        #expect(evaluate(animates: false) != expected)
    }

    @Test func staticSubtitleEvaluationBenchmarkPreservesAllFrameSignatures() {
        let total = 3_600
        let cues = (0..<30).map { index in
            SubtitleSegment(index: index + 1, start: Double(index * 120) / 60,
                end: Double(index * 120 + 90) / 60, text: "Subtitle \(index) · 자막 출력 비교")
        }
        let schedule = SubtitleVideoExportEvaluationSchedule(
            boundaries: (0..<30).flatMap { [$0 * 120, $0 * 120 + 90] }, totalFrames: total, animates: false)
        let settings = SubtitleStyleSettings()
        func signature(_ frame: Int) -> String {
            guard frame % 120 < 90 else { return "" }
            return SubtitleVideoExportRenderer.renderedCue(for: cues[frame / 120], settings: settings,
                projectFrame: frame, fps: 60).renderSignature
        }
        var measurements: [[String: Double]] = []
        for _ in 0..<3 {
            let start = ProcessInfo.processInfo.systemUptime
            let expected = (0..<total).map(signature)
            let beforeMS = (ProcessInfo.processInfo.systemUptime - start) * 1_000
            let optimizedStart = ProcessInfo.processInfo.systemUptime
            var actual = [String]()
            var frame = 0
            var evaluations = 0
            while frame < total {
                let value = signature(frame)
                let next = schedule.nextFrame(after: frame, hasVisibleCue: !value.isEmpty)
                actual += Array(repeating: value, count: next - frame)
                frame = next
                evaluations += 1
            }
            let afterMS = (ProcessInfo.processInfo.systemUptime - optimizedStart) * 1_000
            #expect(actual == expected)
            #expect(evaluations == 60)
            measurements.append(["baseline_ms": beforeMS, "optimized_ms": afterMS,
                "baseline_evaluations": Double(total), "optimized_evaluations": Double(evaluations)])
        }
        let data = try? JSONSerialization.data(withJSONObject: measurements, options: [.sortedKeys])
        print("QEP014R459_EVALUATION_BENCHMARK " + (data.flatMap { String(data: $0, encoding: .utf8) } ?? "[]"))
    }
}
