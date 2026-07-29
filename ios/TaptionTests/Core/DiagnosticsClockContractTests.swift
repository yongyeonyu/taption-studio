import Foundation
import QuartzCore
import Testing
@testable import Taption

/// D-4: instrumentation must report deltas of one monotonic clock and ship the
/// absolute sample the delta started from.
///
/// The failure this pins: a duration measured with `Date()` is a wall-clock
/// delta. It steps with NTP/timezone corrections, can run backwards, and is not
/// comparable with the `CACurrentMediaTime()`/`systemUptime` numbers in the very
/// same log record — which is how an index build over zero subtitles could be
/// filed as 270.9 ms of "build" work.
struct DiagnosticsClockContractTests {
    @Test func elapsedDeltasAreMonotonicAndNeverNegative() {
        let start = DiagnosticsClock.now()
        let later = start + 0.25

        #expect(DiagnosticsClock.milliseconds(from: start, to: later) == 250)
        #expect(DiagnosticsClock.seconds(from: start, to: later) == 0.25)
        // A backwards pair (the wall-clock hazard) clamps instead of reporting a
        // negative duration that would poison a percentile.
        #expect(DiagnosticsClock.milliseconds(from: later, to: start) == 0)
        #expect(DiagnosticsClock.seconds(from: later, to: start) == 0)
        #expect(DiagnosticsClock.milliseconds(from: .nan, to: later) == 0)
    }

    @Test func startedAtIsTheSameSampleTheDeltaIsMeasuredFrom() {
        let start = DiagnosticsClock.now()

        #expect(DiagnosticsClock.startedAtMilliseconds(start) == start * 1_000)
        let elapsed = DiagnosticsClock.elapsedMilliseconds(since: start)
        #expect(elapsed >= 0)
        #expect(elapsed < 5_000)
        #expect(DiagnosticsClock.elapsedMillisecondsInt(since: start) >= 0)
    }

    /// `CACurrentMediaTime()` and `ProcessInfo.processInfo.systemUptime` read the
    /// same monotonic mach clock, which is why the existing `systemUptime`
    /// probes stay directly comparable with `DiagnosticsClock` samples and were
    /// deliberately left alone. If this ever stops holding, the D-4 unification
    /// claim is wrong and every mixed record needs revisiting.
    @Test func diagnosticsClockSharesTheSystemUptimeBase() {
        let clockSample = DiagnosticsClock.now()
        let uptimeSample = ProcessInfo.processInfo.systemUptime

        #expect(abs(clockSample - uptimeSample) < 0.5)
    }

    /// Source pin for the converted instrumentation. These files measured work
    /// with `Date()`; nothing may reintroduce a wall-clock elapsed there.
    @Test func convertedInstrumentationNoLongerMeasuresWithTheWallClock() throws {
        let converted = [
            "Taption/Core/Release/Media/WaveformAsyncLoader.swift",
            "Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift",
            "Taption/Core/Release/Media/WaveformSpeechRegionCombinedAsyncLoader.swift",
            "Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift",
            "Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift"
        ]

        for path in converted {
            let source = try diagnosticsSourceText(path)
            #expect(
                !source.contains("Date().timeIntervalSince("),
                "\(path) measures elapsed work with the wall clock"
            )
            #expect(
                source.contains("DiagnosticsClock."),
                "\(path) lost its monotonic instrumentation clock"
            )
        }
    }

    /// The debounce wait may never be folded into the build number again.
    @Test func viewportIndexBuildSeparatesDebounceWaitFromBuildWork() throws {
        let source = try diagnosticsSourceText(
            "Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift"
        )

        #expect(source.contains("\"debounce_wait_ms\""))
        #expect(source.contains("\"schedule_latency_ms\""))
        #expect(source.contains("\"prepare_elapsed_ms\""))
        #expect(source.contains("\"started_at_ms\""))
        #expect(source.contains("\"background_build_elapsed_ms\""))
    }
}

private func diagnosticsSourceText(_ path: String) throws -> String {
    let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(
        contentsOf: iosRoot.appendingPathComponent(path),
        encoding: .utf8
    )
}
