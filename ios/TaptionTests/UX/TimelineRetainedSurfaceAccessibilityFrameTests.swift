import Combine
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// 661 device XCUI: the retime diamond handle EXISTED in the query tree with a
/// normal 52x52 size but reported frame x = -5481.5 on a 1366pt-wide app frame
/// (trim handle: frame missing), even after the harness aligned the viewport.
/// The timeline handles live inside the retained translation host
/// (`TimelineRetainedContentHostingController`): SwiftUI lays them out at
/// resident-window coordinates and the host view is translated to the viewport
/// via a UIView/CALayer affine transform. These tests pin the accessibility
/// contract of that presentation: after a settle AND after a live CALayer
/// tick, an accessibility element hosted under the retained translation must
/// report its accessibilityFrame at the on-screen (viewport-transformed)
/// position — `contentX + appliedContentOffsetX` — not at a content/resident
/// coordinate.
///
/// Probe fidelity note: the probes are UIKit-backed elements because SwiftUI
/// materializes its accessibility bridge nodes only under an attached
/// accessibility client (VoiceOver / XCUI) — in a plain unit-test process the
/// hosted `_UIHostingView.accessibilityElements` stays empty (verified
/// empirically on the 661 sim). The UIKit probe exercises the same screen
/// conversion the accessibility server applies to view-backed elements, so
/// this suite proves the retained host's settled UIView transform AND the
/// live CALayer transform both reach accessibility geometry. The SwiftUI
/// bridge's own frame computation for the diamond/trim handles can only be
/// exercised by the device XCUI rerun.
@MainActor
@Suite(.serialized)
struct TimelineRetainedSurfaceAccessibilityFrameTests {
    private static let contentWidth: CGFloat = 4_000
    private static let viewportWidth: CGFloat = 400
    private static let totalFrames = 400
    private static let fps: Double = 30
    /// points per second for the fixed-center clock:
    /// contentWidth / (totalFrames / fps).
    private static var pointsPerSecond: Double {
        Double(contentWidth) / (Double(totalFrames) / fps)
    }

    private static func expectedOffset(atTime time: Double) -> CGFloat {
        FixedCenterPlayheadScrollPolicy.contentOffsetX(
            time: time,
            pointsPerSecond: pointsPerSecond,
            viewportWidth: viewportWidth
        )
    }

    @Test(.tags(.timingSensitive)) func retainedSurfaceReportsAccessibilityFramesAtViewportPositions() async throws {
        let clock = TimelineRenderClock()
        clock.updateSnapshot(
            TimelineSnapshot(
                documentVersion: 1,
                totalFrames: Self.totalFrames,
                fps: Self.fps,
                segments: [],
                clips: []
            )
        )
        // Seed the clock exactly like a mounted timeline: paused at t=2s.
        // Fixed-center: offset = viewport/2 - t * pps = 200 - 600 = -400.
        let timeA = 2.0
        let offsetA = Self.expectedOffset(atTime: timeA)
        clock.updateViewport(
            contentOffsetX: offsetA,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth,
            fallbackTime: timeA,
            isPlaying: false
        )

        let model = RetainedSurfaceProbeModel(contentOffsetX: offsetA)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let hosting = UIHostingController(
            rootView: RetainedSurfaceProbeHarnessView(
                model: model,
                clock: clock,
                contentWidth: Self.contentWidth,
                viewportWidth: Self.viewportWidth,
                totalFrames: Self.totalFrames
            )
        )
        hosting.view.backgroundColor = .clear
        if let scene = UIApplication.shared.connectedScenes
            .first(where: { $0 is UIWindowScene }) as? UIWindowScene {
            window.windowScene = scene
        }
        window.rootViewController = hosting
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // Probe A sits at contentX 500: visible at offset A (screen x 100).
        let probeA = try #require(
            await waitForAccessibilityNode(
                identifier: "probe.timeline_retained_ax.a",
                under: window,
                where: { node in
                    abs(accessibilityScreenFrame(of: node).minX - (500 + offsetA)) <= 1.5
                }
            ),
            "settled mount: probe A never reported minX at contentX 500 + offset \(offsetA)"
        )
        let probeAFrame = accessibilityScreenFrame(of: probeA)
        #expect(abs(probeAFrame.minX - (500 + offsetA)) <= 1.5)
        #expect(probeAFrame.width > 1)

