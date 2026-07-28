import CoreGraphics
import Foundation

/// Owner O1: derives the canvas resolution + fps automatically from the timeline
/// clips instead of a manual picker. The canvas fixes to the highest-resolution
/// clip (by pixel area) and the highest clip fps, recomputed whenever clips are
/// added or removed.
nonisolated enum NLECanvasAutoResolutionPolicy {
    nonisolated struct Result: Equatable, Sendable {
        var width: Int
        var height: Int
        var fps: Double
    }

    /// Returns the highest resolution + fps across the given clips, or `nil` when
    /// no clip carries a usable size (nothing to fix the canvas to).
    nonisolated static func compute(
        clipSizes: [CGSize],
        clipFPS: [Double],
        fallbackFPS: Double
    ) -> Result? {
        let validSizes = clipSizes.filter { $0.width >= 1 && $0.height >= 1 }
        guard let maxSize = validSizes.max(by: { pixelArea($0) < pixelArea($1) }) else {
            return nil
        }
        let maxFPS = clipFPS.filter { $0 > 0 }.max() ?? fallbackFPS
        return Result(
            width: Int(maxSize.width.rounded()),
            height: Int(maxSize.height.rounded()),
            fps: FrameClockSync.normalizeFPS(maxFPS)
        )
    }

    private nonisolated static func pixelArea(_ size: CGSize) -> CGFloat {
        size.width * size.height
    }
}
