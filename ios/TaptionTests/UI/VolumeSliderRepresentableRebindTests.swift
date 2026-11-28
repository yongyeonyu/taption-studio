import Combine
import SwiftUI
import Testing
import UIKit
@testable import Taption

/// REVIEW1128 #24: the track view's callbacks capture the slider's player and
/// keyboard-preserving flag, so a SwiftUI update must replace them (and the
/// track metrics) while the same UIKit view stays mounted.
@MainActor
struct VolumeSliderRepresentableRebindTests {
    private final class Model: ObservableObject {
        @Published var owner = "first"
        @Published var trackHeight: CGFloat = 180
        var calls: [String] = []
    }

    private struct Host: View {
        @ObservedObject var model: Model

        var body: some View {
            let owner = model.owner
            VolumeSliderTrackRepresentable(
                volume: .constant(0.5),
                trackHeight: model.trackHeight,
                verticalPadding: 6,
                onDragBegan: { model.calls.append("began:\(owner)") },
                onDragEnded: { _ in model.calls.append("ended:\(owner)") }
            )
            .frame(width: 20, height: 200)
        }
    }

    private static func trackView(in view: UIView) -> VolumeSliderTrackUIView? {
        if let track = view as? VolumeSliderTrackUIView { return track }
        return view.subviews.lazy.compactMap { trackView(in: $0) }.first
    }

    @Test func updateRebindsCallbacksAndMetricsOnTheMountedTrackView() async throws {
        let model = Model()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        let controller = UIHostingController(rootView: Host(model: model))
        window.rootViewController = controller
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        controller.view.layoutIfNeeded()
        var mounted = Self.trackView(in: controller.view)
        for _ in 0..<100 where mounted == nil {
            try await Task.sleep(for: .milliseconds(10))
            mounted = Self.trackView(in: controller.view)
        }
        let track = try #require(mounted)

        model.owner = "second"
        model.trackHeight = 120
        for _ in 0..<100 where track.trackHeight != 120 {
            controller.view.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(Self.trackView(in: controller.view) === track)
        #expect(track.trackHeight == 120)
        track.onDragBegan?()
        track.onDragEnded?(0.25)
        #expect(model.calls == ["began:second", "ended:second"])
    }
}
