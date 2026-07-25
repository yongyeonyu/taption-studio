import Combine
import CoreGraphics
import Testing
@testable import Taption

/// Playback boundary-crossing contract: while playing, crossing a subtitle
/// boundary must publish ONLY through the leaf visual-transaction bus — zero
/// root `objectWillChange` invalidations. The previous localized path fired an
/// explicit `objectWillChange.send()` per boundary (re-evaluating the whole
/// ContentView tree — the felt hitch when playback crosses a subtitle), solely
/// to refresh the editor panel, which now subscribes to the bus.
@Suite(.serialized)
@MainActor
struct PlaybackBoundaryRootInvalidationTests {
    @Test func playbackBoundaryCrossingPublishesLeafBusWithoutRootInvalidation() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "boundary.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "B")
        model.subtitles = [first, second]
        model.isPlaying = true

        // Enter the first subtitle (nil -> A is not a boundary transaction).
        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15))
        #expect(model.playbackVisualActiveSubtitleID == first.id)

        var rootInvalidations = 0
        var busActiveIDs: [UUID?] = []
        let rootCancellable = model.objectWillChange.sink { rootInvalidations += 1 }
        let busCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .sink { busActiveIDs.append($0.activeSubtitleID) }

        // Cross the boundary A -> B while playing (frame 70 = 2.33 s).
        let changed = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 70)

        withExtendedLifetime((rootCancellable, busCancellable)) {
            #expect(changed)
            // The leaf bus carried the visual transaction for every playback
            // surface (video overlay, timeline highlight, canvas, badge, panel).
            #expect(busActiveIDs == [second.id])
            // Zero root invalidations: the localized path no longer fires
            // objectWillChange, and playback selection sync stays deferred.
            #expect(rootInvalidations == 0)
            #expect(model.selectedSubtitleID == nil)
            #expect(model.pendingPlaybackSelectionSyncID == second.id)
            // The model-side visual ID keeps the computed activeSubtitleID
            // correct for whenever the next legitimate root evaluation runs.
            #expect(model.playbackVisualActiveSubtitleID == second.id)
        }
    }

    @Test func pausedActiveSubtitleChangeStillResolvesWithoutBusTransaction() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "paused.mp4"
        )
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "A")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "B")
        model.subtitles = [first, second]
        model.isPlaying = false

        var busTransactionCount = 0
        let busCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .sink { _ in busTransactionCount += 1 }

        #expect(model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 70))

        withExtendedLifetime(busCancellable) {
            // Paused transitions keep the pre-existing root-evaluated route:
            // no bus transaction, and the visual playback ID stays untouched
            // (the computed activeSubtitleID resolves from the frame index).
            #expect(busTransactionCount == 0)
            #expect(model.playbackVisualActiveSubtitleID == nil)
        }
    }

    @Test func timelineScrubBoundaryUsesLeafBusAndCommitsSelectionOnRelease() {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "timeline-scrub-boundary.mp4"
        )
        model.silentVideoState = model.videoState
        let first = SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "First")
        let second = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Second")
        model.subtitles = [first, second]
        model.selectedSubtitleID = first.id
        _ = model.syncPlaybackActiveSubtitleIfNeeded(currentFrame: 15)

        var rootInvalidations = 0
        var transactions: [PlaybackActiveSubtitleVisualTransaction] = []
        let rootCancellable = model.objectWillChange.sink { rootInvalidations += 1 }
        let busCancellable = PlaybackActiveSubtitleVisualTransactionBus.publisher
            .filter { $0.sourceName == "timeline-scrub-boundary.mp4" }
            .sink { transactions.append($0) }

        model.scrubTimelineNavigation(
            toFrame: 75,
            finished: false,
            bypassesVADSnapping: true
        )

        withExtendedLifetime((rootCancellable, busCancellable)) {
            #expect(rootInvalidations == 0)
            #expect(model.selectedSubtitleID == first.id)
            // Paused root state stays anchored to the committed selection;
            // every visible current-subtitle surface follows the leaf bus.
            #expect(model.activeSubtitleID == first.id)
            #expect(transactions.count == 1)
            #expect(transactions[0].presentationSource == .timelineTrackpad)
            #expect(!transactions[0].isFinal)
            #expect(transactions[0].activeSubtitleID == second.id)
            #expect(transactions[0].activeSubtitleText == "Second")
        }

        model.scrubTimelineNavigation(
            toFrame: 75,
            finished: true,
            bypassesVADSnapping: true
        )

        #expect(model.selectedSubtitleID == second.id)
        #expect(transactions.last?.presentationSource == .timelineTrackpad)
        #expect(transactions.last?.isFinal == true)
        #expect(transactions.last?.activeSubtitleID == second.id)
    }
}
