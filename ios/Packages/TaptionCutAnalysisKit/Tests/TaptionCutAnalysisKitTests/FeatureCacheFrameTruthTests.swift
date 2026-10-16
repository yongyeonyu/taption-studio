import CoreVideo
import XCTest
@_spi(Tuning) @testable import TaptionCutAnalysisKit

final class FeatureCacheFrameTruthTests: XCTestCase {
    func testFrameIndexQuantizationFailsClosedBeforeIntegerOverflow() throws {
        XCTAssertEqual(
            try CutAnalysisFeatureDecoder.estimatedFrameCount(
                durationSeconds: 3,
                sourceFPS: 60_000.0 / 1_001.0
            ),
            180
        )
        XCTAssertEqual(
            try CutAnalysisFeatureDecoder.quantizedFrame(
                relativeTime: 1_001.0 * 90 / 60_000.0,
                sourceFPS: 60_000.0 / 1_001.0
            ),
            90
        )
        XCTAssertThrowsError(
            try CutAnalysisFeatureDecoder.estimatedFrameCount(
                durationSeconds: .greatestFiniteMagnitude,
                sourceFPS: 240
            )
        )
        XCTAssertThrowsError(
            try CutAnalysisFeatureDecoder.quantizedFrame(
                relativeTime: .greatestFiniteMagnitude,
                sourceFPS: 240
            )
        )
    }

    func testTrackedSubjectTieBreakIsDeterministic() {
        let left = (48 ... 51).map { (x: 58, y: $0) }
        let right = (48 ... 51).map { (x: 70, y: $0) }
        let input = Array(zip(left, right).flatMap { [$0.1, $0.0] }.reversed())

        for _ in 0 ..< 20 {
            let selected = CutFrameFeatureExtractor.trackedSubjectComponent(
                from: input,
                sampleWidth: 128,
                sampleHeight: 72
            )
            XCTAssertEqual(selected.count, left.count)
            XCTAssertTrue(selected.allSatisfy { $0.x == 58 })
        }
    }

    func testPendingSingletonFlushesFirstFrameExactlyOnce() throws {
        var pending = CutDecodedFramePending<String>()

        guard case .held = pending.ingest(frame: 4, value: "only") else {
            return XCTFail("the first decoded frame must remain pending")
        }
        let flushed = try XCTUnwrap(pending.flush())
        XCTAssertEqual(flushed.frame, 4)
        XCTAssertEqual(flushed.value, "only")
        XCTAssertEqual(flushed.missingFrameCountBefore, 0)
        XCTAssertNil(pending.flush())
    }

    func testDuplicatePTSLastSampleWinsWithoutChangingGapOrFlowOrder() throws {
        var pending = CutDecodedFramePending<String>()

        guard case .held = pending.ingest(frame: 4, value: "first-4") else {
            return XCTFail("expected the first frame to be held")
        }
        guard case .replaced = pending.ingest(frame: 4, value: "last-4") else {
            return XCTFail("expected duplicate PTS replacement")
        }
        let firstCommitted: CutDecodedFramePending<String>.Entry
        switch pending.ingest(frame: 7, value: "first-7") {
        case let .committed(entry):
            firstCommitted = entry
        default:
            return XCTFail("a distinct PTS must commit its predecessor")
        }
        XCTAssertEqual(firstCommitted.frame, 4)
        XCTAssertEqual(firstCommitted.value, "last-4")
        XCTAssertEqual(firstCommitted.missingFrameCountBefore, 0)
        XCTAssertEqual(pending.pending?.missingFrameCountBefore, 2)

        guard case .replaced = pending.ingest(frame: 7, value: "last-7") else {
            return XCTFail("expected the last sample at a duplicate PTS to win")
        }
        guard case .ignoredOutOfOrder = pending.ingest(frame: 6, value: "late-6") else {
            return XCTFail("an out-of-order PTS must not disturb pending truth")
        }
        XCTAssertEqual(pending.pending?.frame, 7)
        XCTAssertEqual(pending.pending?.value, "last-7")
        XCTAssertEqual(pending.pending?.missingFrameCountBefore, 2)

        let secondCommitted: CutDecodedFramePending<String>.Entry
        switch pending.ingest(frame: 8, value: "last-8") {
        case let .committed(entry):
            secondCommitted = entry
        default:
            return XCTFail("the next distinct PTS must commit the pending winner")
        }
        XCTAssertEqual(secondCommitted.frame, 7)
        XCTAssertEqual(secondCommitted.value, "last-7")
        XCTAssertEqual(secondCommitted.missingFrameCountBefore, 2)

        let finalCommitted = try XCTUnwrap(pending.flush())
        XCTAssertEqual(finalCommitted.frame, 8)
        XCTAssertEqual(finalCommitted.value, "last-8")
        XCTAssertEqual(finalCommitted.missingFrameCountBefore, 0)
        XCTAssertNil(pending.flush())
    }

