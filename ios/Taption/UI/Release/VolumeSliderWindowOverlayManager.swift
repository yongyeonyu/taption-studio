import UIKit

/// Manages a transparent UIView added directly to the key UIWindow to receive
/// pan gestures for the volume slider, bypassing SwiftUI's _UIHostingView gesture routing.
final class VolumeSliderWindowOverlayManager: NSObject {
    static let shared = VolumeSliderWindowOverlayManager()

    private var overlayView: UIView?
    private(set) var isInstalled = false

    private var trackHeight: CGFloat = 90
    private var trackVerticalPadding: CGFloat = 6
    private(set) var currentVolume: Float = 1.0
    private var overlayFrame: CGRect = .zero

    var onDragBegan: (() -> Void)?
    var onVolumeChanged: ((Float) -> Void)?
    var onDragEnded: ((Float) -> Void)?

    private override init() {}

    func install(
        frame: CGRect,
        trackHeight: CGFloat,
        verticalPadding: CGFloat,
        currentVolume: Float
    ) {
        self.trackHeight = trackHeight
        self.trackVerticalPadding = verticalPadding
        self.currentVolume = currentVolume
        self.overlayFrame = frame

        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first?.windows.first(where: { $0.isKeyWindow }) else {
            AutomationLogger.shared.log(
                "video_panel_volume_slider_window_overlay_no_window", fields: [:])
            return
        }

        if let existing = overlayView {
            existing.frame = frame
            AutomationLogger.shared.log(
                "video_panel_volume_slider_window_overlay_updated",
                fields: [
                    "frame_x": .double(Double(frame.origin.x)),
                    "frame_y": .double(Double(frame.origin.y)),
                    "frame_w": .double(Double(frame.width)),
                    "frame_h": .double(Double(frame.height))
                ]
            )
            return
        }

        let view = UIView(frame: frame)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = true
        view.accessibilityIdentifier = "VolumeSliderWindowOverlay"

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.cancelsTouchesInView = false
        pan.delaysTouchesBegan = false
        pan.delegate = self
        view.addGestureRecognizer(pan)

        window.addSubview(view)
        self.overlayView = view
        self.isInstalled = true

        AutomationLogger.shared.log(
            "video_panel_volume_slider_window_overlay_installed",
            fields: [
                "frame_x": .double(Double(frame.origin.x)),
                "frame_y": .double(Double(frame.origin.y)),
                "frame_w": .double(Double(frame.width)),
                "frame_h": .double(Double(frame.height))
            ]
        )
    }

    func setVolume(_ volume: Float) {
        currentVolume = volume
    }

    func uninstall() {
        overlayView?.removeFromSuperview()
        overlayView = nil
        isInstalled = false
        onDragBegan = nil
        onVolumeChanged = nil
        onDragEnded = nil
        AutomationLogger.shared.log(
            "video_panel_volume_slider_window_overlay_uninstalled", fields: [:])
    }

    @objc private func handlePan(_ gr: UIPanGestureRecognizer) {
        let loc = gr.location(in: overlayView)
        let h = overlayFrame.height

        switch gr.state {
        case .began:
            AutomationLogger.shared.log(
                "video_panel_volume_slider_uikit_pan_began",
                fields: [
                    "start_y": .double(Double(loc.y)),
                    "start_volume": .double(Double(currentVolume)),
                    "source": .string("window_overlay")
                ]
            )
            onDragBegan?()
            let newVol = h > 0 ? Float(min(max(1.0 - loc.y / h, 0), 1)) : currentVolume
            currentVolume = newVol
            onVolumeChanged?(newVol)

        case .changed:
            let newVol = h > 0 ? Float(min(max(1.0 - loc.y / h, 0), 1)) : currentVolume
            currentVolume = newVol
            onVolumeChanged?(newVol)

        case .ended, .cancelled:
            let newVol = h > 0 ? Float(min(max(1.0 - loc.y / h, 0), 1)) : currentVolume
            AutomationLogger.shared.log(
                "video_panel_volume_slider_uikit_pan_ended",
                fields: [
                    "end_y": .double(Double(loc.y)),
                    "volume": .double(Double(newVol)),
                    "source": .string("window_overlay")
                ]
            )
            currentVolume = newVol
            onDragEnded?(newVol)

        default: break
        }
    }
}

extension VolumeSliderWindowOverlayManager: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { true }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { false }

    /// The overlay is a window subview with no SwiftUI hit-testing above it, so a
    /// palm resting over it drives volume: iOS reports a palm as `.direct`, the same
    /// as a finger, and there is no palm touch type to test for. While the Pencil is
    /// live only Pencil touches may move this slider. Per-touch rather than
    /// `allowedTouchTypes`, which nothing would update when the policy arms
    /// mid-session. Dormant, `shouldIgnore` is false and every touch passes as before.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldReceive touch: UITouch
    ) -> Bool {
        {
                // Owner (07-18): navigation surface — never palm-gated;
                // noting keeps the editing-canvas window fresh.
                PencilInputPolicy.noteTouches([touch])
                return true
            }()
    }
}
