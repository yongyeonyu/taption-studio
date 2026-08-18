import SwiftUI

@MainActor
final class TimelineDragEdgeAutoScrollFixedCenterProgress {
    private(set) var currentFrame: Int?

    func resolve(fallbackFrame: Int) -> Int {
        if let currentFrame {
            return currentFrame
        }
        currentFrame = fallbackFrame
        return fallbackFrame
    }

    func advance(to frame: Int) {
        currentFrame = frame
    }

    func reset() {
        currentFrame = nil
    }
}

/// Owner-approved commercial-NLE UX candidate: while a boundary/segment
/// drag's target frame sits near the visible edge, nudge the viewport
/// toward it via a display-link-driven clock instead of forcing the user
/// to release and re-grab. The clock only runs while a drag session is
/// active (see `TimelineDragEdgeAutoScrollClock`).
struct TimelineDragEdgeAutoScrollModifier: ViewModifier {
    @State private var fixedCenterProgress =
        TimelineDragEdgeAutoScrollFixedCenterProgress()
    @State private var subtitleMoveProgress =
        SubtitleSegmentMoveEdgeAutoScrollProgress()

    let clock: TimelineDragEdgeAutoScrollClock
    let isActive: Bool
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let targetFrame: Int?
    var dragScreenX: CGFloat? = nil
    var speedMode: TimelineDragEdgeAutoScrollSpeedMode = .edgeProximity
    var constantMaximumEdgeThreshold: CGFloat? = nil
    var maximumVelocity: CGFloat =
        TimelineDragEdgeAutoScrollPolicy.maximumVelocity
    var directionPivotX: CGFloat? = nil
    var usesPivotedReversal = false
    let viewportState: Binding<TimelineViewportState>
    var diagnosticSource: String? = nil
    var onContentOffsetConsumed: (CGFloat) -> Void = { _ in }
    var onFixedCenterFrameNudge: ((Int) -> Void)? = nil

    func body(content: Content) -> some View {
        content
            .onAppear {
                // A drag-state update can recreate this modifier already active
                // (for example when a fixed-center timeline recenters on a newly
                // selected clip). Configure/start from the current value as well
                // as relying on the subsequent transition below.
                refreshTick()
                logProbe("appear", fields: ["active": .bool(isActive)])
                if isActive {
                    fixedCenterProgress.reset()
                    subtitleMoveProgress.reset()
                    clock.start()
                }
            }
            .onChange(of: isActive) { _, active in
                refreshTick()
                logProbe("active_changed", fields: ["active": .bool(active)])
                if active {
                    fixedCenterProgress.reset()
                    subtitleMoveProgress.reset()
                    clock.start()
                } else {
                    clock.stop()
                    fixedCenterProgress.reset()
                    subtitleMoveProgress.reset()
                }
            }
            .onChange(of: layout) { _, _ in refreshTick() }
            .onChange(of: targetFrame) { _, _ in refreshTick() }
            .onChange(of: dragScreenX) { _, _ in refreshTick() }
            .onChange(of: speedMode) { _, _ in refreshTick() }
            .onChange(of: constantMaximumEdgeThreshold) { _, _ in refreshTick() }
            .onChange(of: maximumVelocity) { _, _ in refreshTick() }
            .onChange(of: directionPivotX) { _, _ in
                subtitleMoveProgress.reset()
                refreshTick()
            }
            .onDisappear {
                clock.stop()
                fixedCenterProgress.reset()
                subtitleMoveProgress.reset()
            }
    }