    func testColdFeaturePlanCostGrowsAndSharedTuneMatchesPlusTen() throws {
        // The sealed v1.3.4 plan grew an unread verification lattice with the
        // level; v1.4.0 removes it at every level (CUT015E).
        let legacyPlans = CutAnalysisLevel.allCases.map {
            CutFeaturePlan(level: $0, options: .legacyV134)
        }
        let sampleCounts = legacyPlans.map { $0.verificationWidth * $0.verificationHeight }
        for pair in zip(sampleCounts, sampleCounts.dropFirst()) {
            XCTAssertLessThan(pair.0, pair.1)
        }
        XCTAssertEqual(legacyPlans.last?.verificationWidth, 256)
        XCTAssertEqual(legacyPlans.last?.verificationHeight, 144)
        let plans = CutAnalysisLevel.allCases.map { CutFeaturePlan(level: $0) }
        XCTAssertTrue(plans.allSatisfy { $0.verificationWidth == 0 && $0.verificationHeight == 0 })

        let minusTen = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -10).map { CutFeaturePlan(level: $0) }
        )
        XCTAssertTrue(minusTen.includesChroma)
        XCTAssertFalse(minusTen.includesDetail)
        XCTAssertFalse(minusTen.includesMotionTracking)
        XCTAssertFalse(minusTen.includesSkinCandidate)

        let minusThree = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -3).map { CutFeaturePlan(level: $0) }
        )
        XCTAssertFalse(minusThree.includesDetail)
        XCTAssertFalse(minusThree.includesMotionTracking)
        XCTAssertFalse(minusThree.includesSkinCandidate)

        let minusTwo = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -2).map { CutFeaturePlan(level: $0) }
        )
        XCTAssertFalse(minusTwo.includesDetail)
        XCTAssertTrue(minusTwo.includesMotionTracking)
        XCTAssertTrue(minusTwo.includesSkinCandidate)

        let minusOne = try XCTUnwrap(
            CutAnalysisLevel(rawValue: -1).map { CutFeaturePlan(level: $0) }
        )
        XCTAssertTrue(minusOne.includesDetail)
        XCTAssertTrue(minusOne.includesMotionTracking)
        XCTAssertTrue(minusOne.includesSkinCandidate)

        let plusTen = try XCTUnwrap(plans.last)
        let sharedTune = CutFeaturePlan(level: nil)
        XCTAssertEqual(sharedTune.sampleWidth, plusTen.sampleWidth)
        XCTAssertEqual(sharedTune.sampleHeight, plusTen.sampleHeight)
        XCTAssertEqual(sharedTune.verificationWidth, plusTen.verificationWidth)
        XCTAssertEqual(sharedTune.verificationHeight, plusTen.verificationHeight)
        XCTAssertEqual(sharedTune.includesChroma, plusTen.includesChroma)
        XCTAssertEqual(sharedTune.includesDetail, plusTen.includesDetail)
        XCTAssertEqual(sharedTune.includesMotionTracking, plusTen.includesMotionTracking)
        XCTAssertEqual(sharedTune.includesSkinCandidate, plusTen.includesSkinCandidate)
    }

    func testSamplingLayoutMatchesScalarCoordinatesForEveryOrientationAndStride() {
        for orientation in [
            CutFrameOrientation.up,
            .right,
            .down,
            .left,
        ] {
            for highPrecisionTracking in [false, true] {
                let key = CutFrameSamplingLayoutKey(
                    pixelFormat: 0,
                    width: 11,
                    height: 7,
                    uvWidth: 6,
                    uvHeight: 4,
                    yStride: 16,
                    uvStride: 16,
                    orientation: orientation,
                    sampleWidth: 5,
                    sampleHeight: 4,
                    verificationWidth: 7,
                    verificationHeight: 5,
                    includesDetail: true,
                    includesMotionTracking: true,
                    includesSkinCandidate: highPrecisionTracking
                )
                let layout = CutFrameSamplingLayout(key: key)

                for sampleY in 0 ..< key.sampleHeight {
                    for sampleX in 0 ..< key.sampleWidth {
                        let index = sampleY * key.sampleWidth + sampleX
                        let coordinate = orientation.sourceCoordinate(
                            sampleX: sampleX,
                            sampleY: sampleY,
                            sampleWidth: key.sampleWidth,
                            sampleHeight: key.sampleHeight,
                            width: key.width,
                            height: key.height
                        )
                        XCTAssertEqual(
                            layout.canonicalYOffsets[index],
                            coordinate.1 * key.yStride + coordinate.0
                        )
                        XCTAssertEqual(
                            layout.canonicalUVOffsets[index],
                            min(key.uvHeight - 1, coordinate.1 / 2) * key.uvStride
                                + min(key.uvWidth - 1, coordinate.0 / 2) * 2
                        )
                    }
                }

                for sampleY in 0 ..< key.verificationHeight {
                    for sampleX in 0 ..< key.verificationWidth {
                        let index = sampleY * key.verificationWidth + sampleX
                        let coordinate = orientation.sourceCoordinate(
                            sampleX: sampleX,
                            sampleY: sampleY,
                            sampleWidth: key.verificationWidth,
                            sampleHeight: key.verificationHeight,
                            width: key.width,
                            height: key.height
                        )
                        XCTAssertEqual(
                            layout.verificationYOffsets[index],
                            coordinate.1 * key.yStride + coordinate.0
                        )
                        XCTAssertEqual(
                            layout.verificationUVOffsets[index],
                            min(key.uvHeight - 1, coordinate.1 / 2) * key.uvStride
                                + min(key.uvWidth - 1, coordinate.0 / 2) * 2
                        )
                    }
                }

                XCTAssertEqual(
                    layout.trackingUVOffsets.count,
                    layout.trackingEncodedPoints.count
                )
                for index in layout.trackingUVOffsets.indices {
                    let encoded = layout.trackingEncodedPoints[index]
                    let x = encoded % layout.trackingWidth
                    let y = encoded / layout.trackingWidth
                    let coordinate = orientation.sourceCoordinate(
                        sampleX: x,
                        sampleY: y,
                        sampleWidth: layout.trackingWidth,
                        sampleHeight: layout.trackingHeight,
                        width: key.width,
                        height: key.height
                    )
                    XCTAssertEqual(
                        layout.trackingUVOffsets[index],
                        min(key.uvHeight - 1, coordinate.1 / 2) * key.uvStride
                            + min(key.uvWidth - 1, coordinate.0 / 2) * 2
                    )
                }
            }
        }
    }

    func testPaddedNV12ExtractionMatchesIndependentScalarReference() throws {
        for orientation in [
            CutFrameOrientation.up,
            .right,
            .down,
            .left,
        ] {
            let previousBuffer = try makePaddedNV12Buffer(seed: 3, orientation: orientation)
            let currentBuffer = try makePaddedNV12Buffer(seed: 47, orientation: orientation)
            XCTAssertGreaterThan(
                CVPixelBufferGetBytesPerRowOfPlane(previousBuffer, 0),
                CVPixelBufferGetWidthOfPlane(previousBuffer, 0)
            )
            XCTAssertGreaterThan(
                CVPixelBufferGetBytesPerRowOfPlane(previousBuffer, 1),
                CVPixelBufferGetWidthOfPlane(previousBuffer, 1) * 2
            )
            for (rawLevel, options) in [
                (-10, CutAnalysisEngineOptions.shipping),
                (-1, .shipping),
                (10, .shipping),
                (10, .legacyV134),
            ] {
                let level = try XCTUnwrap(CutAnalysisLevel(rawValue: rawLevel))
                let plan = CutFeaturePlan(level: level, options: options)
                var layout: CutFrameSamplingLayout?
                let optimizedPrevious = try CutFrameFeatureExtractor.extract(
                    pixelBuffer: previousBuffer,
                    frame: 0,
                    presentationSeconds: 0,
                    orientation: orientation,
                    plan: plan,
                    samplingLayout: &layout
                )
                let optimizedCurrent = try CutFrameFeatureExtractor.extract(
                    pixelBuffer: currentBuffer,
                    frame: 1,
                    presentationSeconds: 1.0 / 60,
                    orientation: orientation,
                    plan: plan,
                    samplingLayout: &layout
                )
                let scalarPrevious = try scalarFeature(
                    pixelBuffer: previousBuffer,
                    frame: 0,
                    presentationSeconds: 0,
                    orientation: orientation,
                    plan: plan
                )
                let scalarCurrent = try scalarFeature(
                    pixelBuffer: currentBuffer,
                    frame: 1,
                    presentationSeconds: 1.0 / 60,
                    orientation: orientation,
                    plan: plan
                )

                assertFeaturesEqual(optimizedPrevious, scalarPrevious)
                assertFeaturesEqual(optimizedCurrent, scalarCurrent)
                if plan.includesMotionTracking {
                    XCTAssertGreaterThan(optimizedCurrent.subjectCenterX, 0)
                    XCTAssertGreaterThan(optimizedCurrent.subjectCenterY, 0)
                    XCTAssertGreaterThan(optimizedCurrent.subjectSpreadX, 0)
                    XCTAssertGreaterThan(optimizedCurrent.subjectSpreadY, 0)
                }
                if plan.includesSkinCandidate {
                    XCTAssertTrue(optimizedCurrent.faceLuma.contains { $0 != 0 })
                }
                XCTAssertEqual(
                    try diagnostics(for: [optimizedPrevious, optimizedCurrent]),
                    try diagnostics(for: [scalarPrevious, scalarCurrent]),
                    "orientation \(orientation), level \(rawLevel)"
                )
            }
        }
    }

    private func makePaddedNV12Buffer(
        seed: Int,
        orientation: CutFrameOrientation
    ) throws -> CVPixelBuffer {
        var optionalBuffer: CVPixelBuffer?
        let attributes: [String: Any] = [
            kCVPixelBufferBytesPerRowAlignmentKey as String: 64,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:],
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            318,
            178,
            kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            attributes as CFDictionary,
            &optionalBuffer
        )
        guard status == kCVReturnSuccess, let buffer = optionalBuffer else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let yBaseAddress = CVPixelBufferGetBaseAddressOfPlane(buffer, 0),
              let uvBaseAddress = CVPixelBufferGetBaseAddressOfPlane(buffer, 1) else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let uvWidth = CVPixelBufferGetWidthOfPlane(buffer, 1)
        let uvHeight = CVPixelBufferGetHeightOfPlane(buffer, 1)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 1)
        let yBytes = yBaseAddress.assumingMemoryBound(to: UInt8.self)
        let uvBytes = uvBaseAddress.assumingMemoryBound(to: UInt8.self)
        for y in 0 ..< height {
            let row = yBytes.advanced(by: y * yStride)
            row.initialize(repeating: 0xE7, count: yStride)
            for x in 0 ..< width {
                row[x] = UInt8(16 + (x * 13 + y * 29 + seed * 7) % 220)
            }
        }
        for y in 0 ..< uvHeight {
            let row = uvBytes.advanced(by: y * uvStride)
            row.initialize(repeating: 0xD3, count: uvStride)
            for x in 0 ..< uvWidth {
                row[x * 2] = UInt8(40 + (x * 11 + y * 7 + seed) % 20)
                row[x * 2 + 1] = UInt8(90 + (x * 5 + y * 13 + seed) % 30)
            }
        }
        for trackingY in 96 ... 107 {
            for trackingX in 123 ... 132 {
                let coordinate = scalarCoordinate(
                    orientation: orientation,
                    sampleX: trackingX,
                    sampleY: trackingY,
                    sampleWidth: 256,
                    sampleHeight: 144,
                    width: width,
                    height: height
                )
                let uvX = min(uvWidth - 1, coordinate.x / 2)
                let uvY = min(uvHeight - 1, coordinate.y / 2)
                let offset = uvY * uvStride + uvX * 2
                uvBytes[offset] = 90
                uvBytes[offset + 1] = 180
            }
        }
        return buffer
    }

    private func scalarFeature(
        pixelBuffer: CVPixelBuffer,
        frame: Int,
        presentationSeconds: Double,
        orientation: CutFrameOrientation,
        plan: CutFeaturePlan
    ) throws -> CutFrameFeature {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let yBaseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0),
              let uvBaseAddress = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1) else {
            throw CutAnalysisError.unsupportedPixelBuffer
        }
        let width = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let height = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let uvWidth = CVPixelBufferGetWidthOfPlane(pixelBuffer, 1)
        let uvHeight = CVPixelBufferGetHeightOfPlane(pixelBuffer, 1)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)
        let yBytes = yBaseAddress.assumingMemoryBound(to: UInt8.self)
        let uvBytes = uvBaseAddress.assumingMemoryBound(to: UInt8.self)
        let spatialSide = CutFrameFeatureExtractor.spatialSide
        let detailWidth = CutFrameFeatureExtractor.detailWidth
        let detailHeight = CutFrameFeatureExtractor.detailHeight
        var lumaHistogram = Array(repeating: Float.zero, count: 16)
        var chromaHistogram = Array(repeating: Float.zero, count: 16)
        var spatialSums = Array(repeating: Float.zero, count: spatialSide * spatialSide)
        var spatialCounts = Array(repeating: Int.zero, count: spatialSide * spatialSide)
        var detailSums = plan.includesDetail
            ? Array(repeating: Float.zero, count: detailWidth * detailHeight)
            : []
        var detailCounts = plan.includesDetail
            ? Array(repeating: Int.zero, count: detailWidth * detailHeight)
            : []
        var previousRow = Array(repeating: Float.zero, count: plan.sampleWidth)
        var totalLuma: Float = 0
        var totalEdge: Float = 0
        var edgeCount = 0
        var centralSamples = 0
        var centralSkinSamples = 0
        for sampleY in 0 ..< plan.sampleHeight {
            var previousLuma: Float = 0
            for sampleX in 0 ..< plan.sampleWidth {
                let coordinate = scalarCoordinate(
                    orientation: orientation,
                    sampleX: sampleX,
                    sampleY: sampleY,
                    sampleWidth: plan.sampleWidth,
                    sampleHeight: plan.sampleHeight,
                    width: width,
                    height: height
                )
                let luma = min(
                    1,
                    max(0, (Float(yBytes[coordinate.y * yStride + coordinate.x]) - 16) / 219)
                )
                totalLuma += luma
                lumaHistogram[min(15, Int(luma * 16))] += 1
                let spatialX = min(spatialSide - 1, sampleX * spatialSide / plan.sampleWidth)
                let spatialY = min(spatialSide - 1, sampleY * spatialSide / plan.sampleHeight)
                let spatialIndex = spatialY * spatialSide + spatialX
                spatialSums[spatialIndex] += luma
                spatialCounts[spatialIndex] += 1
                if plan.includesDetail {
                    let detailX = min(
                        detailWidth - 1,
                        sampleX * detailWidth / plan.sampleWidth
                    )
                    let detailY = min(
                        detailHeight - 1,
                        sampleY * detailHeight / plan.sampleHeight
                    )
                    let detailIndex = detailY * detailWidth + detailX
                    detailSums[detailIndex] += luma
                    detailCounts[detailIndex] += 1
                }
                if sampleX > 0 {
                    totalEdge += abs(luma - previousLuma)
                    edgeCount += 1
                }
                if sampleY > 0 {
                    totalEdge += abs(luma - previousRow[sampleX])
                    edgeCount += 1
                }
                previousLuma = luma
                previousRow[sampleX] = luma
                let uvX = min(uvWidth - 1, coordinate.x / 2)
                let uvY = min(uvHeight - 1, coordinate.y / 2)
                let uvOffset = uvY * uvStride + uvX * 2
                let cb = uvBytes[uvOffset]
                let cr = uvBytes[uvOffset + 1]
                chromaHistogram[min(7, Int(cb) * 8 / 256)] += 1
                chromaHistogram[8 + min(7, Int(cr) * 8 / 256)] += 1
                if plan.includesMotionTracking,
                   sampleX >= plan.sampleWidth / 4,
                   sampleX < plan.sampleWidth * 3 / 4,
                   sampleY >= plan.sampleHeight / 5,
                   sampleY < plan.sampleHeight * 4 / 5 {
                    centralSamples += 1
                    if (70 ... 130).contains(cb),
                       (130 ... 180).contains(cr),
                       cr > cb {
                        centralSkinSamples += 1
                    }
                }
            }
        }
        let sampleCount = Float(plan.sampleWidth * plan.sampleHeight)
        for index in lumaHistogram.indices { lumaHistogram[index] /= sampleCount }
        for index in chromaHistogram.indices { chromaHistogram[index] /= sampleCount }
        let spatialLuma = spatialSums.indices.map { index in
            spatialSums[index] / Float(max(1, spatialCounts[index]))
        }
        let detailLuma = detailSums.indices.map { index in
            UInt8(clamping: Int(
                (detailSums[index] / Float(max(1, detailCounts[index])) * 255).rounded()
            ))
        }
        let verification = scalarVerification(
            yBytes: yBytes,
            yStride: yStride,
            uvBytes: uvBytes,
            uvStride: uvStride,
            uvWidth: uvWidth,
            uvHeight: uvHeight,
            width: width,
            height: height,
            orientation: orientation,
            sampleWidth: plan.verificationWidth,
            sampleHeight: plan.verificationHeight
        )
        let trackingGrid = scalarTrackingGrid(
            uvBytes: uvBytes,
            uvStride: uvStride,
            uvWidth: uvWidth,
            uvHeight: uvHeight,
            width: width,
            height: height,
            orientation: orientation,
            highPrecision: plan.includesSkinCandidate,
            enabled: plan.includesMotionTracking
        )
        let trackedSubjectPoints = scalarTrackedSubjectComponent(
            from: trackingGrid.points,
            sampleWidth: trackingGrid.width,
            sampleHeight: trackingGrid.height
        )
        let subjectGeometry = scalarSubjectGeometry(
            points: trackedSubjectPoints,
            sampleWidth: trackingGrid.width,
            sampleHeight: trackingGrid.height
        )
        let faceLuma = plan.includesSkinCandidate
            ? scalarFaceLuma(
                yBytes: yBytes,
                yStride: yStride,
                width: width,
                height: height,
                orientation: orientation,
                sampleWidth: trackingGrid.width,
                sampleHeight: trackingGrid.height,
                points: trackedSubjectPoints
            )
            : []
        return CutFrameFeature(
            frame: frame,
            presentationSeconds: presentationSeconds,
            meanLuma: totalLuma / sampleCount,
            edgeEnergy: edgeCount > 0 ? totalEdge / Float(edgeCount) : 0,
            lumaHistogram: lumaHistogram,
            chromaHistogram: chromaHistogram,
            spatialLuma: spatialLuma,
            detailLuma: detailLuma,
            faceLuma: faceLuma,
            verificationLumaHistogram: verification.lumaHistogram,
            verificationChromaHistogram: verification.chromaHistogram,
            verificationEdgeEnergy: verification.edgeEnergy,
            centralSkinRatio: centralSamples > 0
                ? Float(centralSkinSamples) / Float(centralSamples)
                : 0,
            subjectCenterX: subjectGeometry.centerX,
            subjectCenterY: subjectGeometry.centerY,
            subjectSpreadX: subjectGeometry.spreadX,
            subjectSpreadY: subjectGeometry.spreadY
        )
    }

    private func scalarTrackingGrid(
        uvBytes: UnsafePointer<UInt8>,
        uvStride: Int,
        uvWidth: Int,
        uvHeight: Int,
        width: Int,
        height: Int,
        orientation: CutFrameOrientation,
        highPrecision: Bool,
        enabled: Bool
    ) -> (width: Int, height: Int, points: [(x: Int, y: Int)]) {
        guard enabled else { return (0, 0, []) }
        let sampleWidth = highPrecision ? 256 : 128
        let sampleHeight = highPrecision ? 144 : 72
        var points: [(x: Int, y: Int)] = []
        for sampleY in sampleHeight * 9 / 20 ..< sampleHeight * 17 / 20 {
            for sampleX in sampleWidth / 4 ..< sampleWidth * 3 / 4 {
                let coordinate = scalarCoordinate(
                    orientation: orientation,
                    sampleX: sampleX,
                    sampleY: sampleY,
                    sampleWidth: sampleWidth,
                    sampleHeight: sampleHeight,
                    width: width,
                    height: height
                )
                let uvX = min(uvWidth - 1, coordinate.x / 2)
                let uvY = min(uvHeight - 1, coordinate.y / 2)
                let offset = uvY * uvStride + uvX * 2
                if uvBytes[offset + 1] >= 174, uvBytes[offset] <= 120 {
                    points.append((sampleX, sampleY))
                }
            }
        }
        return (sampleWidth, sampleHeight, points)
    }

    private func scalarTrackedSubjectComponent(
        from foregroundPoints: [(x: Int, y: Int)],
        sampleWidth: Int,
        sampleHeight: Int
    ) -> [(x: Int, y: Int)] {
        guard !foregroundPoints.isEmpty else { return [] }
        var remaining = Set(foregroundPoints.map { $0.y * sampleWidth + $0.x })
        var components: [[(x: Int, y: Int)]] = []
        while let seed = remaining.min() {
            remaining.remove(seed)
            var queue = [seed]
            var cursor = 0
            var component: [(x: Int, y: Int)] = []
            while cursor < queue.count {
                let encoded = queue[cursor]
                cursor += 1
                let x = encoded % sampleWidth
                let y = encoded / sampleWidth
                component.append((x, y))
                for deltaY in -1 ... 1 {
                    for deltaX in -1 ... 1 where deltaX != 0 || deltaY != 0 {
                        let neighborX = x + deltaX
                        let neighborY = y + deltaY
                        guard neighborX >= 0, neighborX < sampleWidth,
                              neighborY >= 0, neighborY < sampleHeight else { continue }
                        let neighbor = neighborY * sampleWidth + neighborX
                        if remaining.remove(neighbor) != nil {
                            queue.append(neighbor)
                        }
                    }
                }
            }
            components.append(component)
        }

        let maximumWidth = max(4, sampleWidth / 16)
        let maximumHeight = max(5, sampleHeight / 7)
        return components.compactMap { component
            -> (points: [(x: Int, y: Int)], score: Double, key: Int)? in
            guard component.count >= 3 else { return nil }
            let xs = component.map(\.x)
            let ys = component.map(\.y)
            guard let minimumX = xs.min(), let maximumX = xs.max(),
                  let minimumY = ys.min(), let maximumY = ys.max() else { return nil }
            let width = maximumX - minimumX + 1
            let height = maximumY - minimumY + 1
            guard width <= maximumWidth, height <= maximumHeight,
                  height >= 4,
                  Double(width) / Double(max(1, height)) >= 0.20,
                  Double(width) / Double(max(1, height)) <= 1.35 else { return nil }
            let centerX = Double(xs.reduce(0, +)) / Double(xs.count)
            let centerY = Double(ys.reduce(0, +)) / Double(ys.count)
            guard centerX >= Double(sampleWidth) * 0.38,
                  centerX <= Double(sampleWidth) * 0.62,
                  centerY >= Double(sampleHeight) * 0.54,
                  centerY <= Double(sampleHeight) * 0.82 else { return nil }
            let centerDistance = abs(centerX / Double(sampleWidth) - 0.5)
            let verticalDistance = abs(centerY / Double(sampleHeight) - 0.69)
            let fill = Double(component.count) / Double(width * height)
            let aspectDistance = abs(Double(width) / Double(height) - 0.55)
            let score = Double(component.count) * fill * 3
                - centerDistance * 12 - verticalDistance * 10 - aspectDistance * 8
            return (
                component,
                score,
                component.map { $0.y * sampleWidth + $0.x }.min() ?? 0
            )
        }.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.key < $1.key
        }.first?.points ?? []
    }

    private func scalarSubjectGeometry(
        points: [(x: Int, y: Int)],
        sampleWidth: Int,
        sampleHeight: Int
    ) -> (centerX: Float, centerY: Float, spreadX: Float, spreadY: Float) {
        guard points.count >= 2 else { return (0, 0, 0, 0) }
        let count = Float(points.count)
        let meanX = points.reduce(Float.zero) { $0 + Float($1.x) } / count
        let meanY = points.reduce(Float.zero) { $0 + Float($1.y) } / count
        let varianceX = points.reduce(Float.zero) {
            let delta = Float($1.x) - meanX
            return $0 + delta * delta
        } / count
        let varianceY = points.reduce(Float.zero) {
            let delta = Float($1.y) - meanY
            return $0 + delta * delta
        } / count
        return (
            meanX / Float(max(1, sampleWidth - 1)),
            meanY / Float(max(1, sampleHeight - 1)),
            sqrt(varianceX) / Float(max(1, sampleWidth - 1)),
            sqrt(varianceY) / Float(max(1, sampleHeight - 1))
        )
    }

    private func scalarFaceLuma(
        yBytes: UnsafePointer<UInt8>,
        yStride: Int,
        width: Int,
        height: Int,
        orientation: CutFrameOrientation,
        sampleWidth: Int,
        sampleHeight: Int,
        points: [(x: Int, y: Int)]
    ) -> [UInt8] {
        guard points.count >= 3, let minimumY = points.map(\.y).min() else {
            return Array(repeating: 0, count: 48 * 36)
        }
        let centerX = Double(points.reduce(0) { $0 + $1.x }) / Double(points.count)
        let centerY = Double(minimumY) - Double(sampleHeight) * 0.022
        let cropWidth = max(8.0, Double(sampleWidth) / 16.0)
        let cropHeight = max(7.0, Double(sampleHeight) / 12.0)
        var output: [UInt8] = []
        output.reserveCapacity(48 * 36)
        for faceY in 0 ..< 36 {
            let v = (Double(faceY) + 0.5) / 36 - 0.5
            let normalizedY = (centerY + v * cropHeight) / Double(max(1, sampleHeight - 1))
            for faceX in 0 ..< 48 {
                let u = (Double(faceX) + 0.5) / 48 - 0.5
                let normalizedX = (centerX + u * cropWidth) / Double(max(1, sampleWidth - 1))
                let coordinate = scalarCoordinate(
                    orientation: orientation,
                    normalizedX: normalizedX,
                    normalizedY: normalizedY,
                    width: width,
                    height: height
                )
                var total = 0
                for offsetY in -1 ... 0 {
                    let sourceY = min(height - 1, max(0, coordinate.y + offsetY))
                    for offsetX in -1 ... 0 {
                        let sourceX = min(width - 1, max(0, coordinate.x + offsetX))
                        total += Int(yBytes[sourceY * yStride + sourceX])
                    }
                }
                output.append(UInt8(clamping: total / 4))
            }
        }
        return output
    }

    private func scalarVerification(
        yBytes: UnsafePointer<UInt8>,
        yStride: Int,
        uvBytes: UnsafePointer<UInt8>,
        uvStride: Int,
        uvWidth: Int,
        uvHeight: Int,
        width: Int,
        height: Int,
        orientation: CutFrameOrientation,
        sampleWidth: Int,
        sampleHeight: Int
    ) -> (lumaHistogram: [Float], chromaHistogram: [Float], edgeEnergy: Float) {
        var lumaHistogram = Array(repeating: Float.zero, count: 16)
        var chromaHistogram = Array(repeating: Float.zero, count: 16)
        var previousRow = Array(repeating: Float.zero, count: sampleWidth)
        var edgeTotal: Float = 0
        var edgeCount = 0
        for sampleY in 0 ..< sampleHeight {
            var previousLuma: Float = 0
            for sampleX in 0 ..< sampleWidth {
                let coordinate = scalarCoordinate(
                    orientation: orientation,
                    sampleX: sampleX,
                    sampleY: sampleY,
                    sampleWidth: sampleWidth,
                    sampleHeight: sampleHeight,
                    width: width,
                    height: height
                )
                let luma = min(
                    1,
                    max(0, (Float(yBytes[coordinate.y * yStride + coordinate.x]) - 16) / 219)
                )
                lumaHistogram[min(15, Int(luma * 16))] += 1
                if sampleX > 0 {
                    edgeTotal += abs(luma - previousLuma)
                    edgeCount += 1
                }
                if sampleY > 0 {
                    edgeTotal += abs(luma - previousRow[sampleX])
                    edgeCount += 1
                }
                previousLuma = luma
                previousRow[sampleX] = luma
                let uvX = min(uvWidth - 1, coordinate.x / 2)
                let uvY = min(uvHeight - 1, coordinate.y / 2)
                let offset = uvY * uvStride + uvX * 2
                chromaHistogram[min(7, Int(uvBytes[offset]) * 8 / 256)] += 1
                chromaHistogram[8 + min(7, Int(uvBytes[offset + 1]) * 8 / 256)] += 1
            }
        }
        let sampleCount = Float(max(1, sampleWidth * sampleHeight))
        for index in lumaHistogram.indices { lumaHistogram[index] /= sampleCount }
        for index in chromaHistogram.indices { chromaHistogram[index] /= sampleCount }
        return (
            lumaHistogram,
            chromaHistogram,
            edgeCount > 0 ? edgeTotal / Float(edgeCount) : 0
        )
    }

    private func scalarCoordinate(
        orientation: CutFrameOrientation,
        sampleX: Int,
        sampleY: Int,
        sampleWidth: Int,
        sampleHeight: Int,
        width: Int,
        height: Int
    ) -> (x: Int, y: Int) {
        let u = Double(sampleX) / Double(max(1, sampleWidth - 1))
        let v = Double(sampleY) / Double(max(1, sampleHeight - 1))
        let coordinate: (Double, Double) = switch orientation {
        case .up: (u, v)
        case .right: (v, 1 - u)
        case .down: (1 - u, 1 - v)
        case .left: (1 - v, u)
        }
        return (
            min(width - 1, max(0, Int((coordinate.0 * Double(width - 1)).rounded()))),
            min(height - 1, max(0, Int((coordinate.1 * Double(height - 1)).rounded())))
        )
    }

    private func scalarCoordinate(
        orientation: CutFrameOrientation,
        normalizedX: Double,
        normalizedY: Double,
        width: Int,
        height: Int
    ) -> (x: Int, y: Int) {
        let u = min(1, max(0, normalizedX))
        let v = min(1, max(0, normalizedY))
        let coordinate: (Double, Double) = switch orientation {
        case .up: (u, v)
        case .right: (v, 1 - u)
        case .down: (1 - u, 1 - v)
        case .left: (1 - v, u)
        }
        return (
            min(width - 1, max(0, Int((coordinate.0 * Double(width - 1)).rounded()))),
            min(height - 1, max(0, Int((coordinate.1 * Double(height - 1)).rounded())))
        )
    }

    private func assertFeaturesEqual(
        _ actual: CutFrameFeature,
        _ expected: CutFrameFeature,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(actual.frame, expected.frame, file: file, line: line)
        XCTAssertEqual(
            actual.presentationSeconds,
            expected.presentationSeconds,
            file: file,
            line: line
        )
        XCTAssertEqual(actual.meanLuma, expected.meanLuma, file: file, line: line)
        XCTAssertEqual(actual.edgeEnergy, expected.edgeEnergy, file: file, line: line)
        XCTAssertEqual(actual.lumaHistogram, expected.lumaHistogram, file: file, line: line)
        XCTAssertEqual(actual.chromaHistogram, expected.chromaHistogram, file: file, line: line)
        XCTAssertEqual(actual.spatialLuma, expected.spatialLuma, file: file, line: line)
        XCTAssertEqual(actual.detailLuma, expected.detailLuma, file: file, line: line)
        XCTAssertEqual(actual.faceLuma, expected.faceLuma, file: file, line: line)
        XCTAssertEqual(
            actual.verificationLumaHistogram,
            expected.verificationLumaHistogram,
            file: file,
            line: line
        )
        XCTAssertEqual(
            actual.verificationChromaHistogram,
            expected.verificationChromaHistogram,
            file: file,
            line: line
        )
        XCTAssertEqual(
            actual.verificationEdgeEnergy,
            expected.verificationEdgeEnergy,
            file: file,
            line: line
        )
        XCTAssertEqual(actual.centralSkinRatio, expected.centralSkinRatio, file: file, line: line)
        XCTAssertEqual(actual.subjectCenterX, expected.subjectCenterX, file: file, line: line)
        XCTAssertEqual(actual.subjectCenterY, expected.subjectCenterY, file: file, line: line)
        XCTAssertEqual(actual.subjectSpreadX, expected.subjectSpreadX, file: file, line: line)
        XCTAssertEqual(actual.subjectSpreadY, expected.subjectSpreadY, file: file, line: line)
    }

    private func diagnostics(
        for frames: [CutFrameFeature]
    ) throws -> [CutAnalysisTransitionDiagnostic] {
        let cache = CutAnalysisFeatureCache(
            sourceFPS: 60,
            totalFrames: frames.count,
            durationSeconds: Double(frames.count) / 60,
            decodeSeconds: 0,
            featureExtractionSeconds: 0,
            preparedLevel: nil,
            frames: frames
        )
        return try CutBoundaryDetector.transitionDiagnostics(
            cache: cache,
            includesGradualTransitions: false,
            cancellationToken: CutAnalysisCancellationToken()
        )
    }
}
