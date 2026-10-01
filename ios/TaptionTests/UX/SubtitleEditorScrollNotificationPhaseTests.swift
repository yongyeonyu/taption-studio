import Foundation
import SwiftUI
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

    // MARK: - Fail-closed attribution (664/665 read PASS off a hardcoded `ok`)

    /// The verdict rule itself: `in_view_update: false` is only a measurement
    /// when the probe entered at least one named phase in that window.
    @Test func PolicyReportsUnprovenWhenTheWindowHadNoPhaseCoverage() {
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWriteAttributionStatus(
                    isInViewUpdate: false,
                    phaseEntryCountInWindow: 0
                ) == .unprovenNoPhaseCoverage
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWriteAttributionStatus(
                    isInViewUpdate: false,
                    phaseEntryCountInWindow: 1
                ) == .ok
        )
        // A write seen inside a phase proves itself regardless of the counter.
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWriteAttributionStatus(
                    isInViewUpdate: true,
                    phaseEntryCountInWindow: 0
                ) == .ok
        )
        #expect(
            SubtitleEditorScrollWriteAttributionStatus
                .unprovenNoPhaseCoverage.rawValue == "unproven_no_phase_coverage"
        )
    }

    /// The window summary may not launder an unproven write: coverage that
    /// arrived after every write of that writer proves nothing about it.
    @Test func PolicySummaryStaysUnprovenWhenCoverageArrivedAfterEveryWrite() {
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWindowSummaryStatus(
                    anyWriteInViewUpdate: false,
                    writesWithoutPhaseCoverage: 1,
                    phaseEntryCountInWindow: 9
                ) == .unprovenNoPhaseCoverage
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWindowSummaryStatus(
                    anyWriteInViewUpdate: false,
                    writesWithoutPhaseCoverage: 0,
                    phaseEntryCountInWindow: 0
                ) == .unprovenNoPhaseCoverage
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWindowSummaryStatus(
                    anyWriteInViewUpdate: false,
                    writesWithoutPhaseCoverage: 0,
                    phaseEntryCountInWindow: 1
                ) == .ok
        )
        // A write actually seen inside a phase is evidence by itself.
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy
                .handoffWindowSummaryStatus(
                    anyWriteInViewUpdate: true,
                    writesWithoutPhaseCoverage: 3,
                    phaseEntryCountInWindow: 0
                ) == .ok
        )
    }

    /// The `ResolverView` hierarchy-install entry points must be nameable, and
    /// every named phase must own a distinct coverage bit.
    @Test func PolicyNamesResolverHierarchyInstallPhases() {
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(
                .scrollResolverDidMoveToSuperview
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhasePolicy.isViewUpdatePhase(
                .scrollResolverDidMoveToWindow
            )
        )
        #expect(SubtitleEditorScrollNotificationPhase.none.probeCoverageBit == 0)
        let named: [SubtitleEditorScrollNotificationPhase] = [
            .scrollResolverUpdateUIView,
            .scrollResolverLayoutSubviews,
            .scrollResolverDidMoveToSuperview,
            .scrollResolverDidMoveToWindow,
            .scrubTranscriptUpdateUIView
        ]
        let bits = named.map(\.probeCoverageBit)
        #expect(bits.allSatisfy { $0 != 0 })
        #expect(Set(bits).count == named.count)
    }

    /// 664's exact shape: a scrub commit armed the window, a writer wrote, and
    /// no view-update phase was ever entered. The emitted row must say the
    /// verdict is unproven instead of `ok`.
    @MainActor
    @Test func HandoffWriteWithoutPhaseCoverageIsReportedUnproven() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 664
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "scroll_driver_notification",
                value: 42
            )
        )
        let row = SubtitleEditorScrollNotificationPhaseProbe
            .lastHandoffAttributionRow
        #expect(row?["row_kind"] == .string("first_write"))
        #expect(row?["writer"] == .string("scroll_driver_notification"))
        #expect(row?["in_view_update"] == .bool(false))
        #expect(row?["phase_entry_count_in_window"] == .int(0))
        #expect(row?["status"] == .string("unproven_no_phase_coverage"))
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe
                .handoffWindowPhaseEntryCount == 0
        )
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }

    /// With real coverage in the window, `in_view_update: false` becomes a
    /// measurement and the row may say `ok`.
    @MainActor
    @Test func HandoffWriteWithPhaseCoverageIsReportedOk() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 700
        )
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrollResolverLayoutSubviews
        ) {}
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe
                .handoffWindowPhaseEntryCount == 1
        )
        #expect(SubtitleEditorScrollNotificationPhaseProbe.phaseEntryCount == 1)
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "scroll_offset_preference",
                value: 7
            )
        )
        let row = SubtitleEditorScrollNotificationPhaseProbe
            .lastHandoffAttributionRow
        #expect(row?["in_view_update"] == .bool(false))
        #expect(row?["phase_entry_count_in_window"] == .int(1))
        #expect(row?["status"] == .string("ok"))
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }

    /// Fail-open 3: the first write landed outside the update and the second
    /// inside, so the "first write only" rule threw the violating one away. The
    /// window summary must carry both the suppressed count and the late
    /// in-update write.
    @MainActor
    @Test func HandoffSummaryCarriesSuppressedWritesAndLateInViewUpdateWrite() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 12
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "center_follow_command",
                value: 1
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe
                .lastHandoffAttributionRow?["status"]
                == .string("unproven_no_phase_coverage")
        )
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrollResolverDidMoveToWindow
        ) {
            // Suppressed by the one-row-per-writer rule, counted all the same.
            #expect(
                !SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                    writer: "center_follow_command",
                    value: 2
                )
            )
        }
        #expect(
            !SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
                writer: "center_follow_command",
                value: 3
            )
        )

        SubtitleEditorScrollNotificationPhaseProbe
            .closeHandoffAttributionWindowForTesting()

        let summary = SubtitleEditorScrollNotificationPhaseProbe
            .lastHandoffAttributionRow
        #expect(summary?["row_kind"] == .string("window_summary"))
        #expect(summary?["writer"] == .string("center_follow_command"))
        #expect(summary?["write_count"] == .int(3))
        #expect(summary?["suppressed_write_count"] == .int(2))
        #expect(summary?["in_view_update"] == .bool(true))
        #expect(summary?["in_view_update_write_count"] == .int(1))
        #expect(
            summary?["view_update_phase"]
                == .string("scroll_resolver_did_move_to_window")
        )
        #expect(summary?["status"] == .string("ok"))
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }

    /// End-to-end fail-closed: 664's shape (writes with no phase coverage at
    /// all) stays unproven in BOTH rows, even after a phase is entered later in
    /// the same window.
    @MainActor
    @Test func HandoffRowsStayUnprovenWhenEveryWriteRanWithoutCoverage() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 664
        )
        SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
            writer: "scroll_movement_settled",
            value: 1
        )
        SubtitleEditorScrollNotificationPhaseProbe.noteEditorStateWrite(
            writer: "scroll_movement_settled",
            value: 0
        )
        // Coverage arrives only after both writes.
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrollResolverUpdateUIView
        ) {}
        SubtitleEditorScrollNotificationPhaseProbe
            .closeHandoffAttributionWindowForTesting()

        let summary = SubtitleEditorScrollNotificationPhaseProbe
            .lastHandoffAttributionRow
        #expect(summary?["row_kind"] == .string("window_summary"))
        #expect(summary?["write_count"] == .int(2))
        #expect(summary?["suppressed_write_count"] == .int(1))
        #expect(summary?["writes_without_phase_coverage"] == .int(2))
        #expect(summary?["phase_entry_count_in_window"] == .int(1))
        #expect(summary?["in_view_update"] == .bool(false))
        #expect(summary?["status"] == .string("unproven_no_phase_coverage"))
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }

    /// Coverage is per window: a new handoff may not inherit the previous
    /// window's phase entries.
    @MainActor
    @Test func HandoffWindowPhaseCoverageResetsPerHandoff() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 1
        )
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrubTranscriptUpdateUIView
        ) {}
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe
                .handoffWindowPhaseEntryCount == 1
        )
        SubtitleEditorScrollNotificationPhaseProbe.armHandoffAttributionWindow(
            targetSubtitleID: UUID(),
            projectFrame: 2
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe
                .handoffWindowPhaseEntryCount == 0
        )
        #expect(SubtitleEditorScrollNotificationPhaseProbe.phaseEntryCount == 1)
        // Entries outside any window still count as process-level coverage.
        SubtitleEditorScrollNotificationPhaseProbe.withPhase(
            .scrollResolverUpdateUIView
        ) {}
        #expect(SubtitleEditorScrollNotificationPhaseProbe.phaseEntryCount == 2)
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }

    @MainActor
    @Test func ResolverNeverBindsTheQueueWhileItsOwnListIsMounting() {
        let driver = SubtitleEditorScrollDriver()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 800, height: 700))
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        let root = controller.view!
        let queue = UIScrollView(frame: CGRect(x: 400, y: 350, width: 320, height: 300))
        queue.contentInsetAdjustmentBehavior = .never
        queue.contentSize = CGSize(width: 320, height: 1800)
        root.addSubview(queue)
        let listScope = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        root.addSubview(listScope)
        let resolver = SubtitleEditorScrollViewResolver.ResolverView(frame: listScope.bounds)
        resolver.onResolveScrollView = { driver.attach(scrollView: $0) }
        listScope.addSubview(resolver)
        resolver.resolveIfNeeded()
        #expect(driver.scrollView == nil)

        let subtitles = UIScrollView(frame: listScope.bounds)
        subtitles.contentInsetAdjustmentBehavior = .never
        subtitles.contentSize = CGSize(width: 320, height: 1800)
        listScope.insertSubview(subtitles, at: 0)
        subtitles.addSubview(resolver)
        resolver.resolveIfNeeded()
        #expect(driver.scrollView === subtitles)
        queue.contentOffset.y = 180
        #expect(subtitles.contentOffset.y == 0)
        #expect(driver.currentContentOffsetY == 0)
        subtitles.contentOffset.y = 240
        #expect(driver.currentContentOffsetY == 240)
        #expect(queue.contentOffset.y == 180)
        window.isHidden = true
    }

    /// Installing the representable must enter the probe's hierarchy-install
    /// phases and resolve the hosted list from its content ancestry. The
    /// phase stack must still unwind empty.
    @MainActor
    @Test func ResolverHierarchyInstallEntersProbePhasesAndStillResolves() {
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
        let driver = SubtitleEditorScrollDriver()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 480, height: 640))
        window.rootViewController = UIHostingController(
            rootView: ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<40, id: \.self) { index in
                        Text("row \(index)").frame(height: 40)
                    }
                }
                .background(
                    SubtitleEditorScrollViewResolver(
                        scrollDriver: driver,
                        onScrollOffsetChanged: { _ in },
                        onScrollMovementSettledChanged: { _ in }
                    )
                )
            }
            .frame(width: 480, height: 640)
        )
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        window.layoutIfNeeded()

        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.hasEnteredPhase(
                .scrollResolverDidMoveToSuperview
            )
        )
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.hasEnteredPhase(
                .scrollResolverDidMoveToWindow
            )
        )
        #expect(SubtitleEditorScrollNotificationPhaseProbe.phaseEntryCount > 0)
        #expect(driver.currentContentOffsetY != nil)
        #expect(
            SubtitleEditorScrollNotificationPhaseProbe.currentPhase == .none
        )
        window.isHidden = true
        SubtitleEditorScrollNotificationPhaseProbe.resetForTesting()
    }
}
