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

    /// Nanosecond gates (`Task.sleep`-style thresholds) must be able to read
    /// this clock, otherwise they fall back to `DispatchTime.now()` and split
    /// the base again. The conversion clamps the same way the ms path does.
    @Test func nanosecondGatesReadTheSameClockAndNeverGoNegative() {
        let start = DiagnosticsClock.now()
        let elapsed = DiagnosticsClock.elapsedNanoseconds(since: start)

        #expect(elapsed < 5_000_000_000)
        // A future start (the backwards-pair hazard) yields zero, never a
        // wrapped `UInt64` that would trip a timeout gate instantly.
        #expect(DiagnosticsClock.elapsedNanoseconds(since: start + 60) == 0)
        #expect(DiagnosticsClock.elapsedNanoseconds(since: .nan) == 0)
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

    /// The dropped terminal record must decompose exactly like the installed
    /// one. It previously shipped only the build number and the total, so a
    /// drop that spent its time in the debounce read as unexplained work —
    /// the same misreading that produced the 270.9 ms "build".
    @Test func droppedViewportIndexRecordCarriesTheSameSpanBreakdown() throws {
        let source = try diagnosticsSourceText(
            "Taption/UI/Release/SubtitleEditorViewportAndScrollSupport.swift"
        )
        guard let droppedRange = source.range(of: "subtitle_editor_viewport_index_background_dropped"),
              let statusRange = source.range(
                  of: "\"status\": .string(\"dropped\")",
                  range: droppedRange.upperBound..<source.endIndex
              ) else {
            Issue.record("dropped record not found")
            return
        }
        let record = String(source[droppedRange.upperBound..<statusRange.lowerBound])

        for field in [
            "\"started_at_ms\"",
            "\"schedule_latency_ms\"",
            "\"debounce_wait_ms\"",
            "\"prepare_elapsed_ms\"",
            "\"background_build_elapsed_ms\"",
            "\"total_elapsed_ms\""
        ] {
            #expect(record.contains(field), "dropped viewport index record lost \(field)")
        }
    }

    /// The project-open waveform gates were the last instrumentation reading a
    /// third clock API (`DispatchTime.now().uptimeNanoseconds`) and the last
    /// logged durations shipping no start sample.
    @Test func waveformProjectOpenGatesReportOnTheDiagnosticsClock() throws {
        let gateFiles = [
            "Taption/UI/Release/ContentViewModel+NLEWaveform.swift",
            "Taption/UI/Release/ContentViewModel+WaveformProjectOpenScheduling.swift"
        ]

        for path in gateFiles {
            let source = try diagnosticsSourceText(path)
            #expect(
                !source.contains("DispatchTime.now().uptimeNanoseconds"),
                "\(path) still measures the waveform gate on a second clock API"
            )
            #expect(
                source.contains("DiagnosticsClock.now()"),
                "\(path) lost its monotonic gate start sample"
            )
            #expect(
                source.contains("\"started_at_ms\""),
                "\(path) logs a gate duration without the sample it started from"
            )
            #expect(
                source.contains("DiagnosticsClock.elapsedNanoseconds(since: gateStartedAt)"),
                "\(path) gate threshold no longer reads the diagnostics clock"
            )
        }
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
