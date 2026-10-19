import SwiftUI
import TaptionCoreEngine
import UIKit

extension TimelineSegmentSurfaceHostUIView {
    /// Owner directive (2026-07-29): below the density threshold the lane shows
    /// one shaded strip instead of hundreds of individual blocks.
    ///
    /// IMPORTANT!! The strip is a **frame-space** texture: texel `i` is band `i`,
    /// and band `i` spans exactly `[i * span, (i + 1) * span)` project frames.
    /// Because `x = pointsPerFrame * frame` is linear, every texel edge lands on
    /// an exact frame boundary at every zoom, so the strip is frame-quantized by
    /// construction and a zoom only rewrites the layer's width — never the
    /// texture. Pan writes only `position`. The texture is regenerated once per
    /// document change or band-span change (zoom settle), which is what makes it
    /// the "static raster" the directive asks for while staying inside the
    /// device's maximum texture width.
    final class DensityStripNode {
        let containerLayer = CALayer()
        private let imageLayer = CALayer()
        private let visibilityMaskLayer = CAShapeLayer()
        private var textureKey: SubtitleDensityStripPolicy.TextureKey?
        private var textureFrameExtent = 0
        private var appliedContainerRect: CGRect?
        private var appliedImageRect: CGRect?
        private var appliedHiddenFrameRanges: [ClosedRange<Int>] = []
        private var appliedMaskPointsPerFrame: CGFloat = 0

        init(parentLayer: CALayer) {
            containerLayer.anchorPoint = .zero
            containerLayer.masksToBounds = true
            containerLayer.isHidden = true
            // The strip is the base of the lane: selection/highlight nodes stay
            // in front of it without reordering sublayers on any input.
            containerLayer.zPosition = -1
            containerLayer.actions = Self.disabledActions
            imageLayer.anchorPoint = .zero
            imageLayer.magnificationFilter = .nearest
            imageLayer.minificationFilter = .nearest
            imageLayer.actions = Self.disabledActions
            visibilityMaskLayer.fillRule = .evenOdd
            visibilityMaskLayer.fillColor = UIColor.black.cgColor
            visibilityMaskLayer.actions = Self.disabledActions
            containerLayer.addSublayer(imageLayer)
            parentLayer.addSublayer(containerLayer)
        }

        var isPresented: Bool { !containerLayer.isHidden }

        #if DEBUG
        var hasVisibilityMaskForTesting: Bool {
            imageLayer.mask === visibilityMaskLayer
                && visibilityMaskLayer.path != nil
        }

        var hiddenFrameRangesForTesting: [ClosedRange<Int>] {
            appliedHiddenFrameRanges
        }
        #endif

        /// `true` when this call rebuilt the texture.
        @discardableResult
        func updateTextureIfNeeded(
            key: SubtitleDensityStripPolicy.TextureKey,
            bands: [SubtitleDensityStripPolicy.DensityBand],
            bandFrameSpan: Int,
            totalFrames: Int,
            color: UIColor
        ) -> Bool {
            guard textureKey != key else { return false }
            textureKey = key
            let span = max(1, bandFrameSpan)
            let bandCount = max(1, Int((Double(max(1, totalFrames)) / Double(span)).rounded(.up)))
            textureFrameExtent = bandCount * span
            imageLayer.contents = Self.texture(
                bands: bands,
                bandFrameSpan: span,
                bandCount: bandCount,
                color: color
            )
            appliedImageRect = nil
            return true
        }

        /// Places the strip for one input sample. Pan writes `position` only.
        func apply(
            contentOffsetX: CGFloat,
            contentWidth: CGFloat,
            pointsPerFrame: CGFloat,
            topY: CGFloat,
            height: CGFloat,
            displayScale: CGFloat,
            hiddenFrameRanges: [ClosedRange<Int>]
        ) {
            let containerRect = SegmentTimelineStaticFillRectPolicy.pixelAlignedRect(
                CGRect(
                    x: contentOffsetX,
                    y: topY,
                    width: max(1, contentWidth),
                    height: max(1, height)
                ),
                displayScale: max(1, displayScale)
            )
            let imageRect = CGRect(
                x: 0,
                y: 0,
                width: max(1, CGFloat(textureFrameExtent) * pointsPerFrame),
                height: containerRect.height
            )
            if containerLayer.isHidden {
                containerLayer.isHidden = false
                appliedContainerRect = nil
                appliedImageRect = nil
            }
            if appliedContainerRect != containerRect {
                let resizes = appliedContainerRect?.size != containerRect.size
                appliedContainerRect = containerRect
                containerLayer.position = containerRect.origin
                if resizes {
                    containerLayer.bounds = CGRect(
                        origin: .zero,
                        size: containerRect.size
                    )
                }
            }
            if appliedImageRect != imageRect {
                appliedImageRect = imageRect
                imageLayer.position = imageRect.origin
                imageLayer.bounds = CGRect(origin: .zero, size: imageRect.size)
            }
            applyVisibilityMaskIfNeeded(
                hiddenFrameRanges: hiddenFrameRanges,
                pointsPerFrame: pointsPerFrame,
                imageRect: imageRect
            )
        }

