import CoreGraphics
import SwiftUI

/// Stable `surface` vocabulary for `ui_surface_visibility_check`.
///
/// The event, its field contract and its boundedness rules live in
/// `UISurfaceVisibilityCheck.swift`; this file only names the surfaces and
/// gives SwiftUI owners a one-line adoption point. Add a constant here instead
/// of passing a literal so `rg ui_surface_visibility_check` has a closed
/// vocabulary to join on.
nonisolated enum UISurfaceVisibilityCheckSurface {
    /// Retained subtitle-segment lane host (`TimelineSegmentSurfaceHostUIView`).
    static let timelineSegmentLane = "timeline_segment_lane"
    /// The touch pad widget (`TimelineTrackpadView`).
    static let trackpadWidget = "trackpad_widget"
    /// The subtitle editor's row list (`SubtitleEditorPanelView`).
    static let subtitleEditorList = "subtitle_editor_list"
    /// Timeline ruler page inside the retained waveform page
    /// (`WaveformPanelView.rulerLayer`).
    static let timelineRuler = "timeline_ruler"
    /// Waveform lane: retained Canvas page plus the Metal scene
    /// (`WaveformPanelView.waveformLayer`).
    static let timelineWaveform = "timeline_waveform"
}

/// Reports one `ui_surface_visibility_check` row for a SwiftUI surface at first
/// mount and once per editor mode transition.
///
/// Cadence: `onAppear` plus a caller-supplied `modeTransitionKey` that already
/// flips at the normal↔editing boundary. The ledger itself is the boundedness
/// owner — repeated calls inside one transition epoch are dropped — so a body
/// that re-evaluates during a drag can never turn this into per-frame logging.
private struct UISurfaceVisibilityCheckModifier<Key: Equatable>: ViewModifier {
    let surface: String
    let contentReady: Bool
    let modeTransitionKey: Key

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { record(size: proxy.size) }
                    .onChange(of: modeTransitionKey) { _, _ in
                        record(size: proxy.size)
                    }
                    .onChange(of: contentReady) { _, _ in
                        record(size: proxy.size)
                    }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        )
    }

    private func record(size: CGSize) {
        UISurfaceVisibilityCheckLedger.shared.record(
            surface: surface,
            mounted: true,
            frameWidth: size.width,
            frameHeight: size.height,
            contentReady: contentReady
        )
    }
}

extension View {
    /// Emit the shared `ui_surface_visibility_check` row for this surface.
    ///
    /// - Parameters:
    ///   - surface: a `UISurfaceVisibilityCheckSurface` constant.
    ///   - contentReady: the surface's own "I have content to draw" gate.
    ///   - modeTransitionKey: a value the surface already owns that changes at
    ///     the editor mode boundary.
    func uiSurfaceVisibilityCheck<Key: Equatable>(
        surface: String,
        contentReady: Bool,
        modeTransitionKey: Key
    ) -> some View {
        modifier(
            UISurfaceVisibilityCheckModifier(
                surface: surface,
                contentReady: contentReady,
                modeTransitionKey: modeTransitionKey
            )
        )
    }
}
