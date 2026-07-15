import CoreGraphics
import Foundation

/// Normalizes user-uploaded speaker avatar images to a fixed square spec so that
/// uploads never fail on odd aspect ratios or oversized source images (J6:
/// "자동 정사각 크롭 + 규격 해상도 리사이즈 후 저장, 실패 없는 업로드").
///
/// Pure CoreGraphics — operates on `CGImage` so it is unit-testable without UIKit
/// and safe to run off the main actor. Callers fall back to the untouched source
/// when normalization returns `nil`, keeping the upload failure-free.
enum SpeakerAvatarImageNormalizer {
    /// Target edge length (pixels) for stored avatars — the "규격 해상도".
    nonisolated static let targetDimension = 256

    /// Center-crops `cgImage` to a square, then scales it to
    /// `targetDimension`×`targetDimension`. Returns `nil` only when a drawing
    /// context cannot be created (caller then keeps the original image).
    nonisolated static func normalizedSquareImage(
        from cgImage: CGImage,
        targetDimension: Int = targetDimension
    ) -> CGImage? {
        let side = min(cgImage.width, cgImage.height)
        guard side > 0 else { return nil }
        let originX = (cgImage.width - side) / 2
        let originY = (cgImage.height - side) / 2
        let cropRect = CGRect(x: originX, y: originY, width: side, height: side)
        guard let cropped = cgImage.cropping(to: cropRect) else { return nil }

        let dimension = max(1, targetDimension)
        // Fast path: source is already exactly the target square.
        if cropped.width == dimension, cropped.height == dimension {
            return cropped
        }

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: dimension,
            height: dimension,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }
        context.interpolationQuality = .high
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: dimension, height: dimension))
        return context.makeImage()
    }
}
