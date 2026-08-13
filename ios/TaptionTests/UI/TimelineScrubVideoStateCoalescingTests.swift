import Combine
import CoreGraphics
import Testing
@testable import Taption

@Suite(.serialized)
@MainActor
struct TimelineScrubVideoStateCoalescingTests {
    @Test func previewPublishesNarrowPositionUntilCommit() {
        let model = makeModel(sourceName: "scrub-preview.mp4")
        var publishedVideoFrames: [Int] = []
        var publishedLiveFrames: [Int] = []
        let videoStateCancellable = model.$videoState
            .dropFirst()
            .sink { publishedVideoFrames.append($0.currentFrame) }
        let livePositionCancellable = model.playTimePublisher
            .sink { publishedLiveFrames.append($0.currentFrame) }

        model.activeTimelineScrubPreviewFrame = 90
        model.previewTimelinePosition(toFrame: 90)

        #expect(model.videoState.currentFrame == 0)
        #expect(model.silentVideoState.currentFrame == 90)
        #expect(publishedVideoFrames.isEmpty)
        #expect(publishedLiveFrames == [90])

        // Returning to the committed frame must still replace the live mirror;
        // comparing against frozen `videoState` here would leave frame 90 stuck.
        model.activeTimelineScrubPreviewFrame = 0
        model.previewTimelinePosition(toFrame: 0)
        #expect(model.silentVideoState.currentFrame == 0)
        #expect(publishedLiveFrames == [90, 0])

        model.activeTimelineScrubPreviewFrame = nil
        model.previewTimelinePosition(toFrame: 120)

        withExtendedLifetime((videoStateCancellable, livePositionCancellable)) {
            #expect(model.videoState.currentFrame == 120)
            #expect(model.silentVideoState.currentFrame == 120)
            #expect(publishedVideoFrames == [120])
            #expect(publishedLiveFrames == [90, 0, 120])
        }
    }

    @Test func coalescedSeekKeepsPublishedVideoStateFrozen() {
        let model = makeModel(sourceName: "scrub-seek.mp4")
        var publishedVideoFrames: [Int] = []
        var publishedLiveFrames: [Int] = []
        let videoStateCancellable = model.$videoState
            .dropFirst()
            .sink { publishedVideoFrames.append($0.currentFrame) }
        let livePositionCancellable = model.playTimePublisher
            .sink { publishedLiveFrames.append($0.currentFrame) }

        model.seek(
            toFrame: 60,
            exact: false,
            clearsSelection: false,
            usesScrubCoalescing: true
        )

        #expect(model.videoState.currentFrame == 0)
        #expect(model.silentVideoState.currentFrame == 60)
        #expect(publishedVideoFrames.isEmpty)
        #expect(publishedLiveFrames == [60])

        model.seek(
            toFrame: 90,
            exact: true,
            clearsSelection: false,
            usesScrubCoalescing: false
        )

        withExtendedLifetime((videoStateCancellable, livePositionCancellable)) {
            #expect(model.videoState.currentFrame == 90)
            #expect(model.silentVideoState.currentFrame == 90)
            #expect(publishedVideoFrames == [90])
        }
    }

    @Test func presentedDragFrameIsNotRepublishedByDecoderDispatch() {
        let model = makeModel(sourceName: "scrub-single-fanout.mp4")
        var publishedLiveFrames: [Int] = []
        let livePositionCancellable = model.playTimePublisher
            .sink { publishedLiveFrames.append($0.currentFrame) }

        model.activeTimelineScrubPreviewFrame = 60
        model.previewTimelinePosition(toFrame: 60)
        model.seek(
            toFrame: 60,
            exact: false,
            clearsSelection: false,
            usesScrubCoalescing: true
        )

        withExtendedLifetime(livePositionCancellable) {
            #expect(publishedLiveFrames == [60])
            #expect(model.videoState.currentFrame == 0)
            #expect(model.silentVideoState.currentFrame == 60)
        }
    }

    @Test func sharedTimelineNavigationCommitsOnlyOnRelease() {
        let model = makeModel(sourceName: "scrub-entry-points.mp4")
        var publishedVideoFrames: [Int] = []
        let videoStateCancellable = model.$videoState
            .dropFirst()
            .sink { publishedVideoFrames.append($0.currentFrame) }

        model.scrubTimelineNavigation(
            toFrame: 60,
            finished: false,
            bypassesVADSnapping: true
        )
        #expect(model.videoState.currentFrame == 0)
        #expect(model.silentVideoState.currentFrame == 60)
        #expect(publishedVideoFrames.isEmpty)

        model.scrubTimelineNavigation(
            toFrame: 90,
            finished: false,
            bypassesVADSnapping: true
        )
        #expect(model.videoState.currentFrame == 0)
        #expect(model.silentVideoState.currentFrame == 90)
        #expect(publishedVideoFrames.isEmpty)

        model.scrubTimelineNavigation(
            toFrame: 90,
            finished: true,
            bypassesVADSnapping: true
        )

        withExtendedLifetime(videoStateCancellable) {
            #expect(model.videoState.currentFrame == 90)
            #expect(model.silentVideoState.currentFrame == 90)
            // Release must commit root videoState EXACTLY once. previewTimelinePosition
            // commits the target; the coalescing seek's else-branch previously wrote
            // the same target again (duplicate release publish). A count check — not
            // just allSatisfy — is what pins the ≤1 release-commit contract.
            #expect(publishedVideoFrames == [90])
        }
    }

    @Test func midScrubTimeObserverTickDoesNotPublishRootVideoState() {
        let model = makeModel(sourceName: "scrub-tick.mp4")
        var publishedVideoFrames: [Int] = []
        var publishedLiveFrames: [Int] = []
        let videoStateCancellable = model.$videoState
            .dropFirst()
            .sink { publishedVideoFrames.append($0.currentFrame) }
        let livePositionCancellable = model.playTimePublisher
            .sink { publishedLiveFrames.append($0.currentFrame) }

        // Begin a paused scrub through the gesture path (narrow publish only).
        model.activeTimelineScrubPreviewFrame = 60
        model.previewTimelinePosition(toFrame: 60)
        #expect(publishedVideoFrames.isEmpty)
        #expect(model.silentVideoState.currentFrame == 60)

        // The coalescing seek's AVPlayer time observer fires mid-scrub. Before the
        // fix, syncPlaybackState republished root videoState on every such tick
        // (the leak the STEP 1 tests never exercised because they never invoked the
        // observer callback). It must now track through the narrow live publisher.
        model.syncPlaybackState(currentTime: 2.0) // frame 60 @ 30 fps

        withExtendedLifetime((videoStateCancellable, livePositionCancellable)) {
            #expect(publishedVideoFrames.isEmpty)
            #expect(model.videoState.currentFrame == 0)
            #expect(model.silentVideoState.currentFrame == 60)
            #expect(publishedLiveFrames.allSatisfy { $0 == 60 })
        }
    }

    private func makeModel(sourceName: String) -> ContentViewModel {
        let model = ContentViewModel(previewMode: false)
        model.videoState = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: sourceName
        )
        return model
    }
}
