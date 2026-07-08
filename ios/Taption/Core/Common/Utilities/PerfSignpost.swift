import Foundation
import os

/// Canonical performance-instrumentation vocabulary for the reactive-body re-eval
/// hot path (perf-technique research M4 — the KPD-ownable half of the perf-CI-gate
/// cluster).
///
/// Defines ONE set of names so the same vocabulary feeds both:
///  1. Instruments / `XCTOSSignpostMetric` via `OSSignposter` intervals, and
///  2. the JSONL automation log that the fail-closed benchmark gate
///     `ios/Scripts/analyze_reactive_body_reeval_cost.py` parses.
///
/// This eliminates name drift between the emit site (Dex render-core wires the
/// intervals/log rows into the four audited hot boundaries) and the gate (KPD).
/// The gate keys off `HotPath.logEventName`, `Field.rawValue`, `FlagState.rawValue`
/// and `auditedCacheNames`, so as long as instrumentation uses these constants the
/// gate can never silently miss a renamed event.
nonisolated enum PerfSignpost {
    static let subsystem = "com.taption.perf"
    static let category = "reactive_body_reeval"

    /// The four audited hot-path boundaries from the cost audit.
    /// `logEventName` is the exact string the benchmark gate expects.
    nonisolated enum HotPath: String, CaseIterable, Sendable {
        /// One reactive SwiftUI `body` evaluation on the timeline hot path.
        case reactiveBodyEval = "nle_reactive_body_eval"
        /// One cache key/signature (re)build — with `Field.cache` + `Field.hit`.
        case cacheBuild = "nle_cache_build"
        /// One playback/display tick.
        case playbackTick = "nle_playback_tick"
        /// One playback tick's main-actor hop — with `Field.allocated` (whether a
        /// per-tick `Task{@MainActor}` was allocated; the value `SingleSlotMailbox`
        /// drives to `false`).
        case playbackTickMainHop = "nle_playback_tick_mainhop"

        var logEventName: String { rawValue }

        /// Interval/event label for the Instruments Points-of-Interest lane and
        /// `XCTOSSignpostMetric.customWithName(_:)`.
        var signpostName: StaticString {
            switch self {
            case .reactiveBodyEval: return "reactive_body_eval"
            case .cacheBuild: return "cache_build"
            case .playbackTick: return "playback_tick"
            case .playbackTickMainHop: return "playback_tick_mainhop"
            }
        }
    }

    /// Automation-log field keys the benchmark gate reads.
    nonisolated enum Field: String, Sendable {
        case flagState = "flag_state"
        case cache
        case hit
        case allocated
    }

    /// `flag_state` values for the paired flag-off (baseline) / flag-on (candidate)
    /// device runs the gate compares.
    nonisolated enum FlagState: String, Sendable {
        case on
        case off
    }

    /// The audited `Field.cache` values.
    nonisolated enum Cache: String, CaseIterable, Sendable {
        case visibleLayout = "visibleLayoutCache"
        case blockCollection = "blockCollectionCache"
        case textLayoutPass = "textLayoutPassCache"
        case staticTextRaster = "staticTextRasterCache"
        case staticTextSurface = "staticTextSurfaceCache"
        case staticFillSurface = "staticFillSurfaceCache"
        case staticRenderSignature = "staticRenderSignature"
    }

    /// The seven audited `SubtitleFrameTrackView` caches (the `Field.cache` values
    /// a `cacheBuild` row may carry), per the reactive-body re-eval cost audit.
    static let auditedCacheNames: [String] = Cache.allCases.map(\.rawValue)

    /// Shared signposter (near-zero cost when the log isn't being captured, so it
    /// is safe to leave wired in shipping builds).
    static let signposter = OSSignposter(subsystem: subsystem, category: category)
}
