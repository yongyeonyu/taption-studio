import CoreGraphics
import SwiftUI
import Testing
import UIKit
@testable import Taption

@Suite("Timeline viewport global multi-touch ownership")
struct TimelineViewportMultitouchLayerTests {
    @Test func globalOwnerReservesTwoFingerInputForPinch() {
        #expect(TimelineViewportNavigationRecognizerPolicy.minimumPanTouches == 1)
        #expect(TimelineViewportNavigationRecognizerPolicy.maximumPanTouches == 1)
    }

    @Test func navigationRejectsVerticalDominantPan() {
        #expect(TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
            velocity: CGPoint(x: 400, y: 30)
        ))
        #expect(!TimelineViewportNavigationRecognizerPolicy.allowsHorizontalPan(
            velocity: CGPoint(x: 30, y: 400)
        ))
    }

    @Test func rawTouchScrubYieldsAsSoonAsSecondTouchArrives() {
        #expect(!TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
            trackedTouchCount: 0,
            incomingTouchCount: 1
        ))
        #expect(TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
            trackedTouchCount: 0,
            incomingTouchCount: 2
        ))
        #expect(TimelineViewportDirectTouchOwnershipPolicy.becomesMultitouch(
            trackedTouchCount: 1,
            incomingTouchCount: 1
        ))
    }

    /// Hosts the real modifier, starts a pinch through its UIKit owner and
    /// takes the view out of the window while the pinch is still live.
    @MainActor
    @Test func removingTheOwnerMidPinchCancelsThePinch() async throws {
        let model = PinchHarnessModel()
        let scene = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        )
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
        window.rootViewController = UIHostingController(rootView: PinchHarness(model: model))
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()

        var host: TimelineViewportMultitouchLayer.HostView?
        for _ in 0..<200 where host?.coordinator?.window == nil {
            try await Task.sleep(for: .milliseconds(10))
            host = Self.firstHost(in: window)
        }
        let owner = try #require(host)
        let coordinator = try #require(owner.coordinator)
        try #require(coordinator.window === window)

        coordinator.forwardPinch(.began, scale: 1)
        #expect(TimelinePinchSurfaceCoordinator.shared.isAcceptingPinchInput)
        #expect(model.zoom.isPinchInteractionActive)

        owner.removeFromSuperview()

        #expect(!TimelinePinchSurfaceCoordinator.shared.isAcceptingPinchInput)
        #expect(!model.zoom.isPinchInteractionActive)
        #expect(coordinator.pinch == nil)
    }

    @MainActor
    private static func firstHost(
        in view: UIView
    ) -> TimelineViewportMultitouchLayer.HostView? {
        if let host = view as? TimelineViewportMultitouchLayer.HostView { return host }
        for subview in view.subviews {
            if let host = firstHost(in: subview) { return host }
        }
        return nil
    }
}

@MainActor
private final class PinchHarnessModel {
    var zoom = TimelineZoomState()
    var viewport = TimelineViewportState()
}

private struct PinchHarness: View {
    let model: PinchHarnessModel

    var body: some View {
        Color.clear.timelineViewportGestures(
            zoomState: Binding(get: { model.zoom }, set: { model.zoom = $0 }),
            viewportState: Binding(get: { model.viewport }, set: { model.viewport = $0 }),
            viewportWidth: 400,
            contentWidth: 800,
            playheadContentX: 0,
            totalFrames: 300,
            surfaceRole: "pinch_removal_test",
            onUserNavigationStarted: {}
        )
    }
}
