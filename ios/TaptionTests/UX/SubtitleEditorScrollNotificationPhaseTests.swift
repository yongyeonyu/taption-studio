import Foundation
import Testing
import UIKit
@testable import Taption

/// Scrub center-handoff SwiftUI phase contract (660 device evidence: SwiftUI
/// logged "Modifying state during view update" inside the synthesized touch
/// activity, right after `subtitle_editor_scrub_center_handoff_requested`).
///
/// The subtitle editor's scroll bridge writes `@State` (`scrollOffsetY`,
/// `isScrollMovementSettled`) from `SubtitleEditorScrollDriver` callbacks, and
/// every "current value" seed call site runs inside a SwiftUI view update:
/// `SubtitleEditorScrollViewResolver.updateUIView`, `ResolverView.layoutSubviews`
/// (both reach `attach` through `resolveIfNeeded`) and the KVO `.initial`
/// sample installed from them. These tests pin the split: seeds are deferred,
/// live scroll movement still reaches every mirrored surface in the same turn
/// (promoted retained transcript contract).
@Suite(.serialized)
struct SubtitleEditorScrollNotificationPhaseTests {
    @MainActor
    private static func makeScrollView(offsetY: CGFloat) -> UIScrollView {
        let scrollView = UIScrollView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 480)
        )
        scrollView.contentSize = CGSize(width: 320, height: 4_000)
        scrollView.contentOffset = CGPoint(x: 0, y: offsetY)
        return scrollView
    }

    @MainActor
    private static func drainMainQueueTurns(_ turns: Int = 3) async {
        for _ in 0..<turns {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    @Test func PolicyDeliversOnlyLiveScrollSynchronously() {
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy.deliversSynchronously(
                source: .liveScroll
            )
        )
        #expect(
            !SubtitleEditorScrollNotificationPhasePolicy.deliversSynchronously(
                source: .attachSeed
            )
        )
        #expect(
            !SubtitleEditorScrollNotificationPhasePolicy.deliversSynchronously(
                source: .attachReentrySeed
            )
        )
        #expect(
            !SubtitleEditorScrollNotificationPhasePolicy.deliversSynchronously(
                source: .handlerRegistrationSeed
            )
        )
    }

    @Test func PolicyNamesViewUpdatePhasesAndCapsDiagnosticRows() {
        #expect(
            !SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(.none)
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(
                .scrollResolverUpdateUIView
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(
                .scrollResolverLayoutSubviews
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(
                .scrubTranscriptUpdateUIView
            )
        )
        let cap = SubtitleEditorScrollNotificationPhasePolicy
            .inViewUpdateDiagnosticRowCap
        #expect(cap > 0)
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .shouldLogInViewUpdateDelivery(
                    phase: .scrollResolverUpdateUIView,
                    recordedCount: cap - 1
                )
        )
        #expect(
            !SubtitleEditorScrollNotificationPhasePolicy
                .shouldLogInViewUpdateDelivery(
                    phase: .scrollResolverUpdateUIView,
                    recordedCount: cap
                )
        )
        #expect(
            !SubtitleEditorScrollNotificationPhasePolicy
                .shouldLogInViewUpdateDelivery(
                    phase: .none,
                    recordedCount: 0
                )
        )
    }

    /// The regression itself: registering handlers and attaching from inside a
    /// view update must not call them back synchronously.
    @MainActor
    @Test func HandlerRegistrationAndAttachDeliverNothingInsideTheViewUpdate() async {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        let driver = SubtitleEditorScrollDriver()
        let scrollView = Self.makeScrollView(offsetY: 240)
        var offsetDeliveries: [CGFloat] = []
        var settledDeliveries: [Bool] = []

        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrollResolverUpdateUIView
        ) {
            driver.setOnScrollOffsetChanged { offsetDeliveries.append($0) }
            driver.setOnScrollMovementSettledChanged { settledDeliveries.append($0) }
            driver.attach(scrollView: scrollView)
            // Second resolve pass in the same update (layoutSubviews reaches the
            // same `attach` with the same scroll view).
            driver.attach(scrollView: scrollView)
        }

        #expect(offsetDeliveries.isEmpty)
        #expect(settledDeliveries.isEmpty)
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.inViewUpdateDeliveryCount == 0
        )

        await Self.drainMainQueueTurns()

        #expect(offsetDeliveries == [240])
        #expect(settledDeliveries == [true])
        // The seed landed outside the view update.
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.inViewUpdateDeliveryCount == 0
        )
        #expect(
            driver.lastNotificationSource == .handlerRegistrationSeed
                || driver.lastNotificationSource == .attachSeed
                || driver.lastNotificationSource == .attachReentrySeed
        )
    }

    /// Contract preserved: a real movement still reaches the shipping-list
    /// subscriber, the scrollbar and the promoted transcript mirror inside the
    /// same turn as the pixels.
    @MainActor
    @Test func LiveScrollMovementNotifiesEverySurfaceInTheSameTurn() async {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        let driver = SubtitleEditorScrollDriver()
        let scrollView = Self.makeScrollView(offsetY: 0)
        var offsetDeliveries: [CGFloat] = []
        var scrollbarDeliveries: [CGFloat] = []
        var mirrorDeliveries: [CGFloat] = []
        driver.setOnScrollOffsetChanged { offsetDeliveries.append($0) }
        driver.onScrollOffsetChangedForScrollbar = { scrollbarDeliveries.append($0) }
        driver.onScrollOffsetChangedForScrubMirror = { mirrorDeliveries.append($0) }
        driver.attach(scrollView: scrollView)
        await Self.drainMainQueueTurns()
        offsetDeliveries.removeAll()
        scrollbarDeliveries.removeAll()
        mirrorDeliveries.removeAll()

        scrollView.contentOffset = CGPoint(x: 0, y: 512)

        // Synchronous: no run-loop turn was awaited between the pixel move and
        // these assertions.
        #expect(offsetDeliveries.last == 512)
        #expect(scrollbarDeliveries.last == 512)
        #expect(mirrorDeliveries.last == 512)
        #expect(!offsetDeliveries.isEmpty)
        #expect(driver.lastNotificationSource == .liveScroll)
    }

    /// A center handoff scrolls the list programmatically; that echo must still
    /// arrive in the same turn (the mirror may not lag the shipping list).
    @MainActor
    @Test func ProgrammaticCenterScrollEchoesSynchronously() async {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        let driver = SubtitleEditorScrollDriver()
        let scrollView = Self.makeScrollView(offsetY: 0)
        var mirrorDeliveries: [CGFloat] = []
        driver.onScrollOffsetChangedForScrubMirror = { mirrorDeliveries.append($0) }
        driver.attach(scrollView: scrollView)
        await Self.drainMainQueueTurns()
        mirrorDeliveries.removeAll()

        #expect(driver.scrollTo(y: 800))

        #expect(mirrorDeliveries.last == 800)
        #expect(!mirrorDeliveries.isEmpty)
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.inViewUpdateDeliveryCount == 0
        )
    }

    /// Attribution diagnostics: bounded to one row per writer per handoff, and
    /// silent when no handoff armed the window.
    @MainActor
    @Test func HandoffAttributionWindowRecordsOneRowPerWriter() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        #expect(
            !SubtitleEditorScrollNotificationPhaseProbe
                .isHandoffAttributionWindowOpen
        )
        #expect(
            !SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "scroll_driver_notification",
                value: 12
            )
        )

        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 1_234
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe
                .isHandoffAttributionWindowOpen
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "scroll_driver_notification",
                value: 12
            )
        )
        #expect(
            !SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "scroll_driver_notification",
                value: 13
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "scroll_offset_preference",
                value: 14
            )
        )
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }

    /// The probe attributes an in-update delivery to the phase that owns it, so
    /// a device run can name the violating surface instead of bisecting.
    @MainActor
    @Test func ProbeAttributesInViewUpdateDeliveriesToTheirPhase() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        #expect(
            !SubtitleEditorScrollNotificationPhaseProbe.noteDelivery(
                source: .liveScroll,
                offsetY: 10
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.inViewUpdateDeliveryCount == 0
        )

        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrubTranscriptUpdateUIView
        ) {
            #expect(
                SubtitleEditorScrollNotificationPhaseProbe.noteDelivery(
                    source: .liveScroll,
                    offsetY: 20
                )
            )
        }
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.inViewUpdateDeliveryCount == 1
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.lastInViewUpdatePhase
                == .scrubTranscriptUpdateUIView
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.lastInViewUpdateSource
                == .liveScroll
        )
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }
}