    private func refreshTick() {
        logProbe(
            "configured",
            fields: [
                "active": .bool(isActive),
                "drag_screen_x": .double(Double(dragScreenX ?? -1)),
                "target_frame": .int(targetFrame ?? -1)
            ]
        )
        clock.configure { dt in
            let resolvedDragScreenX: CGFloat
            if let dragScreenX {
                resolvedDragScreenX = dragScreenX
            } else if let targetFrame {
                resolvedDragScreenX = layout.viewportX(frame: targetFrame, totalFrames: totalFrames)
            } else {
                return
            }
            let resolvedEdgeThreshold = speedMode == .constantMaximum
                ? constantMaximumEdgeThreshold
                    ?? TimelineDragEdgeAutoScrollPolicy.edgeThreshold
                : TimelineDragEdgeAutoScrollPolicy.edgeThreshold
            let velocity: CGFloat
            if usesPivotedReversal, let directionPivotX {
                velocity = subtitleMoveProgress.contentOffsetVelocity(
                    dragScreenX: resolvedDragScreenX,
                    originalTouchX: directionPivotX,
                    viewportWidth: layout.viewportWidth,
                    edgeThreshold: resolvedEdgeThreshold,
                    maximumVelocity: maximumVelocity
                )
            } else {
                velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                    dragScreenX: resolvedDragScreenX,
                    viewportWidth: layout.viewportWidth,
                    edgeThreshold: resolvedEdgeThreshold,
                    maximumVelocity: maximumVelocity,
                    speedMode: speedMode
                )
            }
            logProbe(
                "tick",
                fields: [
                    "drag_screen_x": .double(Double(resolvedDragScreenX)),
                    "viewport_width": .double(Double(layout.viewportWidth)),
                    "velocity_points_per_sec": .double(Double(velocity))
                ]
            )
            guard velocity != 0 else { return }
            let requestedDelta = velocity * CGFloat(dt)
            let beforeOffset = viewportState.wrappedValue.contentOffsetX
            var consumedDelta: CGFloat = 0
            let navigationMode: String
            if FixedCenterPlayheadScrollPolicy.usesFixedCenter(
                contentWidth: layout.contentWidth,
                viewportWidth: layout.viewportWidth
            ),
               let onFixedCenterFrameNudge {
                let layoutCurrentFrame = layout.frame(
                    atViewportX: layout.viewportWidth / 2,
                    totalFrames: totalFrames
                )
                let currentFrame = speedMode == .constantMaximum
                    ? fixedCenterProgress.resolve(
                        fallbackFrame: layoutCurrentFrame
                    )
                    : layoutCurrentFrame
                guard let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                    requestedContentOffsetDelta: requestedDelta,
                    contentWidth: layout.contentWidth,
                    totalFrames: totalFrames,
                    currentFrame: currentFrame
                ) else { return }
                consumedDelta = nudge.consumedContentOffsetDelta
                if speedMode == .constantMaximum {
                    fixedCenterProgress.advance(to: nudge.targetFrame)
                }
                onFixedCenterFrameNudge(nudge.targetFrame)
                navigationMode = "fixed_center_frame"
            } else {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    consumedDelta = viewportState.wrappedValue.nudgeContentOffset(
                        by: requestedDelta,
                        viewportWidth: layout.viewportWidth,
                        contentWidth: layout.contentWidth
                    )
                }
                navigationMode = "viewport_offset"
            }
            guard consumedDelta != 0 else { return }
            onContentOffsetConsumed(consumedDelta)
            if let diagnosticSource,
               ProcessInfo.processInfo.environment["TAPTION_XCUI_NLE_CLIP_EDGE_AUTO_SCROLL_PROBE"] == "1" {
                AutomationLogger.shared.log(
                    "timeline_drag_edge_auto_scroll_tick",
                    fields: [
                        "source": .string(diagnosticSource),
                        "target_frame": .int(targetFrame ?? -1),
                        "drag_screen_x": .double(Double(resolvedDragScreenX)),
                        "viewport_width": .double(Double(layout.viewportWidth)),
                        "content_width": .double(Double(layout.contentWidth)),
                        "velocity_points_per_sec": .double(Double(velocity)),
                        "requested_delta_x": .double(Double(requestedDelta)),
                        "consumed_delta_x": .double(Double(consumedDelta)),
                        "content_offset_before_x": .double(Double(beforeOffset)),
                        "content_offset_after_x": .double(Double(beforeOffset + consumedDelta)),
                        "navigation_mode": .string(navigationMode),
                        "status": .string("consumed")
                    ]
                )
            }
        }
    }

    private func logProbe(_ phase: String, fields: [String: AutomationLogValue] = [:]) {
        guard let diagnosticSource,
              ProcessInfo.processInfo.environment["TAPTION_XCUI_NLE_CLIP_EDGE_AUTO_SCROLL_PROBE"] == "1" else {
            return
        }
        var payload = fields
        payload["phase"] = .string(phase)
        payload["source"] = .string(diagnosticSource)
        AutomationLogger.shared.log("timeline_drag_edge_auto_scroll_probe", fields: payload)
    }
}
