import CoreGraphics
import Testing
@testable import Taption

struct SpeakerAvatarImageNormalizerTests {
    private func makeImage(width: Int, height: Int) -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()!
    }

    @Test func wideImageIsCroppedAndResizedToSquareSpec() {
        let normalized = SpeakerAvatarImageNormalizer.normalizedSquareImage(
            from: makeImage(width: 200, height: 80)
        )
        #expect(normalized?.width == SpeakerAvatarImageNormalizer.targetDimension)
        #expect(normalized?.height == SpeakerAvatarImageNormalizer.targetDimension)
    }

    @Test func tallImageIsCroppedAndResizedToSquareSpec() {
        let normalized = SpeakerAvatarImageNormalizer.normalizedSquareImage(
            from: makeImage(width: 60, height: 300)
        )
        #expect(normalized?.width == 256)
        #expect(normalized?.height == 256)
    }

    @Test func customTargetDimensionIsHonored() {
        let normalized = SpeakerAvatarImageNormalizer.normalizedSquareImage(
            from: makeImage(width: 128, height: 128),
            targetDimension: 64
        )
        #expect(normalized?.width == 64)
        #expect(normalized?.height == 64)
    }

    @Test func alreadyExactSquareKeepsSpecDimensions() {
        let normalized = SpeakerAvatarImageNormalizer.normalizedSquareImage(
            from: makeImage(width: 256, height: 256)
        )
        #expect(normalized?.width == 256)
        #expect(normalized?.height == 256)
    }
}
