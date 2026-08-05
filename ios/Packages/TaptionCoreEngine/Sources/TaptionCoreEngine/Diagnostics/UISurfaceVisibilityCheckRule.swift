import CoreGraphics
import Foundation

/// The shared "was this surface actually on screen" rule.
///
/// One bounded event answers editor-startup and editor-mode-transition
/// visibility without a screen recording. This owner holds the decision and the
/// two bounds; the process-wide writer, the per-surface dedupe store and the
/// log field encoding stay in the app.
///
/// A surface adds its own coverage condition through `contentReady`; mounting
/// and geometry are judged here, so every surface answers the same question the
/// same way.
public enum UISurfaceVisibilityCheckRule {
    public static let eventName = "ui_surface_visibility_check"

    /// Fail-safe cap: even if the per-epoch dedupe regressed, an input stream
    /// could not turn this into per-frame logging.
    public static let sessionRecordCap = 200

    /// `startup` for the first check of the process, `mode_transition` after.
    public static func phaseName(epoch: UInt64) -> String {
        epoch == 0 ? "startup" : "mode_transition"
    }

    public static func visibleExpected(
        mounted: Bool,
        contentReady: Bool,
        frameWidth: CGFloat,
        frameHeight: CGFloat
    ) -> Bool {
        guard mounted, contentReady else { return false }
        guard frameWidth.isFinite, frameHeight.isFinite else { return false }
        return frameWidth > 0 && frameHeight > 0
    }
}
