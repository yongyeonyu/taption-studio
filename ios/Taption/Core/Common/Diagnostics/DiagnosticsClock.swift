import Foundation
import QuartzCore

/// D-4: the single time base for diagnostic instrumentation.
///
/// Every measured duration in a log record must be a delta of one monotonic
/// clock, and the record must also carry the absolute sample the delta started
/// from so the number can be re-derived (and cross-checked against neighbouring
/// records) after the fact.
///
/// Why this exists: measurement code had been split across `Date()`
/// (wall clock — steps with NTP/timezone corrections and is not monotonic),
/// `DispatchTime.now()` and `CACurrentMediaTime()`. A wall-clock delta can go
/// backwards or jump, which makes a "270.9 ms build over zero subtitles"
/// indistinguishable from a real regression. `CACurrentMediaTime()` and
/// `ProcessInfo.processInfo.systemUptime` read the same monotonic mach clock, so
/// existing `systemUptime` probes remain directly comparable with these samples.
///
/// Product logic that legitimately needs wall-clock time (file modification
/// dates, cache expiry, "saved at" stamps, log record timestamps) must keep
/// using `Date`. This type is only for measuring elapsed work.
nonisolated enum DiagnosticsClock {
    /// Monotonic sample. Use one call per phase and keep the value.
    static func now() -> CFTimeInterval {
        CACurrentMediaTime()
    }

    static func milliseconds(from start: CFTimeInterval, to end: CFTimeInterval) -> Double {
        let delta = (end - start) * 1_000
        return delta.isFinite ? max(0, delta) : 0
    }

    static func elapsedMilliseconds(since start: CFTimeInterval) -> Double {
        milliseconds(from: start, to: now())
    }

    static func elapsedMillisecondsInt(since start: CFTimeInterval) -> Int {
        Int(elapsedMilliseconds(since: start).rounded())
    }

    /// For gates whose threshold is expressed in nanoseconds (`Task.sleep`
    /// style). Converting here keeps those call sites on this clock instead of
    /// reintroducing `DispatchTime.now().uptimeNanoseconds` as a second base.
    static func elapsedNanoseconds(since start: CFTimeInterval) -> UInt64 {
        let nanoseconds = (elapsedMilliseconds(since: start) * 1_000_000).rounded()
        guard nanoseconds.isFinite, nanoseconds > 0 else { return 0 }
        return nanoseconds >= Double(UInt64.max) ? UInt64.max : UInt64(nanoseconds)
    }

    static func seconds(from start: CFTimeInterval, to end: CFTimeInterval) -> TimeInterval {
        let delta = end - start
        return delta.isFinite ? max(0, delta) : 0
    }

    static func elapsedSeconds(since start: CFTimeInterval) -> TimeInterval {
        seconds(from: start, to: now())
    }

    /// Value for the `started_at_ms` field that ships next to every elapsed
    /// number, so a reader can reconstruct the interval instead of trusting the
    /// label.
    static func startedAtMilliseconds(_ start: CFTimeInterval) -> Double {
        start * 1_000
    }
}
