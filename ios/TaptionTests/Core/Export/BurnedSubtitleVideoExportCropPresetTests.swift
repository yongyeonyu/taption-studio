import CoreGraphics
import Foundation
import Testing
@testable import Taption

/// Q3 — 9:16 shorts / square crop presets. Device-free coverage of the pure output
/// sizing and the aspect-fill center-crop transform.
struct BurnedSubtitleVideoExportCropPresetTests {
    private func approx(_ a: CGFloat, _ b: CGFloat, tol: CGFloat = 0.01) -> Bool {
        abs(a - b) <= tol
    }

    // MARK: - Output size

    @Test func sourcePresetKeepsSourceSize() {
        let size = BurnedSubtitleVideoExportCropGeometry.outputSize(
            sourceSize: CGSize(width: 1920, height: 1080), preset: .source
        )
        #expect(size == CGSize(width: 1920, height: 1080))
    }

    @Test func vertical9x16CropsLandscapeWidthKeepingHeight() {
        let size = BurnedSubtitleVideoExportCropGeometry.outputSize(
            sourceSize: CGSize(width: 1920, height: 1080), preset: .vertical9x16
        )
        // Height preserved (constrained axis at full source resolution); width = h*9/16.
        #expect(approx(size.height, 1080))
        #expect(approx(size.width, 1080 * 9 / 16)) // 607.5
    }

    @Test func vertical9x16KeepsAlreadyVerticalSource() {
        let size = BurnedSubtitleVideoExportCropGeometry.outputSize(
            sourceSize: CGSize(width: 1080, height: 1920), preset: .vertical9x16
        )
        // Source aspect already equals 9:16 — no crop.
        #expect(approx(size.width, 1080))
        #expect(approx(size.height, 1920))
    }

    @Test func vertical9x16CropsHeightWhenSourceNarrowerThanTarget() {
        // Source aspect 0.26 is narrower than 9:16 (0.5625): target is *wider*, so
        // keep full width and crop the height.
        let size = BurnedSubtitleVideoExportCropGeometry.outputSize(
            sourceSize: CGSize(width: 500, height: 1920), preset: .vertical9x16
        )
        #expect(approx(size.width, 500))
        #expect(approx(size.height, 500 / (9.0 / 16.0))) // 888.88…
    }

    @Test func square1x1CropsLongestAxis() {
        let size = BurnedSubtitleVideoExportCropGeometry.outputSize(
            sourceSize: CGSize(width: 1920, height: 1080), preset: .square1x1
        )
        #expect(approx(size.width, 1080))
        #expect(approx(size.height, 1080))
    }

    @Test func degenerateSourceReturnsUnchanged() {
        let zero = CGSize(width: 0, height: 0)
        #expect(BurnedSubtitleVideoExportCropGeometry.outputSize(sourceSize: zero, preset: .vertical9x16) == zero)
    }

    // MARK: - Aspect-fill transform

    @Test func aspectFillCentersAndCropsLandscapeIntoVertical() {
        // 1920×1080 source into a 608×1080 vertical frame: uniform scale 1 (height
        // already fills), horizontal overflow centered → tx = (608-1920)/2 = -656.
        let t = BurnedSubtitleVideoExportCropGeometry.aspectFillTransform(
            sourceExtent: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            outputSize: CGSize(width: 608, height: 1080)
        )
        #expect(approx(t.a, 1))   // scaleX
        #expect(approx(t.d, 1))   // scaleY
        #expect(approx(t.tx, (608 - 1920) / 2))
        #expect(approx(t.ty, 0))
    }

    @Test func aspectFillIsIdentityWhenExtentMatchesOutput() {
        let t = BurnedSubtitleVideoExportCropGeometry.aspectFillTransform(
            sourceExtent: CGRect(x: 0, y: 0, width: 1280, height: 720),
            outputSize: CGSize(width: 1280, height: 720)
        )
        #expect(approx(t.a, 1))
        #expect(approx(t.d, 1))
        #expect(approx(t.tx, 0))
        #expect(approx(t.ty, 0))
    }

    @Test func aspectFillUpscalesToCoverWiderOutput() {
        // A 1000×1000 source into a 1920×1080 (landscape) frame covers by scaling on
        // the width (max ratio 1.92), then centers the vertical overflow.
        let t = BurnedSubtitleVideoExportCropGeometry.aspectFillTransform(
            sourceExtent: CGRect(x: 0, y: 0, width: 1000, height: 1000),
            outputSize: CGSize(width: 1920, height: 1080)
        )
        #expect(approx(t.a, 1.92))
        #expect(approx(t.tx, 0))
        #expect(approx(t.ty, (1080 - 1920) / 2)) // vertical overflow centered
    }

    @Test func aspectFillIsIdentityForDegenerateInput() {
        let t = BurnedSubtitleVideoExportCropGeometry.aspectFillTransform(
            sourceExtent: .zero, outputSize: CGSize(width: 100, height: 100)
        )
        #expect(t == .identity)
    }
}