        private func applyVisibilityMaskIfNeeded(
            hiddenFrameRanges: [ClosedRange<Int>],
            pointsPerFrame: CGFloat,
            imageRect: CGRect
        ) {
            guard !hiddenFrameRanges.isEmpty else {
                imageLayer.mask = nil
                appliedHiddenFrameRanges = []
                appliedMaskPointsPerFrame = 0
                return
            }
            guard appliedHiddenFrameRanges != hiddenFrameRanges
                    || appliedMaskPointsPerFrame != pointsPerFrame
                    || visibilityMaskLayer.bounds.size != imageRect.size else {
                return
            }
            appliedHiddenFrameRanges = hiddenFrameRanges
            appliedMaskPointsPerFrame = pointsPerFrame
            visibilityMaskLayer.frame = CGRect(
                origin: .zero,
                size: imageRect.size
            )
            let path = CGMutablePath()
            path.addRect(visibilityMaskLayer.bounds)
            for range in hiddenFrameRanges {
                let minX = CGFloat(range.lowerBound) * pointsPerFrame
                let maxX = CGFloat(range.upperBound) * pointsPerFrame
                path.addRect(
                    CGRect(
                        x: minX,
                        y: 0,
                        width: max(1, maxX - minX),
                        height: imageRect.height
                    )
                )
            }
            visibilityMaskLayer.path = path
            imageLayer.mask = visibilityMaskLayer
        }

        func hide() {
            guard !containerLayer.isHidden else { return }
            containerLayer.isHidden = true
        }

        func invalidateTexture() {
            textureKey = nil
        }

        /// One-texel-per-band alpha ramp. Premultiplied RGBA, one pixel tall.
        private static func texture(
            bands: [SubtitleDensityStripPolicy.DensityBand],
            bandFrameSpan: Int,
            bandCount: Int,
            color: UIColor
        ) -> CGImage? {
            guard bandCount > 0, !bands.isEmpty else { return nil }
            var red: CGFloat = 0
            var green: CGFloat = 0
            var blue: CGFloat = 0
            var alpha: CGFloat = 0
            guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
                return nil
            }
            var bytes = [UInt8](repeating: 0, count: bandCount * 4)
            let shadeCount = SubtitleDensityStripPolicy.densityShadeCount
            for band in bands {
                let index = band.startFrame / bandFrameSpan
                guard index >= 0, index < bandCount else { continue }
                let shade = SubtitleDensityStripPolicy.shadeIndex(
                    coverage: band.coverage,
                    shadeCount: shadeCount
                )
                let bandAlpha =
                    Double(alpha)
                    * Double(shade + 1)
                    / Double(max(1, shadeCount))
                let clampedAlpha = min(1, max(0, bandAlpha))
                let offset = index * 4
                bytes[offset] = UInt8((Double(red) * clampedAlpha * 255).rounded())
                bytes[offset + 1] = UInt8((Double(green) * clampedAlpha * 255).rounded())
                bytes[offset + 2] = UInt8((Double(blue) * clampedAlpha * 255).rounded())
                bytes[offset + 3] = UInt8((clampedAlpha * 255).rounded())
            }
            guard let provider = CGDataProvider(data: Data(bytes) as CFData) else {
                return nil
            }
            return CGImage(
                width: bandCount,
                height: 1,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: bandCount * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(
                    rawValue: CGImageAlphaInfo.premultipliedLast.rawValue
                ),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        }

        private static let disabledActions: [String: CAAction] = [
            "position": NSNull(),
            "bounds": NSNull(),
            "hidden": NSNull(),
            "contents": NSNull(),
            "transform": NSNull()
        ]
    }
}
