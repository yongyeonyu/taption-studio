import AVFoundation
import CoreMedia
import Foundation
import QuartzCore
import UIKit

/// Slice-1 spine: the SINGLE render clock for all engine-backed timeline
/// surfaces. One CADisplayLink samples the player's item timebase READ-ONLY
/// (`CMTimebaseGetTime`; the source-FPS AVPlayer periodic observer stays the
/// model-bookkeeping owner per NLE_GOAL_PROTOCOL) plus the latest viewport
/// transform, and hands consumers a POD `TimelineFrameInput` — no Combine
/// publish, no SwiftUI invalidation, no per-tick heap allocation on the hot
/// path.
///
/// Slice-1 scope: drives only the engine playhead layer behind the
/// `AISS_NLE_RENDER_SPINE` flag; the legacy per-canvas clocks stay untouched
/// until their surfaces migrate.
@MainActor
final class TimelineRenderClock {
    /// Consumer callback; must be allocation-free and cheap (layer transform
    /// mutation class of work only).
    typealias FrameConsumer = (TimelineSnapshot, TimelineFrameInput) -> Void

    private var displayLink: CADisplayLink?
    private weak var player: AVPlayer?
    private var snapshot: TimelineSnapshot = .empty
    private var contentOffsetX: CGFloat = 0
    private var contentWidth: CGFloat = 0
    private var viewportWidth: CGFloat = 0
    private var isPlaying = false
    private var fallbackTime: TimeInterval = 0
    private var anchorUptime: TimeInterval = 0
    private var consumer: FrameConsumer?
    private(set) var tickCount: UInt64 = 0

    deinit {
        displayLink?.invalidate()
    }

    // MARK: - Wiring

    func attach(player: AVPlayer?) {
        self.player = player
    }

    func setConsumer(_ consumer: FrameConsumer?) {
        self.consumer = consumer
    }

    func updateSnapshot(_ snapshot: TimelineSnapshot) {
        self.snapshot = snapshot
    }

    /// Viewport transform + fallback (paused) playhead time from the model;
    /// called at model rate, not per vsync.
    func updateViewport(
        contentOffsetX: CGFloat,
        contentWidth: CGFloat,
        viewportWidth: CGFloat,
        fallbackTime: TimeInterval,
        isPlaying: Bool
    ) {
        self.contentOffsetX = contentOffsetX
        self.contentWidth = contentWidth
        self.viewportWidth = viewportWidth
        self.fallbackTime = fallbackTime
        self.anchorUptime = ProcessInfo.processInfo.systemUptime
        self.isPlaying = isPlaying
        if isPlaying {
            start()
        } else {
            // One final tick so paused UI settles on the exact frame, then idle.
            tickOnce()
            pause()
        }
    }

    // MARK: - Clock

    private func start() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(
            target: TimelineRenderClockTargetProxy(target: self),
            selector: #selector(TimelineRenderClockTargetProxy.displayLinkDidTick)
        )
        let displayFPS = PlaybackRefreshClock.supportedDisplayFPS()
        let maxFPS = Float(displayFPS)
        let minFPS = Float(PlaybackRefreshClock.preferredFrameRateMinimum(forDisplayFPS: displayFPS))
        // ProMotion pacing: prefer the full display rate with a floor high
        // enough that CoreAnimation does not demote us mid-scroll (the old
        // min-30 ranges invited demotion).
        link.preferredFrameRateRange = CAFrameRateRange(
            minimum: minFPS,
            maximum: maxFPS,
            preferred: maxFPS
        )
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func pause() {
        displayLink?.invalidate()
        displayLink = nil
    }

    fileprivate func displayLinkDidTick() {
        tickOnce()
    }

    private func tickOnce() {
        guard let consumer else { return }
        let time = currentSampledTime()
        let frame = FrameClockSync.clampedFrame(
            FrameClockSync.frame(for: time, fps: snapshot.fps, mode: .nearest),
            totalFrames: max(1, snapshot.totalFrames)
        )
        tickCount &+= 1
        consumer(
            snapshot,
            TimelineFrameInput(
                playheadTime: time,
                playheadFrame: frame,
                contentOffsetX: contentOffsetX,
                contentWidth: contentWidth,
                viewportWidth: viewportWidth,
                isPlaying: isPlaying
            )
        )
    }

    /// Read-only inter-frame time. Preferred source is the item timebase
    /// (`CMTimebaseGetTime` — interpolates between source-FPS observer
    /// callbacks without touching the observer). When no player is attached
    /// (facade integration slice), the last anchor time is extrapolated by
    /// wall-clock uptime while playing — the same technique the legacy
    /// render clock uses.
    private func currentSampledTime() -> TimeInterval {
        guard isPlaying else {
            return fallbackTime
        }
        if let timebase = player?.currentItem?.timebase {
            let time = CMTimebaseGetTime(timebase)
            if time.isNumeric {
                return time.seconds
            }
        }
        let elapsed = ProcessInfo.processInfo.systemUptime - anchorUptime
        return fallbackTime + max(0, elapsed)
    }
}

/// Break the CADisplayLink retain cycle without touching the clock's API.
@MainActor
private final class TimelineRenderClockTargetProxy: NSObject {
    weak var target: TimelineRenderClock?

    init(target: TimelineRenderClock) {
        self.target = target
    }

    @objc func displayLinkDidTick() {
        target?.displayLinkDidTick()
    }
}

/// Launch-frozen spine flag (slice-0a convention): default OFF while the
/// proving slice runs side by side with the legacy clocks.
nonisolated enum TimelineRenderSpinePolicy {
    nonisolated static let defaultIsEnabled = false

    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_NLE_RENDER_SPINE") else {
            return defaultIsEnabled
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        case "0", "false", "no", "off":
            return false
        default:
            return defaultIsEnabled
        }
    }()
}
