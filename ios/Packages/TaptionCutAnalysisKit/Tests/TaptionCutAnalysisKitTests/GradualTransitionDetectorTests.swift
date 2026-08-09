import XCTest
@testable import TaptionCutAnalysisKit

final class GradualTransitionDetectorTests: XCTestCase {
    func testFindsShortAndLongDissolvesAtOneMidpointEach() {
        let sceneA = pattern(seed: 3)
        let sceneB = shifted(pattern(seed: 17), x: 2, y: 0)
        let sceneC = shifted(pattern(seed: 29), x: -1, y: 1)
        var grids = Array(repeating: sceneA, count: 7)

        let shortStart = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 8))
        let shortEnd = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 31))

        let longStart = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneB, to: sceneC, steps: 14))
        let longEnd = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneC, count: 7))

        let results = GradualTransitionDetector.detect(in: features(grids))

        XCTAssertEqual(results.count, 2)
        XCTAssertEqual(results.map(\.midpointFrame), [
            (shortStart + shortEnd) / 2,
            (longStart + longEnd) / 2,
        ])
        XCTAssertTrue(results.allSatisfy { $0.score > 0.35 })
    }

    func testPhotometricGainAndOffsetDoNotHideDissolve() {
        let sceneA = pattern(seed: 5)
        let sceneB = pattern(seed: 41)
        var grids = Array(repeating: sceneA, count: 6)
        let start = grids.count - 1
        grids.append(contentsOf: blendPath(from: sceneA, to: sceneB, steps: 10))
        let end = grids.count - 1
        grids.append(contentsOf: Array(repeating: sceneB, count: 6))
        grids = grids.enumerated().map { index, grid in
            applyPhotometricTransform(
                grid,
                gain: 0.82 + Double(index % 5) * 0.035,
                offset: Double((index % 3) - 1) * 7
            )
        }

        let results = GradualTransitionDetector.detect(in: features(grids))

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].midpointFrame, (start + end) / 2)
    }

    func testExposurePulseIsRejected() {
        let scene = pattern(seed: 11)
        let gains = [1.0, 1.0, 1.0, 1.04, 1.10, 1.16, 1.10, 1.04, 1.0, 1.0, 1.0]
        let grids = gains.map { applyPhotometricTransform(scene, gain: $0, offset: 6 * ($0 - 1)) }

        XCTAssertTrue(GradualTransitionDetector.detect(in: features(grids)).isEmpty)
    }

    func testHardCutIsRejectedBecauseChangeIsNotDistributed() {
        let sceneA = pattern(seed: 7)
        let sceneB = pattern(seed: 37)
        let grids = Array(repeating: sceneA, count: 8)
            + Array(repeating: sceneB, count: 8)

        XCTAssertTrue(GradualTransitionDetector.detect(in: features(grids)).isEmpty)
    }

    func testContinuousPanAndCameraShakeAreRejected() {
        let scene = pattern(seed: 23)
        let panOffsets = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 5, 5]
        let pan = panOffsets.map { shifted(scene, x: $0, y: 0) }
        let shakeOffsets = [(0, 0), (0, 0), (0, 0), (1, 0), (-1, 1), (2, -1),
                            (-2, 0), (1, 1), (-1, -1), (0, 0), (0, 0), (0, 0)]
        let shake = shakeOffsets.map { shifted(scene, x: $0.0, y: $0.1) }

        XCTAssertTrue(GradualTransitionDetector.detect(in: features(pan)).isEmpty)
        XCTAssertTrue(GradualTransitionDetector.detect(in: features(shake)).isEmpty)
    }

    func testLowEnergyContinuousSubjectDriftIsNotMisclassifiedAsDissolve() {
        let scene = pattern(seed: 31)
        let before = addingLocalizedSubject(to: scene, x: 12)
        let after = addingLocalizedSubject(to: scene, x: 13)
        var grids = Array(repeating: before, count: 6)
        grids.append(contentsOf: linearPath(from: before, to: after, steps: 10))
        grids.append(contentsOf: Array(repeating: after, count: 6))
        let frameFeatures = features(grids)

        let permissiveResults = GradualTransitionDetector.detect(
            in: frameFeatures,
            configuration: GradualTransitionDetector.Configuration(
                minimumEndpointDistance: 0.01
            )
        )

        XCTAssertEqual(permissiveResults.count, 1, "the fixture must exercise the old false positive")
        XCTAssertTrue(GradualTransitionDetector.detect(in: frameFeatures).isEmpty)
    }

    private let width = 32
    private let height = 18

    private func pattern(seed: Int) -> [UInt8] {
        (0 ..< height).flatMap { y in
            (0 ..< width).map { x in
                let field = (x * (11 + seed % 7) + y * (17 + seed % 5) + x * y * 3 + seed * 19) % 151
                let ridge = abs(y - (4 + (x + seed) % 5)) <= 1 ? 48 : 0
                let subject = (12 ... 18).contains(x) && (7 ... 15).contains(y) ? 37 + seed % 23 : 0
                return UInt8(clamping: 30 + field + ridge + subject)
            }
        }
    }

    /// Returns only the new samples after the already-present alpha-zero frame.
    private func blendPath(from: [UInt8], to: [UInt8], steps: Int) -> [[UInt8]] {
        (1 ... steps).map { step in
            let alpha = Double(step) / Double(steps)
            let blended = zip(from, to).map { left, right in
                UInt8(clamping: Int(
                    (Double(left) * (1 - alpha) + Double(right) * alpha).rounded()
                ))
            }
            return applyPhotometricTransform(
                blended,
                gain: 0.91 + 0.06 * sin(Double(step) * 0.7),
                offset: 4 * cos(Double(step) * 0.5)
            )
        }
    }

    private func linearPath(from: [UInt8], to: [UInt8], steps: Int) -> [[UInt8]] {
        (1 ... steps).map { step in
            let alpha = Double(step) / Double(steps)
            return zip(from, to).map { left, right in
                UInt8(clamping: Int(
                    (Double(left) * (1 - alpha) + Double(right) * alpha).rounded()
                ))
            }
        }
    }

    private func addingLocalizedSubject(to grid: [UInt8], x: Int) -> [UInt8] {
        var result = grid
        for y in 8 ... 12 {
            for subjectX in x ... (x + 2) {
                let index = y * width + subjectX
                result[index] = UInt8(clamping: Int(result[index]) + 18)
            }
        }
        return result
    }

    private func applyPhotometricTransform(
        _ grid: [UInt8],
        gain: Double,
        offset: Double
    ) -> [UInt8] {
        grid.map { sample in
            UInt8(clamping: Int((Double(sample) * gain + offset).rounded()))
        }
    }

    private func shifted(_ grid: [UInt8], x: Int, y: Int) -> [UInt8] {
        var result = Array(repeating: UInt8.zero, count: grid.count)
        for outputY in 0 ..< height {
            for outputX in 0 ..< width {
                let sourceX = min(width - 1, max(0, outputX - x))
                let sourceY = min(height - 1, max(0, outputY - y))
                result[outputY * width + outputX] = grid[sourceY * width + sourceX]
            }
        }
        return result
    }

    private func features(_ grids: [[UInt8]]) -> [CutFrameFeature] {
        grids.enumerated().map { frame, grid in
            CutFrameFeature(
                frame: frame,
                presentationSeconds: Double(frame) / 30,
                meanLuma: Float(grid.reduce(0) { $0 + Int($1) }) / Float(max(1, grid.count * 255)),
                edgeEnergy: 0,
                lumaHistogram: Array(repeating: 0, count: 16),
                chromaHistogram: Array(repeating: 0, count: 16),
                spatialLuma: Array(repeating: 0, count: 64),
                detailLuma: grid,
                faceLuma: Array(repeating: 0, count: 1_728),
                verificationLumaHistogram: Array(repeating: 0, count: 16),
                verificationChromaHistogram: Array(repeating: 0, count: 16),
                verificationEdgeEnergy: 0,
                centralSkinRatio: 0,
                subjectCenterX: 0.5,
                subjectCenterY: 0.5,
                subjectSpreadX: 0,
                subjectSpreadY: 0
            )
        }
    }
}