        // Settled re-materialization (the harness "viewport alignment" shape):
        // new resting offset + changed materialization identity refresh the
        // resident page and settle the UIView transform. Probe B (contentX
        // 1900) becomes the visible one: expected screen x = 1900 - 1600 = 300.
        let timeB = 6.0
        let offsetB = Self.expectedOffset(atTime: timeB)
        clock.updateViewport(
            contentOffsetX: offsetB,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth,
            fallbackTime: timeB,
            isPlaying: false
        )
        model.apply(contentOffsetX: offsetB)
        let probeB = try #require(
            await waitForAccessibilityNode(
                identifier: "probe.timeline_retained_ax.b",
                under: window,
                where: { node in
                    abs(accessibilityScreenFrame(of: node).minX - (1_900 + offsetB)) <= 1.5
                }
            ),
            "settled re-materialization: probe B never reported minX at contentX 1900 + offset \(offsetB)"
        )
        #expect(accessibilityScreenFrame(of: probeB).width > 1)

        // Live CALayer route (drag/playback tick, no re-materialization): the
        // clock tick translates only the backing layer. AX must still report
        // the on-screen position: probe B expected at 1900 - 1800 = 100.
        let timeC = 20.0 / 3.0
        let offsetC = Self.expectedOffset(atTime: timeC)
        clock.updateViewport(
            contentOffsetX: offsetC,
            contentWidth: Self.contentWidth,
            viewportWidth: Self.viewportWidth,
            fallbackTime: timeC,
            isPlaying: false
        )
        let probeBLive = try #require(
            await waitForAccessibilityNode(
                identifier: "probe.timeline_retained_ax.b",
                under: window,
                where: { node in
                    abs(accessibilityScreenFrame(of: node).minX - (1_900 + offsetC)) <= 1.5
                }
            ),
            "live CALayer tick: probe B never reported minX at contentX 1900 + offset \(offsetC)"
        )
        #expect(accessibilityScreenFrame(of: probeBLive).width > 1)
    }
}

// MARK: - Harness

@MainActor
private final class RetainedSurfaceProbeModel: ObservableObject {
    @Published private(set) var contentOffsetX: CGFloat
    @Published private(set) var generation = 1

    init(contentOffsetX: CGFloat) {
        self.contentOffsetX = contentOffsetX
    }

    func apply(contentOffsetX: CGFloat) {
        self.contentOffsetX = contentOffsetX
        generation += 1
    }
}

private struct RetainedSurfaceProbeHarnessView: View {
    @ObservedObject var model: RetainedSurfaceProbeModel
    let clock: TimelineRenderClock
    let contentWidth: CGFloat
    let viewportWidth: CGFloat
    let totalFrames: Int

    var body: some View {
        let residentViewportCount =
            AdaptiveRetainedPageCapacityPolicy.minimumResidentViewportCount
        let direction = SubtitleSegmentMaterializationDirection.stationary
        let retainedPageResolution = TimelineRetainedContentLayerResolution(
            window: TimelineRetainedContentLayerGeometry.residentWindow(
                contentOffsetX: model.contentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                residentViewportCount: residentViewportCount,
                direction: direction
            ),
            totalFrames: max(1, totalFrames),
            residentViewportCount: residentViewportCount,
            refillDirection: direction,
            refillTrackerOwnerID: "timeline-retained-ax-probe"
        )
        TimelineContentTranslationView(
            renderClock: clock,
            restingContentOffsetX: model.contentOffsetX,
            isLiveTranslationActive: false,
            contentWidth: contentWidth,
            viewportWidth: viewportWidth,
            // A retained-lane role so the GPU-resident hosting path — the one
            // the shipping subtitle page (diamond/arrow handles) uses — is
            // exercised, not the plain SwiftUI offset fallback.
            surfaceRole: "subtitle_frame_track",
            materializationIdentity: TimelineLiveSurfaceMaterializationIdentity(
                materializationFrame: model.generation,
                committedFrame: model.generation,
                totalFrames: totalFrames,
                ownerIdentity: "timeline-retained-ax-probe",
                contentInvalidationID: "generation-\(model.generation)",
                activeSubtitleText: "",
                documentVersion: UInt64(model.generation)
            ),
            retainedPageResolution: retainedPageResolution
        ) {
            ZStack(alignment: .topLeading) {
                Color.clear
                probe(id: "probe.timeline_retained_ax.a", contentX: 500)
                probe(id: "probe.timeline_retained_ax.b", contentX: 1_900)
            }
            .frame(width: contentWidth, height: 60, alignment: .topLeading)
        }
        .frame(width: viewportWidth, height: 60, alignment: .topLeading)
    }

