import CoreGraphics
import Foundation
import TaptionCoreEngine

/// Owner ("UI들이 시작할 때 제대로 show되는지 체크"): one shared, bounded event that
/// answers "was this surface actually on screen" for editor startup and for every
/// editor mode transition, without a screen recording.
///
/// ## Field contract (`ui_surface_visibility_check`)
///
/// | field | meaning |
/// |---|---|
/// | `surface` | stable surface name, e.g. `timeline_ruler`, `timeline_waveform` |
/// | `at` | `startup` for the first check of the process, `mode_transition` after |
/// | `mounted` | the surface's view/host exists in the hierarchy right now |
/// | `frame_w` / `frame_h` | the surface's laid-out size in points |
/// | `content_ready` | the surface's own content is renderable (page materialized, renderer present, …) |
/// | `visible_expected` | the surface SHOULD be visible in this state — `mounted && content_ready && frame > 0` plus the surface's own coverage rule |
///
/// A row with `visible_expected == false`, or with `mounted == true` and
/// `content_ready == false`, is the machine-readable form of "the UI did not
/// show up". One `rg ui_surface_visibility_check` answers ruler and waveform
/// visibility for a whole session.
///
/// ## Boundedness
///
/// Exactly one row per `(surface, epoch)`: the epoch is `0` at launch and is
/// advanced once per normal↔editing crossing by the editor canvas, so a surface
/// cannot emit twice for the same transition no matter how many times its body
/// re-evaluates. A hard per-process cap backs that up.
/// App seam for `TaptionCoreEngine.UISurfaceVisibilityCheckRule`. The rule
/// and both bounds live in the package; the log-field encoding below needs the
/// app's `AutomationLogValue` and stays here.
nonisolated enum UISurfaceVisibilityCheckPolicy {
    static let eventName =
        TaptionCoreEngine.UISurfaceVisibilityCheckRule.eventName
    /// Fail-safe cap: even if both gates regressed, an input stream could not
    /// turn this into per-frame logging.
    static let sessionRecordCap =
        TaptionCoreEngine.UISurfaceVisibilityCheckRule.sessionRecordCap

    static func phaseName(epoch: UInt64) -> String {
        TaptionCoreEngine.UISurfaceVisibilityCheckRule.phaseName(epoch: epoch)
    }

    /// The shared visibility rule. A surface adds its own coverage condition
    /// through `contentReady`; geometry and mounting are judged here so every
    /// surface answers the owner's question the same way.
    static func visibleExpected(
        mounted: Bool,
        contentReady: Bool,
        frameWidth: CGFloat,
        frameHeight: CGFloat
    ) -> Bool {
        TaptionCoreEngine.UISurfaceVisibilityCheckRule.visibleExpected(
            mounted: mounted,
            contentReady: contentReady,
            frameWidth: frameWidth,
            frameHeight: frameHeight
        )
    }

    static func fields(
        surface: String,
        epoch: UInt64,
        mounted: Bool,
        frameWidth: CGFloat,
        frameHeight: CGFloat,
        contentReady: Bool
    ) -> [String: AutomationLogValue] {
        func number(_ value: CGFloat) -> AutomationLogValue {
            .double(value.isFinite ? Double(value) : Double.nan)
        }
        return [
            "surface": .string(surface),
            "at": .string(phaseName(epoch: epoch)),
            "mounted": .bool(mounted),
            "frame_w": number(frameWidth),
            "frame_h": number(frameHeight),
            "content_ready": .bool(contentReady),
            "visible_expected": .bool(
                visibleExpected(
                    mounted: mounted,
                    contentReady: contentReady,
                    frameWidth: frameWidth,
                    frameHeight: frameHeight
                )
            )
        ]
    }
}

/// Process-wide writer for `ui_surface_visibility_check`.
///
/// `nonisolated` with one uncontended lock, exactly like
/// `WaveformSurfaceStateLedger`: surfaces report from SwiftUI bodies, UIKit
/// hosts and main-actor transition callbacks, i.e. from more than one isolation.
nonisolated final class UISurfaceVisibilityCheckLedger: @unchecked Sendable {
    static let shared = UISurfaceVisibilityCheckLedger()

    private let lock = NSLock()
    private var epoch: UInt64 = 0
    private var reportedEpochBySurface: [String: UInt64] = [:]
    private var emittedCount = 0

    init() {}

    /// Current transition epoch. `0` until the first normal↔editing crossing.
    var currentEpoch: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return epoch
    }

    var loggedRecordCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return min(emittedCount, UISurfaceVisibilityCheckPolicy.sessionRecordCap)
    }

    /// Called once per actual editor normal↔editing crossing. Every surface's
    /// next check then belongs to that transition and emits exactly once.
    func beginModeTransition() {
        lock.lock()
        epoch &+= 1
        lock.unlock()
    }

    /// Records this surface's visibility for the current epoch. Repeat calls
    /// inside the same epoch are dropped, so a surface may safely call this from
    /// its body on every evaluation.
    func record(
        surface: String,
        mounted: Bool,
        frameWidth: CGFloat,
        frameHeight: CGFloat,
        contentReady: Bool
    ) {
        lock.lock()
        let currentEpoch = epoch
        if let reported = reportedEpochBySurface[surface], reported == currentEpoch {
            lock.unlock()
            return
        }
        reportedEpochBySurface[surface] = currentEpoch
        emittedCount += 1
        let isWithinCap =
            emittedCount <= UISurfaceVisibilityCheckPolicy.sessionRecordCap
        lock.unlock()
        guard isWithinCap else { return }
        AutomationLogger.shared.log(
            UISurfaceVisibilityCheckPolicy.eventName,
            fields: UISurfaceVisibilityCheckPolicy.fields(
                surface: surface,
                epoch: currentEpoch,
                mounted: mounted,
                frameWidth: frameWidth,
                frameHeight: frameHeight,
                contentReady: contentReady
            )
        )
    }
}
