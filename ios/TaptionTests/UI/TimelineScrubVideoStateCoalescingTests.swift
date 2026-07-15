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

    @Test func waveformAndTimelineNavigationCommitOnlyOnRelease() {
        let model = makeModel(sourceName: "scrub-entry-points.mp4")
        var publishedVideoFrames: [Int] = []
        let videoStateCancellable = model.$videoState
            .dropFirst()
            .sink { publishedVideoFrames.append($0.currentFrame) }

        model.scrubWaveform(toFrame: 60, finished: false)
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
            #expect(!publishedVideoFrames.isEmpty)
            #expect(publishedVideoFrames.allSatisfy { $0 == 90 })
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
