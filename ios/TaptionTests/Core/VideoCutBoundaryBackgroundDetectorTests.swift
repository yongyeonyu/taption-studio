import XCTest
@testable import Taption

final class VideoCutBoundaryBackgroundDetectorTests: XCTestCase {
    func testPolicyDetectsAbruptLumaHistogramAndEdgeCut() {
        let samples = [
            sample(frame: 0, luma: 0.12, edge: 0.08, bucket: 1),
            sample(frame: 30, luma: 0.13, edge: 0.08, bucket: 1),
            sample(frame: 60, luma: 0.84, edge: 0.32, bucket: 6),
            sample(frame: 90, luma: 0.85, edge: 0.31, bucket: 6),
            sample(frame: 120, luma: 0.86, edge: 0.30, bucket: 6)
        ]

        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 150,
            minimumDistanceFrames: 12
        )

        XCTAssertEqual(frames, [60])
    }

    func testPolicyIgnoresGradualLumaRamp() {
        let samples = [
            sample(frame: 0, luma: 0.10, edge: 0.08, bucket: 1),
            sample(frame: 30, luma: 0.16, edge: 0.09, bucket: 1),
            sample(frame: 60, luma: 0.22, edge: 0.10, bucket: 2),
            sample(frame: 90, luma: 0.28, edge: 0.11, bucket: 2),
            sample(frame: 120, luma: 0.34, edge: 0.12, bucket: 3)
        ]

        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 150,
            minimumDistanceFrames: 12
        )

        XCTAssertEqual(frames, [])
    }

    func testPolicyKeepsStrongestCandidateWithinMinimumDistance() {
        let samples = [
            sample(frame: 0, luma: 0.12, edge: 0.08, bucket: 1),
            sample(frame: 30, luma: 0.84, edge: 0.28, bucket: 6),
            sample(frame: 36, luma: 0.10, edge: 0.10, bucket: 1),
            sample(frame: 90, luma: 0.11, edge: 0.11, bucket: 1)
        ]

        let frames = VideoCutBoundaryDetectionPolicy.detectedFrames(
            from: samples,
            totalFrames: 120,
            minimumDistanceFrames: 12
        )

        XCTAssertEqual(frames.count, 1)
        XCTAssertTrue([30, 36].contains(frames[0]))
    }

    private func sample(
        frame: Int,
        luma: Double,
        edge: Double,
        bucket: Int
    ) -> VideoCutBoundaryDetectionSample {
        var histogram = [Double](repeating: 0, count: 8)
        histogram[bucket] = 1
        return VideoCutBoundaryDetectionSample(
            frame: frame,
            luma: luma,
            edge: edge,
            lumaHistogram: histogram
        )
    }
}
