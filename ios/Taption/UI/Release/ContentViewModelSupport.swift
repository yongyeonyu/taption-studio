import AVFoundation
import AVKit
import Combine
import Foundation
import SwiftUI
import TaptionCoreEngine
import TaptionCutAnalysisKit
import FinalierProjectFormatKit
import UniformTypeIdentifiers

struct WaveformPresentationState: Equatable, Sendable {
    let peaks: [Float]
    let cache: WaveformLowResolutionCache
    let loadState: WaveformLoadState
}

nonisolated struct TimelineCacheBuildProfile: Equatable, Sendable {
    var totalMilliseconds = 0.0
    var sourceOrderCheckMilliseconds = 0.0
    var quantizationCorrectionMilliseconds = 0.0
    var displayedIndexMilliseconds = 0.0
    var timelineExtentMilliseconds = 0.0
    var timelineRowsMilliseconds = 0.0
    var overlapDetectionMilliseconds = 0.0
    var displayedFrameIndexMilliseconds = 0.0
    var timelineFrameIndexMilliseconds = 0.0
    var subtitleIndexSnapshotMilliseconds = 0.0
    var cacheAssemblyMilliseconds = 0.0
}

nonisolated struct SubtitleTimingCommitProfile: Equatable, Sendable {
    let revision: Int
    let didSetMilliseconds: Double
    let timelineSpliceMilliseconds: Double
    let presentationPublishMilliseconds: Double
    let followUpMilliseconds: Double
    let timelineSpliceInstalled: Bool
}

nonisolated struct SubtitleTimingSpliceOutcome: Equatable, Sendable {
    let revision: Int
    let installed: Bool
}

/// Why one O(document) `buildTimelineCache` pass had to run. The instrumentation
/// used to record only THAT a rebuild happened, which made "107 rebuilds in one
/// session" unattributable: a cold project open, a declined splice and a
/// recognition-streaming publish all looked identical. Every invalidation seam
/// stamps its cause here and the rebuild consumes it, so a device session can be
/// read as a trigger distribution instead of a count.
nonisolated enum TimelineCacheFullRebuildReason: String, CaseIterable, Sendable {
    /// No cache existed yet (first access after launch/media open/project open).
    case cold = "cold"
    /// A subtitles commit whose splice route declined, by shape.
    case subtitleTextSpliceDeclined = "subtitle_text_splice_declined"
    case subtitleTimingSpliceDeclined = "subtitle_timing_splice_declined"
    case subtitleReplacementSpliceDeclined = "subtitle_replacement_splice_declined"
    case subtitleUnchangedReinstallDeclined = "subtitle_unchanged_reinstall_declined"
    /// The diff was too wide to splice (ripple/renumber/bulk rewrite).
    case subtitleEditUnsupportedShape = "subtitle_edit_unsupported_shape"
    /// The commit had no warm cache to splice from.
    case subtitleEditWithoutWarmCache = "subtitle_edit_without_warm_cache"
    /// The commit emptied the document.
    case subtitleDocumentEmptied = "subtitle_document_emptied"
    /// Progressive speech-recognition snapshot publish (streaming).
    case recognitionStreamingPublish = "recognition_streaming_publish"
    /// The NLE clip timeline changed (cut/trim/move/delete).
    case clipTimelineChanged = "clip_timeline_changed"
    /// fps or total-frame envelope changed under the cache.
    case videoEnvelopeChanged = "video_envelope_changed"
    /// A playback-deferred invalidation was flushed after playback settled.
    case playbackDeferredInvalidationFlush = "playback_deferred_invalidation_flush"
    /// The cache was live but its signature no longer matched the caller's
    /// document/fps/envelope (no invalidation seam claimed it).
    case signatureMismatch = "signature_mismatch"
}

nonisolated struct TimelineCacheBuildProfiler {
    private let enabled: Bool
    private let startedUptime: TimeInterval
    private var profile = TimelineCacheBuildProfile()

    init(enabled: Bool) {
        self.enabled = enabled
        startedUptime = enabled ? ProcessInfo.processInfo.systemUptime : 0
    }

    @inline(__always)
    mutating func measure<Value>(
        _ keyPath: WritableKeyPath<TimelineCacheBuildProfile, Double>,
        _ operation: () -> Value
    ) -> Value {
        guard enabled else { return operation() }
        let started = ProcessInfo.processInfo.systemUptime
        let value = operation()
        profile[keyPath: keyPath] = max(
            0,
            (ProcessInfo.processInfo.systemUptime - started) * 1_000
        )
        return value
    }

    mutating func finished() -> TimelineCacheBuildProfile? {
        guard enabled else { return nil }
        profile.totalMilliseconds = max(
            0,
            (ProcessInfo.processInfo.systemUptime - startedUptime) * 1_000
        )
        return profile
    }
}

