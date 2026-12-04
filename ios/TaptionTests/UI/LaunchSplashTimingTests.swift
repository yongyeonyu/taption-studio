import Testing
import UIKit
@testable import Taption

/// SPLFST1130: the logo assembly stays visible and Home loads behind it
/// (owner 2026-12-04).
@MainActor
struct LaunchSplashTimingTests {
    private func splash(reduceMotion: Bool) -> LaunchSplashLayerView {
        let view = LaunchSplashLayerView(
            wordmark: "FINALiER", textColor: .white, isLightTheme: false,
            reduceMotion: reduceMotion, onStarted: {}
        )
        view.frame = CGRect(x: 0, y: 0, width: 1024, height: 768)
        view.layoutIfNeeded()
        return view
    }

    @Test func launchSplashIsLongEnoughToSeeAndShort() {
        let total = TaptionLaunchSplashView.visibleSeconds(reduceMotion: false)
            + TaptionLaunchSplashView.fadeOutSeconds
        #expect(total >= 0.8, "splash takes \(total) s")
        #expect(total <= 1.3, "splash takes \(total) s")
    }

    @Test func reducedMotionSplashIsShort() {
        let total = TaptionLaunchSplashView.visibleSeconds(reduceMotion: true)
            + TaptionLaunchSplashView.fadeOutSeconds
        #expect(total <= 0.6, "reduced-motion splash takes \(total) s")
    }

    /// Render-server animations keep moving while the main thread builds Home.
    @Test func assemblyRunsOnCoreAnimation() {
        let view = splash(reduceMotion: false)
        #expect(view.animatedLayers.count > 10)
        for layer in view.animatedLayers {
            #expect(layer.animationKeys()?.isEmpty == false)
        }
    }

    @Test func reduceMotionShowsTheFinishedLockupWithoutAnimation() {
        #expect(splash(reduceMotion: true).animatedLayers.isEmpty)
    }

    @Test func editorMountsAfterTheLogoStartsAndLogoLeavesLast() {
        var sequence = LaunchSplashSequence(showsSplash: true)
        #expect(!sequence.isContentMounted && sequence.isSplashVisible)
        sequence.splashStarted()
        #expect(sequence.isContentMounted && sequence.isSplashVisible)
        #expect(!sequence.isSplashComplete)
        sequence.splashPlayed()
        #expect(sequence.isSplashComplete && sequence.isSplashVisible)
        sequence.splashFinished()
        #expect(sequence.isContentMounted && !sequence.isSplashVisible)
        #expect(LaunchSplashSequence(showsSplash: false).isContentMounted)
    }

    /// The first-start card must finish appearing while the logo covers it.
    @Test func logoCoversTheFirstStartCardUntilItHasAppeared() {
        #expect(TaptionLaunchSplashView.coverSeconds >= HelpWelcomeView.appearSeconds)
        for reduceMotion in [false, true] {
            #expect(TaptionLaunchSplashView.visibleSeconds(reduceMotion: reduceMotion)
                > TaptionLaunchSplashView.coverSeconds)
        }
    }

    @Test func documentOpenedAtLaunchIsDeliveredOnce() {
        let inbox = LaunchDocumentInbox()
        let url = URL(fileURLWithPath: "/tmp/a.finalier")
        inbox.receive(url)
        #expect(inbox.takeAll() == [url])
        #expect(inbox.takeAll().isEmpty)
    }
}
