import Combine
import CoreGraphics
import Testing
@testable import Taption

/// Scrub-tick root-invalidation contract. `isPlayheadSnapped` is a bare
/// `@Published` on the ContentViewModel god object, and ContentView is its only
/// observer — Combine fires `objectWillChange` from `willSet` with no equality
/// check, so re-writing the same Bool re-evaluated the entire editor tree on
/// every pan tick (up to 120Hz) just to pick a playhead line color.
///
/// The playback tick already guarded this (`syncPlaybackState`, covered by
/// `playbackTickDoesNotRepublishUnchangedPlayheadSnapState`). These tests pin the
/// same invariant for the scrub / snap / seek paths, while proving real snap
/// transitions still publish so the playhead line color stays correct.
@Suite(.serialized)
@MainActor
struct ScrubPlayheadSnapRootInvalidationTests {
    private func makeModel() -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "scrub.mp4"
        )
        model.silentVideoState = model.videoState
        return model
    }

    @Test func scrubTickDoesNotRepublishUnchangedPlayheadSnapState() {
        let model = makeModel()
        model.isPlayheadSnapped = false
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        // Two consecutive bypassing scrub ticks from an already-false state.
        model.scrubTimelineNavigation(toFrame: 30, finished: false, bypassesVADSnapping: true)
        model.scrubTimelineNavigation(toFrame: 45, finished: false, bypassesVADSnapping: true)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues.isEmpty)
            #expect(model.isPlayheadSnapped == false)
        }
    }

    @Test func scrubTickStillPublishesARealSnapReleaseTransition() {
        let model = makeModel()
        // Start snapped, then a bypassing scrub must release the snap exactly once.
        model.isPlayheadSnapped = true
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.scrubTimelineNavigation(toFrame: 30, finished: false, bypassesVADSnapping: true)
        model.scrubTimelineNavigation(toFrame: 45, finished: false, bypassesVADSnapping: true)

        withExtendedLifetime(cancellable) {
            // Exactly one transition — the second tick is already false and stays quiet.
            #expect(publishedValues == [false])
            #expect(model.isPlayheadSnapped == false)
        }
    }

    @Test func snapDisabledScrubDoesNotRepublishUnchangedState() {
        let model = makeModel()
        model.applyEditorInterfaceSettings(
            model.editorInterfaceSettings.updatingEnableMagnetSnapping(false)
        )
        model.isPlayheadSnapped = false
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        // Non-bypassing scrub routes through snapPlayheadFrameToVAD's disabled guard.
        model.scrubTimelineNavigation(toFrame: 30, finished: false)
        model.scrubTimelineNavigation(toFrame: 45, finished: false)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues.isEmpty)
            #expect(model.isPlayheadSnapped == false)
        }
    }

    @Test func seekDoesNotRepublishUnchangedPlayheadSnapState() {
        let model = makeModel()
        model.isPlayheadSnapped = false
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.seek(toFrame: 60)
        model.seek(toFrame: 90)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues.isEmpty)
            #expect(model.isPlayheadSnapped == false)
        }
    }

    @Test func seekStillReleasesAnActiveSnapExactlyOnce() {
        let model = makeModel()
        model.isPlayheadSnapped = true
        var publishedValues: [Bool] = []
        let cancellable = model.$isPlayheadSnapped
            .dropFirst()
            .sink { publishedValues.append($0) }

        model.seek(toFrame: 60)
        model.seek(toFrame: 90)

        withExtendedLifetime(cancellable) {
            #expect(publishedValues == [false])
            #expect(model.isPlayheadSnapped == false)
        }
    }
}