/// Leaf-owned waveform presentation state. Large partial/final peak snapshots
/// must invalidate only the waveform panel, not the root editor model and every
/// sibling SwiftUI surface that observes it.
@MainActor
final class WaveformPresentationStore: ObservableObject {
    @Published private(set) var state: WaveformPresentationState
    /// Publish accounting (660): one `replace` is one full rebuild of the
    /// timeline panel subtree, so the store must be able to prove how many it
    /// actually performed.
    private(set) var publishLedger = WaveformPresentationPublishLedger()

    init(state: WaveformPresentationState) {
        self.state = state
    }

    func replace(
        peaks: [Float],
        cache: WaveformLowResolutionCache,
        loadState: WaveformLoadState
    ) {
        // A restatement of the resident presentation is not a change; letting
        // it through re-evaluated the whole waveform panel body for nothing.
        // Fail-closed: only a provably identical write is dropped.
        if WaveformPresentationRepublishPolicy.isProvablyIdentical(
            currentPeaks: state.peaks,
            currentCache: state.cache,
            currentLoadState: state.loadState,
            nextPeaks: peaks,
            nextCache: cache,
            nextLoadState: loadState
        ) {
            publishLedger.recordSuppressedRepublish()
            return
        }
        publishLedger.recordPublish()
        state = WaveformPresentationState(
            peaks: peaks,
            cache: cache,
            loadState: loadState
        )
    }

    /// Test seam so a focused test can pin publish counts per scenario.
    func resetPublishLedgerForTesting() {
        publishLedger.reset()
    }
}

#if DEBUG
/// Fixed-slot attribution for the physical D2/D3/D4 scrub budget probe.
/// It is launch-gated to the interaction-performance plan and appends only
/// scalars, so the measurement does not add logging, locks or dictionaries to
/// the input callback it is diagnosing.
struct EditingLatencyScrubStageSnapshot {
    let preflightMilliseconds: [Double]
    let liveSurfaceMilliseconds: [Double]
    let seekDecisionMilliseconds: [Double]
    let seekDispatchMilliseconds: [Double]
    let finalizationMilliseconds: [Double]
    let totalMilliseconds: [Double]
}

struct EditingLatencyScrubStageProbe {
    static let isEnabled: Bool = {
        let environment = ProcessInfo.processInfo.environment
        let plan = environment["TAPTION_BETA_DEVICE_TEST_PLAN"]
        return environment["TAPTION_BETA_DEVICE_TEST"] == "1"
            && (plan == "interaction_performance"
                || plan == "interaction_subtitle_performance")
    }()

    private var preflightMilliseconds: [Double] = []
    private var liveSurfaceMilliseconds: [Double] = []
    private var seekDecisionMilliseconds: [Double] = []
    private var seekDispatchMilliseconds: [Double] = []
    private var finalizationMilliseconds: [Double] = []
    private var totalMilliseconds: [Double] = []

    mutating func reset() {
        preflightMilliseconds.removeAll(keepingCapacity: true)
        liveSurfaceMilliseconds.removeAll(keepingCapacity: true)
        seekDecisionMilliseconds.removeAll(keepingCapacity: true)
        seekDispatchMilliseconds.removeAll(keepingCapacity: true)
        finalizationMilliseconds.removeAll(keepingCapacity: true)
        totalMilliseconds.removeAll(keepingCapacity: true)
        preflightMilliseconds.reserveCapacity(64)
        liveSurfaceMilliseconds.reserveCapacity(64)
        seekDecisionMilliseconds.reserveCapacity(64)
        seekDispatchMilliseconds.reserveCapacity(64)
        finalizationMilliseconds.reserveCapacity(64)
        totalMilliseconds.reserveCapacity(64)
    }

    @inline(__always)
    mutating func record(
        preflight: Double,
        liveSurface: Double,
        seekDecision: Double,
        seekDispatch: Double,
        finalization: Double,
        total: Double
    ) {
        guard Self.isEnabled else { return }
        preflightMilliseconds.append(preflight)
        liveSurfaceMilliseconds.append(liveSurface)
        seekDecisionMilliseconds.append(seekDecision)
        seekDispatchMilliseconds.append(seekDispatch)
        finalizationMilliseconds.append(finalization)
        totalMilliseconds.append(total)
    }

    var snapshot: EditingLatencyScrubStageSnapshot {
        EditingLatencyScrubStageSnapshot(
            preflightMilliseconds: preflightMilliseconds,
            liveSurfaceMilliseconds: liveSurfaceMilliseconds,
            seekDecisionMilliseconds: seekDecisionMilliseconds,
            seekDispatchMilliseconds: seekDispatchMilliseconds,
            finalizationMilliseconds: finalizationMilliseconds,
            totalMilliseconds: totalMilliseconds
        )
    }
}
#endif

extension WaveformPresentationStore {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \WaveformPresentationStore.state,
            \WaveformPresentationStore._state
        ]
    }
}
