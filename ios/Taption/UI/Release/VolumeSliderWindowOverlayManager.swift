import UIKit

/// Gesture-exclusivity contract for every recognizer that drives the volume
/// slider (the window overlay's pan and the track view's window pan/tap).
///
/// Owner 668: "볼륨 위젯을 움직이는데 자막에디터 스크롤이 따라 움직이네? 이건
/// 별개라서 움직이면 안된다." The old configuration was the exact opposite of
/// that contract: `cancelsTouchesInView = false` kept delivering the drag's raw
/// touches to whatever surface sat under the finger, and a blanket
/// `shouldRecognizeSimultaneouslyWith == true` let every competing recognizer
/// (timeline scrub surfaces, the ㄴ layout handle's window pan, scroll views)
/// recognize the same finger in parallel. Any surface that leaked a scrub out
/// of that finger then center-followed the subtitle editor — the "따라
/// 움직인다" the owner saw. A volume gesture begins only when the touch starts
/// inside the slider (`gestureRecognizerShouldBegin` gates it), so once it does
/// begin it may — and must — own the touch exclusively.
nonisolated enum VolumeSliderGestureExclusivityPolicy {
    /// Once a volume gesture recognizes, the hit-test view chain under the
    /// finger receives `touchesCancelled` instead of a parallel drag.
    static let cancelsTouchesInView = true

    /// A volume gesture may recognize simultaneously only with the slider's
    /// own sibling recognizers (pan + tap observe the same window touches);
    /// every foreign recognizer is excluded for the duration of the gesture.
    static func allowsSimultaneousRecognition(
        isOtherRecognizerOwnedByVolumeSlider: Bool
    ) -> Bool {
        isOtherRecognizerOwnedByVolumeSlider
    }
}

/// Manages a transparent UIView added directly to the key UIWindow to receive
/// pan gestures for the volume slider, bypassing SwiftUI's _UIHostingView gesture routing.
final class VolumeSliderWindowOverlayManager: NSObject {
    static let shared = VolumeSliderWindowOverlayManager()

    private var overlayView: UIView?
    private(set) var isInstalled = false

    /// Identity of the slider view instance that currently owns the overlay.
    ///
    /// Owner 668 root cause: the overlay is a singleton but TWO
    /// `VerticalVolumeSlider` instances briefly coexist on every layout-mode
    /// transition (normal ↔ keyboard edit). The device log shows the incoming
    /// instance install the overlay and the outgoing instance's `onDisappear`
    /// tear it down 24–128 ms later (`..._installed` immediately followed by
    /// `..._uninstalled`), leaving the live slider with no overlay and with
    /// every callback nilled for the rest of the mode. Uninstall therefore
    /// requires the CURRENT owner's token; a stale instance's teardown is
    /// logged and ignored.
    private(set) var ownerToken: UUID?

    private var trackHeight: CGFloat = 90
    private var trackVerticalPadding: CGFloat = 6
    private(set) var currentVolume: Float = 1.0
    private var overlayFrame: CGRect = .zero

    var onDragBegan: (() -> Void)?
    var onVolumeChanged: ((Float) -> Void)?
    var onDragEnded: ((Float) -> Void)?

    private override init() {}

    /// - Parameters:
    ///   - owner: identity token of the installing slider instance.
    ///   - claimsOwnership: `true` for a slider's `onAppear` (a new instance
    ///     explicitly takes the overlay over); `false` for layout-change
    ///     refreshes, which may update the current owner's frame or claim a
    ///     vacant overlay but must never steal ownership from a live one —
    ///     during a mode transition the outgoing instance's geometry can still
    ///     move after the incoming instance has installed.
    func install(
        frame: CGRect,
        trackHeight: CGFloat,
        verticalPadding: CGFloat,
        currentVolume: Float,
        owner: UUID,
        claimsOwnership: Bool = true,
        window windowOverride: UIWindow? = nil
    ) {
        if let currentOwner = ownerToken, currentOwner != owner, !claimsOwnership {
            AutomationLogger.shared.log(
                "video_panel_volume_slider_window_overlay_install_ignored",
                fields: [
                    "reason": .string("non_claiming_foreign_owner"),
                    "is_installed": .bool(isInstalled)
                ]
            )
            return
        }
        self.trackHeight = trackHeight
        self.trackVerticalPadding = verticalPadding
        self.currentVolume = currentVolume
        self.overlayFrame = frame

        guard let window = windowOverride ?? UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first?.windows.first(where: { $0.isKeyWindow }) else {
            AutomationLogger.shared.log(
                "video_panel_volume_slider_window_overlay_no_window", fields: [:])
            return
        }

        let previousOwner = ownerToken
        ownerToken = owner

        if let existing = overlayView {
            existing.frame = frame
            AutomationLogger.shared.log(
                "video_panel_volume_slider_window_overlay_updated",
                fields: [
                    "frame_x": .double(Double(frame.origin.x)),
                    "frame_y": .double(Double(frame.origin.y)),
                    "frame_w": .double(Double(frame.width)),
                    "frame_h": .double(Double(frame.height)),
                    "owner_transferred": .bool(previousOwner != nil && previousOwner != owner)
                ]
            )
            return
        }

        let view = UIView(frame: frame)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = true
        view.accessibilityIdentifier = "VolumeSliderWindowOverlay"

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.cancelsTouchesInView =
            VolumeSliderGestureExclusivityPolicy.cancelsTouchesInView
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

    func uninstall(owner: UUID) {
        guard owner == ownerToken else {
            // A slider instance that no longer owns the overlay (its
            // replacement already installed with its own token) must not tear
            // the live overlay down nor nil the live callbacks.
            AutomationLogger.shared.log(
                "video_panel_volume_slider_window_overlay_uninstall_ignored",
                fields: [
                    "reason": .string("stale_owner"),
                    "is_installed": .bool(isInstalled)
                ]
            )
            return
        }
        ownerToken = nil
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
    ) -> Bool {
        // Owner 668: the volume drag is exclusive. The overlay owns its
        // recognizer alone, so nothing else may track the same finger.
        VolumeSliderGestureExclusivityPolicy.allowsSimultaneousRecognition(
            isOtherRecognizerOwnedByVolumeSlider:
                otherGestureRecognizer.view === overlayView
        )
    }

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