    private func probe(id: String, contentX: CGFloat) -> some View {
        AccessibilityProbeView(identifier: id)
            .frame(width: 44, height: 44)
            .position(x: contentX + 22, y: 30)
    }
}

/// UIKit-backed probe. `UIView.accessibilityFrame` resolves to the view's
/// screen-space frame at query time via UIKit geometry conversion — the same
/// mechanism the accessibility server uses for view-backed elements — and is
/// available without an attached accessibility client, unlike the SwiftUI
/// bridge elements, which materialize only under VoiceOver/XCUI.
private struct AccessibilityProbeView: UIViewRepresentable {
    let identifier: String

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .red
        view.isAccessibilityElement = true
        view.accessibilityLabel = "Timeline AX probe"
        view.accessibilityIdentifier = identifier
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        uiView.accessibilityIdentifier = identifier
    }
}

// MARK: - Accessibility lookup

/// Finds an accessibility node by identifier under `root`, traversing both the
/// modern `accessibilityElements` arrays and the legacy indexed container
/// protocol, falling back to the view hierarchy. SwiftUI bridge elements are
/// plain NSObjects, so the identifier is read via the Objective-C selector.
@MainActor
private func accessibilityNode(
    identifier: String,
    under node: NSObject,
    depth: Int = 0
) -> NSObject? {
    guard depth < 60 else { return nil }
    if let view = node as? UIView, view.isHidden { return nil }
    if accessibilityIdentifierString(of: node) == identifier {
        return node
    }
    if let elements = node.accessibilityElements, !elements.isEmpty {
        for element in elements {
            if let object = element as? NSObject,
               let found = accessibilityNode(
                   identifier: identifier,
                   under: object,
                   depth: depth + 1
               ) {
                return found
            }
        }
    } else {
        let count = node.accessibilityElementCount()
        if count > 0, count != NSNotFound {
            for index in 0..<count {
                if let object = node.accessibilityElement(at: index) as? NSObject,
                   let found = accessibilityNode(
                       identifier: identifier,
                       under: object,
                       depth: depth + 1
                   ) {
                    return found
                }
            }
        }
    }
    if let view = node as? UIView {
        for subview in view.subviews {
            if let found = accessibilityNode(
                identifier: identifier,
                under: subview,
                depth: depth + 1
            ) {
                return found
            }
        }
    }
    return nil
}

/// The screen-space frame the accessibility server reports for a view-backed
/// element: the view's bounds converted through the full ancestor chain
/// (including every UIView/CALayer model transform) to screen coordinates.
/// `accessibilityFrame` itself cannot be read in a bare test process — the AX
/// category implementations that synthesize it from view geometry live in
/// bundles injected only when an accessibility client attaches (verified: it
/// stays .zero here even after `_AXSSetAutomationEnabled`). The conversion
/// below is the identical computation, so these assertions pin exactly the
/// geometry XCUI receives for a view-backed element.
@MainActor
private func accessibilityScreenFrame(of node: NSObject) -> CGRect {
    if let view = node as? UIView {
        return view.convert(view.bounds, to: nil)
    }
    return node.accessibilityFrame
}

@MainActor
private func accessibilityIdentifierString(of node: NSObject) -> String? {
    if let view = node as? UIView {
        return view.accessibilityIdentifier
    }
    let selector = NSSelectorFromString("accessibilityIdentifier")
    guard node.responds(to: selector) else { return nil }
    return node.perform(selector)?.takeUnretainedValue() as? String
}

/// SwiftUI mounts the representable and builds its accessibility bridge
/// asynchronously; poll (bounded) on the main actor, yielding so SwiftUI and
/// dispatch work can run between probes. An optional `where` predicate waits
/// until the node also reports the expected geometry, so callers can await an
/// in-flight settle instead of asserting against a mid-update frame.
@MainActor
private func waitForAccessibilityNode(
    identifier: String,
    under root: NSObject,
    where predicate: ((NSObject) -> Bool)? = nil,
    timeout: TimeInterval = 5
) async -> NSObject? {
    let deadline = Date().addingTimeInterval(timeout)
    var lastMatch: NSObject?
    while Date() < deadline {
        if let node = accessibilityNode(identifier: identifier, under: root) {
            lastMatch = node
            if predicate?(node) ?? true {
                return node
            }
        }
        (root as? UIView)?.layoutIfNeeded()
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return lastMatch
}
