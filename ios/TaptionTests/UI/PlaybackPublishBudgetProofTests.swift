import Combine
import Foundation
import Testing
@testable import Taption

// MARK: - P3 local model-publish fan-out gate
//
// What this measures: how often the root view-model (`ContentViewModel`, an
// ObservableObject) PUBLISHES during representative playback gestures. The
// harness subscribes to `model.objectWillChange` and counts emissions. That is
// a MODEL-PUBLISH count — the number of times the root view-model announces a
// change — NOT the number of child-widget SwiftUI body reevaluations.
//
// What this does NOT measure — read before repurposing: P1 (concrete widget
// host -> stable identity -> child body skip) reduces CHILD body reevaluations
// that react to a publish; it does NOT reduce how often the model publishes. A
// boundary crossing still publishes once whether P1 is on or off, so this gate
// is flag-invariant w.r.t. P1 and must NOT be run flag-on as "P1 proof" — it
// would read 1 either way and be misread as "P1 ineffective". P1 is proven by
// the structural EditorWidgetHostConcreteKindTests + Dex on-device CPU. This
// harness is the model-publish fan-out axis (publisher-split / P2-adjacent) and
// a regression guard on publish frequency.
//
// It edits NO product hot-path source. It drives ContentViewModel through its
// existing public playback interface (`syncPlaybackState`) and reads the
// existing `swiftui_playback_publish_budget` automation counters plus the
// `model.objectWillChange` stream.
//
// Assertion style — `<=` CEILINGS, pinned to the counts observed at this branch
// point (main 8ccf15ce1). A ceiling is a robust CI regression gate: it stays
// green at the current fan-out (0/1/5) and would only red on a genuine
// regression (a count climbing above its ceiling). If a later publisher-split
// lowers a count, ratchet the ceiling down and that constant diff documents the
// win. The scenario driver (`runScenario`) is parameterized on (setup,
// scenario) closures so the same scenarios re-run unchanged on a fix branch.

@Suite @MainActor struct PlaybackPublishBudgetProofTests {

    // MARK: Ceilings (model-publish fan-out, `<=`)

    private enum Ceiling {
        /// Steady playback ticks within a single subtitle. The model does not
        /// publish (position flows via the lightweight playTimePublisher): 0.
        static let steadyModelPublish = 0

        /// One subtitle boundary crossing. The model publishes once = 1.
        /// Flag-invariant w.r.t. P1. A publisher-split could later drive this to 0.
        static let boundaryModelPublish = 1

        /// Representative scroll across 6 subtitles (5 boundary crossings) = one
        /// model publish per crossing = 5.
        static let aggregateModelPublish = 5

        /// A boundary crossing must never trigger a whole-surface video-state
        /// publish; it localizes to a visual transaction. Already 0.
        static let wholeSurfaceVideoStatePublishPerBoundary = 0
    }

    // MARK: Probe

    /// Captures the last `swiftui_playback_publish_budget` sample and the number
    /// of `model.objectWillChange` (model-publish) emissions observed while
    /// `scenario` ran.
    private struct BudgetProbe {
        let modelPublishCount: Int
        let budgetFields: [String: AutomationLogValue]
        let publishedFrames: [Int]

        func int(_ key: String) -> Int {
            if case .int(let value)? = budgetFields[key] { return value }
            return -1
        }
    }

    /// Builds a model, applies `setup`, subscribes to `model.objectWillChange`,
    /// runs `scenario`, flushes a budget sample, and returns the probe.
    /// Subscription happens AFTER `setup` so the @Published setup assignments do
    /// not pollute the model-publish count.
    private func runScenario(
        setup: (ContentViewModel) -> Void,
        scenario: (ContentViewModel) -> Void
    ) -> BudgetProbe {
        var budgetEvents: [[String: AutomationLogValue]] = []
        let model = ContentViewModel(previewMode: false, automationLogger: { event, fields in
            if event == "swiftui_playback_publish_budget" {
                budgetEvents.append(fields)
            }
        })

        setup(model)

        var publishedFrames: [Int] = []
        let positionCancellable = model.playTimePublisher
            .sink { publishedFrames.append($0.currentFrame) }

        var modelPublishCount = 0
        let publishCancellable = model.objectWillChange
            .sink { _ in modelPublishCount += 1 }

        scenario(model)
        model.logPlaybackSwiftUIPublishBudgetSample()

        return withExtendedLifetime((positionCancellable, publishCancellable)) {
            BudgetProbe(
                modelPublishCount: modelPublishCount,
                budgetFields: budgetEvents.last ?? [:],
                publishedFrames: publishedFrames
            )
        }
    }

