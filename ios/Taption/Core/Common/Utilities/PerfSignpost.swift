import Foundation
import os

/// Canonical app-wide interaction vocabulary. Per-input hot paths use only the
/// `PerfSignpost.beginRealtimeInteraction` / `endRealtimeInteraction` pair;
/// lifecycle logging and resource-governor work stay outside those callbacks.
nonisolated enum RealtimeInteractionKind: String, CaseIterable, Hashable, Sendable {
    case tap
    case drag
    case scrub
    case pinch
    case trim
    case keyboard
    case editTransition = "edit_transition"
    case menu
    case navigation
    case playback

    var signpostName: StaticString {
        switch self {
        case .tap: return "tap"
        case .drag: return "drag"
        case .scrub: return "scrub"
        case .pinch: return "pinch"
        case .trim: return "trim"
        case .keyboard: return "keyboard"
        case .editTransition: return "edit_transition"
        case .menu: return "menu"
        case .navigation: return "navigation"
        case .playback: return "playback"
        }
    }

    /// Stable array index for fixed-capacity hot-path ledgers. Keep this switch
    /// in the same order as `allCases`; unlike `firstIndex`, it performs no
    /// collection walk in an input callback.
    var fixedIndex: Int {
        switch self {
        case .tap: return 0
        case .drag: return 1
        case .scrub: return 2
        case .pinch: return 3
        case .trim: return 4
        case .keyboard: return 5
        case .editTransition: return 6
        case .menu: return 7
        case .navigation: return 8
        case .playback: return 9
        }
    }
}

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
    static let interactionCategory = "interaction"
    static let editingLatencyCategory = "editing_latency"
    static let waveformCategory = "waveform_render"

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

    typealias Interaction = RealtimeInteractionKind

    /// Opaque interval token for allocation-free begin/end calls on input hot
    /// paths. No dictionaries, actors, automation logs or resource work occur
    /// in either helper.
    nonisolated struct RealtimeInteractionInterval {
        fileprivate let kind: RealtimeInteractionKind
        fileprivate let state: OSSignpostIntervalState
    }

    nonisolated enum WaveformPhase: String, CaseIterable, Sendable {
        case loadApply = "load_apply"
        case panelIdentity = "panel_identity"
        case columnPreparation = "column_preparation"
        case canvasEncoding = "canvas_encoding"

        var signpostName: StaticString {
            switch self {
            case .loadApply: return "waveform_load_apply"
            case .panelIdentity: return "waveform_panel_identity"
            case .columnPreparation: return "waveform_column_preparation"
            case .canvasEncoding: return "waveform_canvas_encoding"
            }
        }
    }

    nonisolated enum EditingLatencyPhase: String, CaseIterable, Sendable {
        case inputToCommit = "input_to_commit"

        var signpostName: StaticString {
            switch self {
            case .inputToCommit: return "editing_input_to_commit"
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
    static let interactionSignposter = OSSignposter(
        subsystem: subsystem,
        category: interactionCategory
    )
    static let editingLatencySignposter = OSSignposter(
        subsystem: subsystem,
        category: editingLatencyCategory
    )
    static let waveformSignposter = OSSignposter(
        subsystem: subsystem,
        category: waveformCategory
    )

    @inline(__always)
    static func beginRealtimeInteraction(
        _ kind: RealtimeInteractionKind
    ) -> RealtimeInteractionInterval {
        RealtimeInteractionInterval(
            kind: kind,
            state: interactionSignposter.beginAnimationInterval(kind.signpostName)
        )
    }

    @inline(__always)
    static func endRealtimeInteraction(_ interval: RealtimeInteractionInterval) {
        interactionSignposter.endInterval(
            interval.kind.signpostName,
            interval.state
        )
    }
}

@MainActor
final class PerformanceInteractionIntervalRecorder {
    static let shared = PerformanceInteractionIntervalRecorder()
    private nonisolated static let diagnosticsDrainQueue = DispatchQueue(
        label: "com.taption.performance-interaction-diagnostics-drain",
        qos: .utility
    )

    private struct ActiveSource: Hashable {
        let kind: RealtimeInteractionKind
        let source: String
    }

    private struct ActiveInterval {
        let signpost: PerfSignpost.RealtimeInteractionInterval
        let startedUptime: TimeInterval
    }

    private struct ActiveEntry {
        let source: ActiveSource
        let interval: ActiveInterval
    }

    nonisolated enum DiagnosticPhase: Equatable, Sendable {
        case started
        case completed
    }

    nonisolated struct PendingDiagnostic: Sendable {
        let kind: RealtimeInteractionKind
        let phase: DiagnosticPhase
        let status: String
        let durationMilliseconds: Double
    }

    private struct PendingDiagnosticRing {
        private var entries: [PendingDiagnostic?]
        private var writeIndex = 0
        private(set) var count = 0

        init(capacity: Int = 512) {
            entries = Array(repeating: nil, count: max(1, capacity))
        }

        mutating func append(_ event: PendingDiagnostic) {
            entries[writeIndex] = event
            writeIndex = (writeIndex + 1) % entries.count
            count = min(entries.count, count + 1)
        }

        mutating func consumeAll() -> [PendingDiagnostic] {
            guard count > 0 else { return [] }
            let start = count == entries.count ? writeIndex : 0
            var result: [PendingDiagnostic] = []
            result.reserveCapacity(count)
            for offset in 0..<count {
                let index = (start + offset) % entries.count
                if let event = entries[index] {
                    result.append(event)
                }
                entries[index] = nil
            }
            count = 0
            writeIndex = 0
            return result
        }
    }

    /// Gesture/playback owners are bounded UI surfaces, not an unbounded event
    /// stream. Fixed slots avoid Dictionary storage growth or rehashing in the
    /// begin/end callback while retaining source-counted lifecycle semantics.
    private var activeIntervals: [ActiveEntry?] = Array(
        repeating: nil,
        count: 128
    )
    private var pendingDiagnostics = PendingDiagnosticRing()

    /// Read-only seam for the app-wide run-loop budget monitor. Multiple owners
    /// may hold the same kind; it remains active until its final source ends.
    var currentActiveKinds: Set<RealtimeInteractionKind> {
        Set(activeIntervals.compactMap { $0?.source.kind })
    }

    func activeSourceCount(for kind: RealtimeInteractionKind) -> Int {
        activeIntervals.reduce(into: 0) { count, entry in
            if entry?.source.kind == kind { count += 1 }
        }
    }

    func begin(
        _ interaction: PerfSignpost.Interaction,
        source: String = "default"
    ) {
        let source = source.isEmpty ? "default" : source
        let key = ActiveSource(kind: interaction, source: source)
        guard activeIntervalIndex(for: key) == nil,
              let freeIndex = activeIntervals.firstIndex(where: { $0 == nil }) else {
            return
        }
        BackgroundAnalysisInteractionGate.shared.setActive(
            true,
            for: interaction,
            source: source
        )
        activeIntervals[freeIndex] = ActiveEntry(
            source: key,
            interval: ActiveInterval(
                signpost: PerfSignpost.beginRealtimeInteraction(interaction),
                startedUptime: ProcessInfo.processInfo.systemUptime
            )
        )
        pendingDiagnostics.append(
            PendingDiagnostic(
                kind: interaction,
                phase: .started,
                status: "started",
                durationMilliseconds: 0
            )
        )
    }

    func end(
        _ interaction: PerfSignpost.Interaction,
        source: String = "default",
        status: String = "finished"
    ) {
        let source = source.isEmpty ? "default" : source
        let key = ActiveSource(kind: interaction, source: source)
        guard let index = activeIntervalIndex(for: key),
              let active = activeIntervals[index]?.interval else {
            return
        }
        activeIntervals[index] = nil
        BackgroundAnalysisInteractionGate.shared.setActive(
            false,
            for: interaction,
            source: source
        )
        PerfSignpost.endRealtimeInteraction(active.signpost)
        let durationMS = max(
            0,
            (ProcessInfo.processInfo.systemUptime - active.startedUptime) * 1_000
        )
        pendingDiagnostics.append(
            PendingDiagnostic(
                kind: interaction,
                phase: .completed,
                status: status,
                durationMilliseconds: durationMS
            )
        )
    }

    func cancel(
        _ interaction: PerfSignpost.Interaction,
        source: String = "default"
    ) {
        end(interaction, source: source, status: "cancelled")
    }

    private func activeIntervalIndex(for source: ActiveSource) -> Int? {
        activeIntervals.firstIndex { $0?.source == source }
    }

    /// Called from the main-run-loop `beforeWaiting` observer, after the measured
    /// input pass has closed. Dictionary/string construction and AutomationLogger
    /// work therefore never extend the owning input callback's synchronous
    /// budget. The compact fixed ring above is the only diagnostic write on that
    /// path.
    func drainPendingDiagnosticsOutsideInputCallback() {
        let events = pendingDiagnostics.consumeAll()
        guard !events.isEmpty else { return }
        Self.diagnosticsDrainQueue.async {
            for event in events {
                switch event.phase {
                case .started:
                    AutomationLogger.shared.log(
                        "performance_interaction_interval_started",
                        fields: [
                            "interaction": .string(event.kind.rawValue),
                            "signpost_category": .string(
                                PerfSignpost.interactionCategory
                            ),
                            "status": .string(event.status)
                        ]
                    )
                case .completed:
                    AutomationLogger.shared.log(
                        "performance_interaction_interval_completed",
                        fields: [
                            "interaction": .string(event.kind.rawValue),
                            "duration_ms": .double(
                                (event.durationMilliseconds * 100).rounded() / 100
                            ),
                            "signpost_category": .string(
                                PerfSignpost.interactionCategory
                            ),
                            "status": .string(event.status)
                        ]
                    )
                }
            }
        }
    }

    #if DEBUG
    var pendingDiagnosticCountForTesting: Int { pendingDiagnostics.count }

    func consumePendingDiagnosticsForTesting() -> [PendingDiagnostic] {
        pendingDiagnostics.consumeAll()
    }
    #endif
}
