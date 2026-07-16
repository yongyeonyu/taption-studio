import CoreGraphics
import Foundation

/// Q3 — export crop presets. A "shorts" export re-frames a (typically landscape)
/// source into a vertical 9:16 (or square) output by aspect-fill center-crop, and
/// the burned subtitle overlay re-positions automatically because it is laid out
/// relative to the output render dimensions.
///
/// `.source` is the default: the output keeps the source aspect (no crop), so
/// existing exports are unchanged.
nonisolated enum BurnedSubtitleVideoExportCropPreset: String, CaseIterable, Equatable, Sendable {
    case source
    /// Vertical 9:16 shorts (portrait).
    case vertical9x16
    /// Square 1:1.
    case square1x1

    /// Target aspect ratio (width ÷ height); `nil` keeps the source aspect.
    var aspectRatio: CGFloat? {
        switch self {
        case .source: return nil
        case .vertical9x16: return 9.0 / 16.0
        case .square1x1: return 1.0
        }
    }
}

/// Pure geometry for a crop preset: the output render size and the source→output
/// center-crop mapping. Isolated from AVFoundation so it is fully unit-testable.
nonisolated enum BurnedSubtitleVideoExportCropGeometry {
    /// The output render size for `preset` given a `sourceSize`. Aspect-fill
    /// center-crop keeps the *constrained* axis at full source resolution:
    /// a taller target keeps source height and narrows the width; a wider target
    /// keeps source width and shortens the height. `.source` (and any degenerate
    /// input) returns the source size unchanged.
    static func outputSize(sourceSize: CGSize, preset: BurnedSubtitleVideoExportCropPreset) -> CGSize {
        guard let aspect = preset.aspectRatio,
              aspect > 0,
              sourceSize.width > 0,
              sourceSize.height > 0 else {
            return sourceSize
        }
        let sourceAspect = sourceSize.width / sourceSize.height
        if aspect < sourceAspect {
            // Target is narrower/taller — keep full height, crop the sides.
            return CGSize(width: sourceSize.height * aspect, height: sourceSize.height)
        }
        if aspect > sourceAspect {
            // Target is wider — keep full width, crop top/bottom.
            return CGSize(width: sourceSize.width, height: sourceSize.width / aspect)
        }
        return sourceSize
    }

    /// The aspect-fill center-crop transform mapping a `sourceExtent` onto an
    /// `outputSize` render rect (CoreImage bottom-left origin space): scale
    /// uniformly to *cover* the output, then center so the overflow is cropped
    /// symmetrically. Used by the composition's per-frame handler so a re-framed
    /// export never stretches the picture.
    static func aspectFillTransform(sourceExtent: CGRect, outputSize: CGSize) -> CGAffineTransform {
        guard sourceExtent.width > 0, sourceExtent.height > 0,
              outputSize.width > 0, outputSize.height > 0 else {
            return .identity
        }
        let scale = max(
            outputSize.width / sourceExtent.width,
            outputSize.height / sourceExtent.height
        )
        let scaledWidth = sourceExtent.width * scale
        let scaledHeight = sourceExtent.height * scale
        let translateX = -sourceExtent.minX * scale + (outputSize.width - scaledWidth) / 2
        let translateY = -sourceExtent.minY * scale + (outputSize.height - scaledHeight) / 2
        return CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: translateX, y: translateY))
    }
}