    private func makeVideoState(sourceName: String) -> VideoPresentationState {
        VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: sourceName
        )
    }

    // MARK: Scenario 1 — steady playback scroll must not publish the model

    @Test func steadyPlaybackTicksDoNotPublishModel() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 4, text: "Steady")
        let probe = runScenario(setup: { model in
            model.videoState = makeVideoState(sourceName: "proof-steady.mp4")
            model.silentVideoState = model.videoState
            model.subtitles = [subtitle]
            model.isPlaying = true
            // Prime the active subtitle so the first measured tick is steady-state.
            model.syncPlaybackState(currentTime: 0.5)
        }, scenario: { model in
            model.syncPlaybackState(currentTime: 0.6)
            model.syncPlaybackState(currentTime: 0.7)
            model.syncPlaybackState(currentTime: 0.8)
        })

        // Steady playback routes position via the lightweight playTimePublisher,
        // so the root view-model never publishes: ceiling 0.
        #expect(probe.modelPublishCount <= Ceiling.steadyModelPublish)
        // Positions still flow to the lightweight position channel.
        #expect(probe.publishedFrames == [18, 21, 24])
        #expect(probe.int("c110_boundary_video_state_publish_count") <= Ceiling.wholeSurfaceVideoStatePublishPerBoundary)
    }

    // MARK: Scenario 2 — boundary crossing localizes, no whole-surface publish

    @Test func boundaryCrossingStaysWithinLocalizedTransactionBudget() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "First")
        let second = SubtitleSegment(index: 2, start: 1, end: 2, text: "Second")
        let probe = runScenario(setup: { model in
            model.videoState = makeVideoState(sourceName: "proof-boundary.mp4")
            model.silentVideoState = model.videoState
            model.subtitles = [first, second]
            model.isPlaying = true
            model.syncPlaybackState(currentTime: 0.5)
        }, scenario: { model in
            model.syncPlaybackState(currentTime: 1.5) // crosses first -> second
        })

        // A boundary crossing publishes the model once (flag-invariant w.r.t. P1).
        #expect(probe.modelPublishCount <= Ceiling.boundaryModelPublish)
        // Flag-invariant: boundary localizes rather than publishing the whole
        // surface, and the root active-subtitle publish never fires.
        #expect(
            probe.int("c110_boundary_video_state_publish_count")
                <= Ceiling.wholeSurfaceVideoStatePublishPerBoundary
        )
        #expect(probe.int("c111_budget_root_active_subtitle_publish_count") <= 0)
    }

    // MARK: Scenario 3 — representative mixed gesture/scroll aggregate budget

    @Test func representativePlaybackScrollAggregateStaysWithinBudget() {
        let subtitles = (0..<6).map { i in
            SubtitleSegment(index: i + 1, start: Double(i), end: Double(i) + 1, text: "Line \(i)")
        }
        let probe = runScenario(setup: { model in
            model.videoState = makeVideoState(sourceName: "proof-aggregate.mp4")
            model.silentVideoState = model.videoState
            model.subtitles = subtitles
            model.isPlaying = true
            model.syncPlaybackState(currentTime: 0.1)
        }, scenario: { model in
            // Representative scroll: many steady ticks crossing several boundaries.
            let times: [TimeInterval] = [
                0.3, 0.6, 0.9,        // within line 0
                1.2, 1.5, 1.8,        // cross into line 1
                2.4, 3.3, 4.2, 5.1    // sweep across lines 2..5
            ]
            for t in times { model.syncPlaybackState(currentTime: t) }
        })

        // Headline local gate: across a full representative scroll the model
        // publishes once per boundary crossing = 5, and no whole-surface
        // video-state publish occurs. `<=` ceiling: green now, red only on a
        // publish-fan-out regression; ratchet down if a publisher-split lowers it.
        #expect(probe.modelPublishCount <= Ceiling.aggregateModelPublish)
        #expect(probe.int("c110_boundary_video_state_publish_count") <= Ceiling.wholeSurfaceVideoStatePublishPerBoundary)
        // Every advancing tick reached the lightweight position channel.
        #expect(probe.publishedFrames.count == 10)
    }
}
