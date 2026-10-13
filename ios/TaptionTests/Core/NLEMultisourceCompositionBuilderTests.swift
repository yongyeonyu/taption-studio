import AVFoundation
import CoreVideo
import TaptionCoreEngine
import XCTest
@testable import Taption

final class NLEMultisourceCompositionBuilderTests: XCTestCase {
    func testRenderPlanOwnsABPlacementProjectionAndOutputLength() {
        let first = mappedClip(
            id: "plan_left",
            sourceURL: URL(fileURLWithPath: "/tmp/plan-left.mov"),
            displayName: "plan-left.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let second = mappedClip(
            id: "plan_right",
            sourceURL: URL(fileURLWithPath: "/tmp/plan-right.mov"),
            displayName: "plan-right.mov",
            order: 1,
            timelineStartFrame: 30,
            timelineEndFrame: 60,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let transition = NLEClipTransition(
            leftClipID: first.id,
            rightClipID: second.id,
            durationFrames: 10
        )

        let plan = NLEMultisourceTransitionRenderPlanner.makePlan(
            clips: [first, second],
            transitions: [transition],
            timelineFPS: 30,
            minimumTimelineFrames: 70
        )

        XCTAssertEqual(plan.timelineFPS, 30)
        XCTAssertEqual(plan.placements.map(\.lane), [0, 1])
        XCTAssertEqual(
            plan.placements.map(\.timelineStartFrame),
            [0, 20]
        )
        XCTAssertEqual(plan.projection.totalFrames, 50)
        XCTAssertEqual(plan.outputTotalFrames, 70)
    }

    func testSuppliedRenderPlanRejectsChangedTransitionInputs() async throws {
        let first = mappedClip(
            id: "stale_left",
            sourceURL: URL(fileURLWithPath: "/tmp/stale-left.mov"),
            displayName: "stale-left.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let second = mappedClip(
            id: "stale_right",
            sourceURL: URL(fileURLWithPath: "/tmp/stale-right.mov"),
            displayName: "stale-right.mov",
            order: 1,
            timelineStartFrame: 30,
            timelineEndFrame: 60,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let transition = NLEClipTransition(
            leftClipID: first.id,
            rightClipID: second.id,
            durationFrames: 10
        )
        let stalePlan = NLEMultisourceTransitionRenderPlanner.makePlan(
            clips: [first, second],
            transitions: [transition],
            timelineFPS: 30
        )

        do {
            _ = try await NLEMultisourceCompositionBuilder.buildProduct(
                clips: [first, second],
                transitions: [transition.replacing(durationFrames: 12)],
                assetForClip: { _ in
                    XCTFail("A stale plan must fail before loading an asset.")
                    return AVURLAsset(url: URL(fileURLWithPath: "/tmp/unreachable.mov"))
                },
                timelineFPS: 30,
                renderPlan: stalePlan
            )
            XCTFail("Expected stale render-plan rejection.")
        } catch let error as NLEMultisourceCompositionBuilder.BuildError {
            XCTAssertEqual(error, .staleRenderPlan)
        }
    }

    func testRenderPlanUsesCanonicalFillerMinimumForMatching() {
        let filler = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: 30,
                endFrame: 80,
                fps: 30,
                canvasWidth: 640,
                canvasHeight: 360
            )
        ])
        let plan = NLEMultisourceTransitionRenderPlanner.makePlan(
            clips: [],
            timelineFillerState: filler,
            transitions: [],
            timelineFPS: 30,
            minimumTimelineFrames: 10
        )

        XCTAssertEqual(plan.minimumTimelineFrames, 80)
        XCTAssertEqual(plan.outputTotalFrames, 80)
        XCTAssertTrue(plan.matchesInputs(
            clips: [],
            timelineFillerState: filler,
            transitions: [],
            timelineFPS: 30,
            minimumTimelineFrames: 10
        ))
    }

    func testDissolveVideoWeightsUseExactDiscreteFrameEndpoints() {
        for duration in [2, 4, 5, 10, 17] {
            let first = NLEMultisourceCompositionBuilder.transitionVideoWeights(
                kind: .dissolve,
                frameOffset: 0,
                durationFrames: duration
            )
            let last = NLEMultisourceCompositionBuilder.transitionVideoWeights(
                kind: .dissolve,
                frameOffset: duration - 1,
                durationFrames: duration
            )
            XCTAssertEqual(first.left, 1, accuracy: 0.000_001)
            XCTAssertEqual(first.right, 0, accuracy: 0.000_001)
            XCTAssertEqual(last.left, 0, accuracy: 0.000_001)
            XCTAssertEqual(last.right, 1, accuracy: 0.000_001)
        }

        let oddMiddle = NLEMultisourceCompositionBuilder.transitionVideoWeights(
            kind: .dissolve,
            frameOffset: 2,
            durationFrames: 5
        )
        XCTAssertEqual(oddMiddle.left, 0.5, accuracy: 0.000_001)
        XCTAssertEqual(oddMiddle.right, 0.5, accuracy: 0.000_001)

        let legacySingleFrame = NLEMultisourceCompositionBuilder.transitionVideoWeights(
            kind: .dissolve,
            frameOffset: 0,
            durationFrames: 1
        )
        XCTAssertEqual(legacySingleFrame.left, 0.5, accuracy: 0.000_001)
        XCTAssertEqual(legacySingleFrame.right, 0.5, accuracy: 0.000_001)

        let unknown = NLEClipTransition.Kind(rawValue: "futureWipe")!
        let beforeCut = NLEMultisourceCompositionBuilder.transitionVideoWeights(
            kind: unknown,
            frameOffset: 4,
            durationFrames: 10
        )
        let afterCut = NLEMultisourceCompositionBuilder.transitionVideoWeights(
            kind: unknown,
            frameOffset: 5,
            durationFrames: 10
        )
        XCTAssertEqual(beforeCut.left, 1)
        XCTAssertEqual(beforeCut.right, 0)
        XCTAssertEqual(afterCut.left, 0)
        XCTAssertEqual(afterCut.right, 1)
    }

    func testBuilderFrameWeightsMatchPackageTransitionDispatch() {
        let effect = NLETransitionEffectDispatch.renderingDefinition(for: .dissolve)
        for duration in [1, 2, 5, 10] {
            for offset in -1...(duration + 1) {
                let expected = NLETransitionEffectDispatch.framePlan(
                    effect: effect,
                    audioMode: .none,
                    frameOffset: offset,
                    durationFrames: duration
                )
                let actual = NLEMultisourceCompositionBuilder.transitionVideoWeights(
                    kind: .dissolve,
                    frameOffset: offset,
                    durationFrames: duration
                )
                XCTAssertEqual(actual.left, Float(expected.leftVideoOpacity), accuracy: 0.000_001)
                XCTAssertEqual(actual.right, Float(expected.rightVideoOpacity), accuracy: 0.000_001)
            }
        }
    }

    func testEqualPowerEnvelopeKeepsUnitPowerAcrossTheDissolve() {
        for step in 0...100 {
            let fraction = Double(step) / 100
            let volumes = NLEMultisourceCompositionBuilder.equalPowerVolumes(
                at: fraction
            )
            let power = Double(volumes.left * volumes.left)
                + Double(volumes.right * volumes.right)
            XCTAssertEqual(power, 1, accuracy: 0.000_001)
        }
        XCTAssertEqual(
            NLEMultisourceCompositionBuilder.equalPowerVolumes(at: -1).left,
            1,
            accuracy: 0.000_001
        )
        XCTAssertEqual(
            NLEMultisourceCompositionBuilder.equalPowerVolumes(at: 2).right,
            1,
            accuracy: 0.000_001
        )
    }

    func testHardCutAudioDeClickRangeIsFourMillisecondsAndCenteredOnEdit() throws {
        let range = try XCTUnwrap(
            NLEMultisourceCompositionBuilder.hardCutAudioDeClickRange(
                overlapStartFrame: 20,
                overlapEndFrame: 40,
                editPointFrame: 30,
                timelineFPS: 30
            )
        )

        XCTAssertEqual(range.duration.seconds, 0.004, accuracy: 0.000_001)
        XCTAssertEqual(range.start.seconds, 0.998, accuracy: 0.000_001)
        XCTAssertEqual(range.end.seconds, 1.002, accuracy: 0.000_001)
    }

    func testTransitionFrameRangesStayExactAtSupportedFractionalRates() {
        for fps in [23.976, 29.97, 30, 60] {
            let range = NLEMultisourceCompositionBuilder.frameRange(41..<58, fps: fps)
            XCTAssertEqual(
                range.duration.seconds,
                17 / FrameClockSync.normalizeFPS(fps),
                accuracy: 0.000_000_1
            )
        }
    }

    func testTransitionBuildCreatesABTracksAndExactCrossDissolveRange() async throws {
        let firstURL = temporaryURL(filename: "transition-dark.mp4")
        let secondURL = temporaryURL(filename: "transition-bright.mp4")
        try await makeTinyVideo(
            at: firstURL,
            frameCount: 30,
            constantPixelValue: 24
        )
        try await makeTinyVideo(
            at: secondURL,
            frameCount: 30,
            constantPixelValue: 224
        )
        let first = mappedClip(
            id: "transition_left",
            sourceURL: firstURL,
            displayName: "transition-dark.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let second = mappedClip(
            id: "transition_right",
            sourceURL: secondURL,
            displayName: "transition-bright.mp4",
            order: 1,
            timelineStartFrame: 30,
            timelineEndFrame: 60,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let transition = NLEClipTransition(
            leftClipID: first.id,
            rightClipID: second.id,
            durationFrames: 10
        )
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: [first, second],
            transitions: [transition],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30,
            minimumTimelineFrames: 70
        )

        XCTAssertEqual(product.acceptedTransitions, [transition])
        let videoTracks = try await product.composition.loadTracks(withMediaType: .video)
        XCTAssertEqual(videoTracks.count, 3)
        let compositionDuration = try await product.composition.load(.duration)
        XCTAssertEqual(
            compositionDuration.seconds,
            70.0 / 30.0,
            accuracy: 0.001
        )
        let videoComposition = try XCTUnwrap(product.videoComposition)
        XCTAssertTrue(
            videoComposition.customVideoCompositorClass
                == NLETransitionVideoCompositor.self
        )
        let overlap = try XCTUnwrap(
            videoComposition.instructions
                .compactMap {
                    $0 as? NLETransitionVideoCompositionInstruction
                }
                .first(where: {
                    if case .transition = $0.operation { return true }
                    return false
                })
        )
        XCTAssertEqual(overlap.timeRange.start.seconds, 20.0 / 30.0, accuracy: 0.001)
        XCTAssertEqual(overlap.timeRange.duration.seconds, 10.0 / 30.0, accuracy: 0.001)
        let blackTail = try XCTUnwrap(
            videoComposition.instructions
                .compactMap {
                    $0 as? NLETransitionVideoCompositionInstruction
                }
                .first(where: {
                    if case .black = $0.operation { return true }
                    return false
                })
        )
        XCTAssertEqual(blackTail.timeRange.start.seconds, 50.0 / 30.0, accuracy: 0.001)
        XCTAssertEqual(blackTail.timeRange.duration.seconds, 20.0 / 30.0, accuracy: 0.001)

        let generator = AVAssetImageGenerator(asset: product.composition)
        generator.videoComposition = videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let firstFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 20, fps: 30)
        ).image
        let middleFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 25, fps: 30)
        ).image
        let lastFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 29, fps: 30)
        ).image
        let firstValue = try averageRGB(firstFrame)
        let middleValue = try averageRGB(middleFrame)
        let lastValue = try averageRGB(lastFrame)
        XCTAssertLessThan(firstValue, middleValue)
        XCTAssertLessThan(middleValue, lastValue)
        XCTAssertLessThan(firstValue, 80)
        XCTAssertGreaterThan(lastValue, 150)
    }

    func testTransitionPreservesTopAndBottomAcrossSoloAndOverlapFrames() async throws {
        let leftURL = temporaryURL(filename: "transition-direction-left.mp4")
        let rightURL = temporaryURL(filename: "transition-direction-right.mp4")
        try await makeTinyVideo(
            at: leftURL,
            frameCount: 30,
            topBottomPixelValues: (40, 220)
        )
        try await makeTinyVideo(
            at: rightURL,
            frameCount: 30,
            topBottomPixelValues: (90, 170)
        )
        let clips = [
            mappedClip(
                id: "direction_left",
                sourceURL: leftURL,
                displayName: "direction-left.mp4",
                timelineStartFrame: 0,
                timelineEndFrame: 30,
                sourceStartFrame: 0,
                sourceFrameCount: 30,
                sourceMediaFrameCount: 30
            ),
            mappedClip(
                id: "direction_right",
                sourceURL: rightURL,
                displayName: "direction-right.mp4",
                order: 1,
                timelineStartFrame: 30,
                timelineEndFrame: 60,
                sourceStartFrame: 0,
                sourceFrameCount: 30,
                sourceMediaFrameCount: 30
            )
        ]
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: clips,
            transitions: [NLEClipTransition(
                leftClipID: clips[0].id,
                rightClipID: clips[1].id,
                durationFrames: 10
            )],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )
        let generator = AVAssetImageGenerator(asset: product.composition)
        generator.videoComposition = try XCTUnwrap(product.videoComposition)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let leftSource = AVAssetImageGenerator(asset: AVURLAsset(url: leftURL))
        let rightSource = AVAssetImageGenerator(asset: AVURLAsset(url: rightURL))
        for source in [leftSource, rightSource] {
            source.requestedTimeToleranceBefore = .zero
            source.requestedTimeToleranceAfter = .zero
        }
        let expectedLeft = try rasterTopBottom(
            (await leftSource.image(at: FrameClockSync.cmTime(for: 5, fps: 30))).image
        )
        let expectedRight = try rasterTopBottom(
            (await rightSource.image(at: FrameClockSync.cmTime(for: 5, fps: 30))).image
        )
        for (frame, expected) in [
            (5, expectedLeft),
            (20, expectedLeft),
            (29, expectedRight),
            (40, expectedRight)
        ] {
            let image = try await generator.image(
                at: FrameClockSync.cmTime(for: frame, fps: 30)
            ).image
            let actual = try rasterTopBottom(image)
            XCTAssertGreaterThan(abs(expected.top - expected.bottom), 50)
            XCTAssertGreaterThan(abs(actual.top - actual.bottom), 50)
            XCTAssertEqual(
                actual.top > actual.bottom,
                expected.top > expected.bottom,
                "vertical orientation at frame \(frame)"
            )
        }
    }

    func testTransitionPreservesRotatedSourceCornerOrder() async throws {
        let leftURL = temporaryURL(filename: "transition-rotated-left.mp4")
        let rightURL = temporaryURL(filename: "transition-rotated-right.mp4")
        let rotation = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 90, ty: 0)
        for url in [leftURL, rightURL] {
            try await makeTinyVideo(
                at: url,
                frameCount: 30,
                preferredTransform: rotation,
                quadrantPixelValues: (35, 90, 160, 225)
            )
        }
        let clips = [
            mappedClip(
                id: "rotated_left",
                sourceURL: leftURL,
                displayName: "rotated-left.mp4",
                timelineStartFrame: 0,
                timelineEndFrame: 30,
                sourceStartFrame: 0,
                sourceFrameCount: 30,
                sourceMediaFrameCount: 30
            ),
            mappedClip(
                id: "rotated_right",
                sourceURL: rightURL,
                displayName: "rotated-right.mp4",
                order: 1,
                timelineStartFrame: 30,
                timelineEndFrame: 60,
                sourceStartFrame: 0,
                sourceFrameCount: 30,
                sourceMediaFrameCount: 30
            )
        ]
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: clips,
            transitions: [NLEClipTransition(
                leftClipID: clips[0].id,
                rightClipID: clips[1].id,
                durationFrames: 10
            )],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )
        let source = AVAssetImageGenerator(asset: AVURLAsset(url: leftURL))
        source.appliesPreferredTrackTransform = true
        source.requestedTimeToleranceBefore = .zero
        source.requestedTimeToleranceAfter = .zero
        let expected = try rasterCorners(
            (await source.image(at: FrameClockSync.cmTime(for: 5, fps: 30))).image
        )
        let generator = AVAssetImageGenerator(asset: product.composition)
        generator.videoComposition = try XCTUnwrap(product.videoComposition)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        for frame in [5, 20, 29, 40] {
            let image = try await generator.image(
                at: FrameClockSync.cmTime(for: frame, fps: 30)
            ).image
            let actual = try rasterCorners(image)
            XCTAssertEqual(
                sortedCornerIndices(actual),
                sortedCornerIndices(expected),
                "corner order at frame \(frame): expected \(expected), actual \(actual)"
            )
        }
    }

    func testTransitionCompositorAdvertisesHDRCapableBuffers() throws {
        let compositor = NLETransitionVideoCompositor()
        XCTAssertTrue(compositor.supportsHDRSourceFrames)
        XCTAssertTrue(compositor.supportsWideColorSourceFrames)
        XCTAssertTrue(compositor.canConformColorOfSourceFrames)
        XCTAssertEqual(
            compositor.requiredPixelBufferAttributesForRenderContext[
                kCVPixelBufferPixelFormatTypeKey as String
            ] as? Int,
            Int(kCVPixelFormatType_64RGBAHalf)
        )
        let sourceFormats = try XCTUnwrap(
            compositor.sourcePixelBufferAttributes?[
                kCVPixelBufferPixelFormatTypeKey as String
            ] as? [Int]
        )
        XCTAssertTrue(sourceFormats.contains(Int(kCVPixelFormatType_64RGBAHalf)))
        XCTAssertTrue(sourceFormats.contains(
            Int(kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange)
        ))
    }

    func testHLGTransitionKeepsSourceColorOnSoloFrames() async throws {
        let bundle = Bundle(for: HDRTransitionFixtureBundleToken.self)
        let sourceURL = try XCTUnwrap(
            bundle.url(
                forResource: "transition_hlg_30fps",
                withExtension: "mov",
                subdirectory: "Fixtures/HDR"
            ) ?? bundle.url(forResource: "transition_hlg_30fps", withExtension: "mov")
        )
        let source = AVURLAsset(url: sourceURL)
        let first = mappedClip(
            id: "hlg_left",
            sourceURL: sourceURL,
            displayName: "transition_hlg_30fps.mov",
            timelineStartFrame: 0,
            timelineEndFrame: 18,
            sourceStartFrame: 0,
            sourceFrameCount: 18,
            sourceMediaFrameCount: 36
        )
        let second = mappedClip(
            id: "hlg_right",
            sourceURL: sourceURL,
            displayName: "transition_hlg_30fps.mov",
            order: 1,
            timelineStartFrame: 18,
            timelineEndFrame: 36,
            sourceStartFrame: 18,
            sourceFrameCount: 18,
            sourceMediaFrameCount: 36
        )
        let transition = NLEClipTransition(
            leftClipID: first.id,
            rightClipID: second.id,
            durationFrames: 6
        )
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: [first, second],
            transitions: [transition],
            assetForClip: { _ in source },
            timelineFPS: 30,
            minimumTimelineFrames: 36
        )
        XCTAssertEqual(product.acceptedTransitions, [transition])
        let composition = try XCTUnwrap(product.videoComposition)
        XCTAssertEqual(
            composition.colorTransferFunction,
            kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String
        )
        XCTAssertEqual(
            composition.colorPrimaries,
            kCMFormatDescriptionColorPrimaries_ITU_R_2020 as String
        )
        let sourceGenerator = AVAssetImageGenerator(asset: source)
        let transitionGenerator = AVAssetImageGenerator(asset: product.composition)
        transitionGenerator.videoComposition = composition
        for generator in [sourceGenerator, transitionGenerator] {
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
        }
        let time = FrameClockSync.cmTime(for: 5, fps: 30)
        let sourceImage = try await sourceGenerator.image(at: time).image
        let transitionImage = try await transitionGenerator.image(at: time).image
        let original = try averageColorChannels(sourceImage)
        let composed = try averageColorChannels(transitionImage)
        for (sourceChannel, composedChannel) in zip(original, composed) {
            XCTAssertLessThanOrEqual(
                abs(sourceChannel - composedChannel),
                12,
                "A transition must not recolor frames outside its overlap"
            )
        }
    }

    func testHLGDissolveKeepsConstantColorThroughOverlap() async throws {
        try await assertConstantColorThroughDissolve(
            resource: "transition_hlg_constant_30fps",
            fileExtension: "mov",
            expectedTransfer: kCMFormatDescriptionTransferFunction_ITU_R_2100_HLG as String
        )
    }

    func testSDRDissolveKeepsConstantColorThroughOverlap() async throws {
        try await assertConstantColorThroughDissolve(
            resource: "transition_sdr_constant_30fps",
            fileExtension: "mp4",
            expectedTransfer: kCMFormatDescriptionTransferFunction_ITU_R_709_2 as String
        )
    }

    private func assertConstantColorThroughDissolve(
        resource: String,
        fileExtension: String,
        expectedTransfer: String
    ) async throws {
        let bundle = Bundle(for: HDRTransitionFixtureBundleToken.self)
        let sourceURL = try XCTUnwrap(
            bundle.url(
                forResource: resource,
                withExtension: fileExtension,
                subdirectory: "Fixtures/HDR"
            ) ?? bundle.url(forResource: resource, withExtension: fileExtension)
        )
        let source = AVURLAsset(url: sourceURL)
        let first = mappedClip(
            id: "constant_left",
            sourceURL: sourceURL,
            displayName: sourceURL.lastPathComponent,
            timelineStartFrame: 0,
            timelineEndFrame: 18,
            sourceStartFrame: 0,
            sourceFrameCount: 18,
            sourceMediaFrameCount: 36
        )
        let second = mappedClip(
            id: "constant_right",
            sourceURL: sourceURL,
            displayName: sourceURL.lastPathComponent,
            order: 1,
            timelineStartFrame: 18,
            timelineEndFrame: 36,
            sourceStartFrame: 18,
            sourceFrameCount: 18,
            sourceMediaFrameCount: 36
        )
        let transition = NLEClipTransition(
            leftClipID: first.id,
            rightClipID: second.id,
            kind: .dissolve,
            durationFrames: 6
        )
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: [first, second],
            transitions: [transition],
            assetForClip: { _ in source },
            timelineFPS: 30,
            minimumTimelineFrames: 36
        )
        XCTAssertEqual(product.acceptedTransitions, [transition])
        let composition = try XCTUnwrap(product.videoComposition)
        XCTAssertEqual(composition.colorTransferFunction, expectedTransfer)
        let sourceGenerator = AVAssetImageGenerator(asset: source)
        let transitionGenerator = AVAssetImageGenerator(asset: product.composition)
        transitionGenerator.videoComposition = composition
        for generator in [sourceGenerator, transitionGenerator] {
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
        }
        let sourceImage = try await sourceGenerator.image(
            at: FrameClockSync.cmTime(for: 5, fps: 30)
        ).image
        let expected = try averageColorChannels(sourceImage)
        for frame in [5, 14, 16, 18, 20, 22, 27] {
            let composedImage = try await transitionGenerator.image(
                at: FrameClockSync.cmTime(for: frame, fps: 30)
            ).image
            let actual = try averageColorChannels(composedImage)
            for (sourceChannel, composedChannel) in zip(expected, actual) {
                XCTAssertLessThanOrEqual(
                    abs(sourceChannel - composedChannel),
                    12,
                    "\(resource) dissolve recolored constant input at frame \(frame)"
                )
            }
        }
    }

    func testSubtitleTailExtendsAHardCutTimelineWithBlackSilentFrames() async throws {
        let sourceURL = temporaryURL(filename: "subtitle-tail.mp4")
        defer {
            try? FileManager.default.removeItem(
                at: sourceURL.deletingLastPathComponent()
            )
        }
        try await makeTinyVideo(
            at: sourceURL,
            frameCount: 30,
            constantPixelValue: 180
        )
        let clip = mappedClip(
            id: "subtitle_tail",
            sourceURL: sourceURL,
            displayName: "subtitle-tail.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: [clip],
            transitions: [],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30,
            minimumTimelineFrames: 45
        )

        let compositionDuration = try await product.composition.load(.duration)
        XCTAssertEqual(compositionDuration.seconds, 45.0 / 30.0, accuracy: 0.001)
        let videoComposition = try XCTUnwrap(product.videoComposition)
        let blackTail = try XCTUnwrap(
            videoComposition.instructions
                .compactMap { $0 as? AVMutableVideoCompositionInstruction }
                .first(where: {
                    $0.backgroundColor != nil && $0.layerInstructions.isEmpty
                })
        )
        XCTAssertEqual(blackTail.timeRange.start.seconds, 1, accuracy: 0.001)
        XCTAssertEqual(blackTail.timeRange.duration.seconds, 0.5, accuracy: 0.001)

        let generator = AVAssetImageGenerator(asset: product.composition)
        generator.videoComposition = videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let tailFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 40, fps: 30)
        ).image
        XCTAssertLessThan(try averageRGB(tailFrame), 5)
    }

    func testCanonicalLeadingAndTrailingFillersRenderBlackWithoutStretchingMedia() async throws {
        let sourceURL = temporaryURL(filename: "canonical-filler.mp4")
        defer {
            try? FileManager.default.removeItem(
                at: sourceURL.deletingLastPathComponent()
            )
        }
        try await makeTinyVideo(
            at: sourceURL,
            frameCount: 30,
            constantPixelValue: 180
        )
        let clip = mappedClip(
            id: "canonical_filler_media",
            sourceURL: sourceURL,
            displayName: "canonical-filler.mp4",
            timelineStartFrame: 10,
            timelineEndFrame: 40,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let filler = TaptionTimelineFillerState(clips: [
            TaptionTimelineFillerClip(
                edge: .leading,
                startFrame: 0,
                endFrame: 10,
                fps: 30,
                canvasWidth: 160,
                canvasHeight: 90
            ),
            TaptionTimelineFillerClip(
                edge: .trailing,
                startFrame: 40,
                endFrame: 50,
                fps: 30,
                canvasWidth: 160,
                canvasHeight: 90
            )
        ])
        let product = try await NLEMultisourceCompositionBuilder.buildProduct(
            clips: [clip],
            fillerClips: filler.clips,
            transitions: [],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )

        let compositionDuration = try await product.composition.load(.duration)
        XCTAssertEqual(compositionDuration.seconds, 50.0 / 30.0, accuracy: 0.001)
        let videoComposition = try XCTUnwrap(product.videoComposition)
        let blackRanges = videoComposition.instructions
            .compactMap { $0 as? AVMutableVideoCompositionInstruction }
            .filter {
                $0.backgroundColor != nil && $0.layerInstructions.isEmpty
            }
            .map(\.timeRange)
            .sorted { $0.start < $1.start }
        guard blackRanges.count == 2 else {
            XCTFail("Expected two black filler ranges, got \(blackRanges)")
            return
        }
        XCTAssertEqual(blackRanges[0].start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(blackRanges[0].duration.seconds, 10.0 / 30.0, accuracy: 0.001)
        XCTAssertEqual(blackRanges[1].start.seconds, 40.0 / 30.0, accuracy: 0.001)
        XCTAssertEqual(blackRanges[1].duration.seconds, 10.0 / 30.0, accuracy: 0.001)

        let generator = AVAssetImageGenerator(asset: product.composition)
        generator.videoComposition = videoComposition
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let leadingFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 5, fps: 30)
        ).image
        let mediaFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 20, fps: 30)
        ).image
        let trailingFrame = try await generator.image(
            at: FrameClockSync.cmTime(for: 45, fps: 30)
        ).image
        XCTAssertLessThan(try averageRGB(leadingFrame), 5)
        XCTAssertGreaterThan(try averageRGB(mediaFrame), 100)
        XCTAssertLessThan(try averageRGB(trailingFrame), 5)
        let audioTracks = try await product.composition.loadTracks(withMediaType: .audio)
        XCTAssertTrue(audioTracks.isEmpty)
    }

    func testNormalizesSmallAudioClockSkewToExactVideoFrameTimeline() throws {
        let videoDuration = FrameClockSync.cmTime(
            for: 103_849,
            fps: 59.94005994005993
        )
        let audioDuration = FrameClockSync.cmTime(for: 103_849, fps: 60)
        let videoRange = CMTimeRange(start: .zero, duration: videoDuration)
        let audioRange = CMTimeRange(start: .zero, duration: audioDuration)

        let mapping = try XCTUnwrap(
            NLEMultisourceCompositionBuilder.audioTimelineMapping(
                requestedSourceRange: videoRange,
                sourceMediaDuration: videoDuration,
                audioTrackRange: audioRange,
                timelineRange: videoRange
            )
        )

        XCTAssertTrue(mapping.normalizesClockSkew)
        XCTAssertEqual(
            mapping.sourceRange.duration.seconds,
            audioDuration.seconds,
            accuracy: 0.000_000_1
        )
        XCTAssertEqual(
            mapping.timelineRange.duration.seconds,
            videoDuration.seconds,
            accuracy: 0.000_000_1
        )
    }

    func testPreservesLargeAudioTailGapInsteadOfStretchingIt() throws {
        let requestedSourceRange = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 100, preferredTimescale: 60_000)
        )
        let audioTrackRange = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 90, preferredTimescale: 60_000)
        )

        let mapping = try XCTUnwrap(
            NLEMultisourceCompositionBuilder.audioTimelineMapping(
                requestedSourceRange: requestedSourceRange,
                sourceMediaDuration: requestedSourceRange.duration,
                audioTrackRange: audioTrackRange,
                timelineRange: requestedSourceRange
            )
        )

        XCTAssertFalse(mapping.normalizesClockSkew)
        XCTAssertEqual(mapping.sourceRange.duration.seconds, 90, accuracy: 0.000_000_1)
        XCTAssertEqual(mapping.timelineRange.duration.seconds, 90, accuracy: 0.000_000_1)
    }

    func testCoalescesContiguousSameSourceClipsIntoOneAudioRun() {
        let sourceURL = temporaryURL(filename: "continuous-source.mp4")
        let first = mappedClip(
            id: "first",
            sourceURL: sourceURL,
            displayName: "continuous-source.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 200
        )
        let second = mappedClip(
            id: "second",
            sourceURL: sourceURL,
            displayName: "continuous-source.mp4",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 200
        )

        let runs = NLEMultisourceCompositionBuilder.audioRuns(for: [first, second])

        XCTAssertEqual(runs.count, 1)
        XCTAssertEqual(runs.first?.clipCount, 2)
        XCTAssertEqual(runs.first?.timelineStartFrame, 0)
        XCTAssertEqual(runs.first?.timelineEndFrame, 200)
        XCTAssertEqual(runs.first?.sourceStartFrame, 0)
        XCTAssertEqual(runs.first?.sourceEndFrame, 200)
    }

    func testKeepsSourceDiscontinuityAsSeparateAudioRuns() {
        let sourceURL = temporaryURL(filename: "discontinuous-source.mp4")
        let first = mappedClip(
            id: "first",
            sourceURL: sourceURL,
            displayName: "discontinuous-source.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 300
        )
        let second = mappedClip(
            id: "second",
            sourceURL: sourceURL,
            displayName: "discontinuous-source.mp4",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 150,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 300
        )

        let runs = NLEMultisourceCompositionBuilder.audioRuns(for: [first, second])

        XCTAssertEqual(runs.count, 2)
        XCTAssertEqual(runs.map(\.clipCount), [1, 1])
    }

    func testCoalescesContiguousSameSourceClipsIntoOneVideoRun() {
        let sourceURL = temporaryURL(filename: "continuous-video-source.mp4")
        let first = mappedClip(
            id: "first",
            sourceURL: sourceURL,
            displayName: "continuous-video-source.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 200
        )
        let second = mappedClip(
            id: "second",
            sourceURL: sourceURL,
            displayName: "continuous-video-source.mp4",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 200
        )

        let runs = NLEMultisourceCompositionBuilder.videoRuns(for: [first, second])

        XCTAssertEqual(runs.count, 1)
        XCTAssertEqual(runs.first?.clipIDs, ["first", "second"])
        XCTAssertEqual(runs.first?.timelineStartFrame, 0)
        XCTAssertEqual(runs.first?.timelineEndFrame, 200)
        XCTAssertEqual(runs.first?.sourceStartFrame, 0)
        XCTAssertEqual(runs.first?.sourceEndFrame, 200)
    }

    func testKeepsDifferentPlaybackRatesAsSeparateVideoRuns() {
        let sourceURL = temporaryURL(filename: "rate-change-source.mp4")
        let first = mappedClip(
            id: "first",
            sourceURL: sourceURL,
            displayName: "rate-change-source.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 100,
            sourceStartFrame: 0,
            sourceFrameCount: 100,
            sourceMediaFrameCount: 300
        )
        let second = mappedClip(
            id: "second",
            sourceURL: sourceURL,
            displayName: "rate-change-source.mp4",
            order: 1,
            timelineStartFrame: 100,
            timelineEndFrame: 200,
            sourceStartFrame: 100,
            sourceFrameCount: 200,
            sourceMediaFrameCount: 300
        )

        let runs = NLEMultisourceCompositionBuilder.videoRuns(for: [first, second])

        XCTAssertEqual(runs.count, 2)
        XCTAssertEqual(runs.map(\.clipCount), [1, 1])
    }

    func testMapsFullSourceRangeToExactFrameDerivedTimelineRange() throws {
        let sourceRange = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 10, preferredTimescale: 60_000)
        )
        let timelineRange = CMTimeRange(
            start: CMTime(seconds: 20, preferredTimescale: 60_000),
            duration: CMTime(seconds: 8, preferredTimescale: 60_000)
        )

        let mapped = try XCTUnwrap(
            NLEMultisourceCompositionBuilder.mappedTimelineRange(
                sourceRange: sourceRange,
                insertedSourceRange: sourceRange,
                timelineRange: timelineRange
            )
        )

        XCTAssertEqual(mapped.start.seconds, 20, accuracy: 0.000_000_1)
        XCTAssertEqual(mapped.duration.seconds, 8, accuracy: 0.000_000_1)
    }

    func testMapsClampedAudioRangeProportionallyIntoVideoTimeline() throws {
        let sourceRange = CMTimeRange(
            start: .zero,
            duration: CMTime(seconds: 10, preferredTimescale: 60_000)
        )
        let audioRange = CMTimeRange(
            start: CMTime(seconds: 1, preferredTimescale: 60_000),
            duration: CMTime(seconds: 8, preferredTimescale: 60_000)
        )
        let timelineRange = CMTimeRange(
            start: CMTime(seconds: 20, preferredTimescale: 60_000),
            duration: CMTime(seconds: 8, preferredTimescale: 60_000)
        )

        let mapped = try XCTUnwrap(
            NLEMultisourceCompositionBuilder.mappedTimelineRange(
                sourceRange: sourceRange,
                insertedSourceRange: audioRange,
                timelineRange: timelineRange
            )
        )

        XCTAssertEqual(mapped.start.seconds, 20.8, accuracy: 0.000_000_1)
        XCTAssertEqual(mapped.duration.seconds, 6.4, accuracy: 0.000_000_1)
    }

    func testBuildsCompositionFromClipSourceRanges() async throws {
        let firstURL = temporaryURL(filename: "first.mp4")
        let secondURL = temporaryURL(filename: "second.mp4")
        try await makeTinyVideo(at: firstURL, frameCount: 60)
        try await makeTinyVideo(at: secondURL, frameCount: 45)

        let firstClip = mappedClip(
            id: "clip_first",
            sourceURL: firstURL,
            displayName: "first.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 20,
            sourceStartFrame: 10,
            sourceFrameCount: 20,
            sourceMediaFrameCount: 60
        )
        let secondClip = mappedClip(
            id: "clip_second",
            sourceURL: secondURL,
            displayName: "second.mp4",
            order: 1,
            timelineStartFrame: 20,
            timelineEndFrame: 30,
            sourceStartFrame: 5,
            sourceFrameCount: 10,
            sourceMediaFrameCount: 45
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [firstClip, secondClip],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        XCTAssertEqual(videoTracks.count, 1)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let duration = try await composition.load(.duration)
        XCTAssertEqual(duration.seconds, 1.0, accuracy: 0.05)
        XCTAssertEqual(videoTrack.segments.count, 2)

        let firstSegment = videoTrack.segments[0]
        XCTAssertEqual(firstSegment.timeMapping.target.start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(firstSegment.timeMapping.target.duration.seconds, 20.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(firstSegment.timeMapping.source.start.seconds, 10.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(firstSegment.timeMapping.source.duration.seconds, 20.0 / 30.0, accuracy: 0.02)

        let secondSegment = videoTrack.segments[1]
        XCTAssertEqual(secondSegment.timeMapping.target.start.seconds, 20.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(secondSegment.timeMapping.target.duration.seconds, 10.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(secondSegment.timeMapping.source.start.seconds, 5.0 / 30.0, accuracy: 0.02)
        XCTAssertEqual(secondSegment.timeMapping.source.duration.seconds, 10.0 / 30.0, accuracy: 0.02)
    }

    func testJoinedSourceBoundaryDecodesTheIncomingSourceAtTheExactFrame() async throws {
        let firstURL = temporaryURL(filename: "boundary-dark.mp4")
        let secondURL = temporaryURL(filename: "boundary-bright.mp4")
        try await makeTinyVideo(
            at: firstURL,
            frameCount: 30,
            constantPixelValue: 24
        )
        try await makeTinyVideo(
            at: secondURL,
            frameCount: 30,
            constantPixelValue: 224
        )
        let firstClip = mappedClip(
            id: "boundary_first",
            sourceURL: firstURL,
            displayName: "boundary-dark.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 10,
            sourceStartFrame: 0,
            sourceFrameCount: 10,
            sourceMediaFrameCount: 30
        )
        let secondClip = mappedClip(
            id: "boundary_second",
            sourceURL: secondURL,
            displayName: "boundary-bright.mp4",
            order: 1,
            timelineStartFrame: 10,
            timelineEndFrame: 20,
            sourceStartFrame: 0,
            sourceFrameCount: 10,
            sourceMediaFrameCount: 30
        )
        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [firstClip, secondClip],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )
        let generator = AVAssetImageGenerator(asset: composition)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        let previousImage = try await generator.image(
            at: FrameClockSync.cmTime(for: 9, fps: 30)
        ).image
        let boundaryImage = try await generator.image(
            at: FrameClockSync.cmTime(for: 10, fps: 30)
        ).image
        let incomingImage = try await generator.image(
            at: FrameClockSync.cmTime(for: 11, fps: 30)
        ).image

        XCTAssertLessThan(try averageRGB(previousImage), 80)
        XCTAssertGreaterThan(try averageRGB(boundaryImage), 160)
        XCTAssertGreaterThan(try averageRGB(incomingImage), 160)
    }

    func testBuildCoalescesOrdinaryCutIntoOneContinuousVideoSegment() async throws {
        let sourceURL = temporaryURL(filename: "continuous-cut-source.mp4")
        try await makeTinyVideo(at: sourceURL, frameCount: 60)
        let firstClip = mappedClip(
            id: "clip_first",
            sourceURL: sourceURL,
            displayName: "continuous-cut-source.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 60
        )
        let secondClip = mappedClip(
            id: "clip_second",
            sourceURL: sourceURL,
            displayName: "continuous-cut-source.mp4",
            order: 1,
            timelineStartFrame: 30,
            timelineEndFrame: 60,
            sourceStartFrame: 30,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 60
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [firstClip, secondClip],
            assetForClip: { _ in AVURLAsset(url: sourceURL) },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let segment = try XCTUnwrap(videoTrack.segments.first)
        XCTAssertEqual(videoTrack.segments.count, 1)
        XCTAssertEqual(segment.timeMapping.target.start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(segment.timeMapping.target.duration.seconds, 2, accuracy: 0.02)
        XCTAssertEqual(segment.timeMapping.source.start.seconds, 0, accuracy: 0.001)
        XCTAssertEqual(segment.timeMapping.source.duration.seconds, 2, accuracy: 0.02)
    }

    func testBuildsCompositionWithTimelineGap() async throws {
        let sourceURL = temporaryURL(filename: "gap-source.mp4")
        try await makeTinyVideo(at: sourceURL, frameCount: 60)
        let clip = mappedClip(
            id: "clip_gap",
            sourceURL: sourceURL,
            displayName: "gap-source.mp4",
            timelineStartFrame: 30,
            timelineEndFrame: 45,
            sourceStartFrame: 0,
            sourceFrameCount: 15,
            sourceMediaFrameCount: 60
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [clip],
            assetForClip: { _ in AVURLAsset(url: sourceURL) },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        let videoTrack = try XCTUnwrap(videoTracks.first)
        let duration = try await composition.load(.duration)
        XCTAssertEqual(duration.seconds, 1.5, accuracy: 0.05)
        XCTAssertEqual(videoTrack.segments.count, 2)
        XCTAssertTrue(videoTrack.segments[0].isEmpty)
        XCTAssertEqual(videoTrack.segments[1].timeMapping.target.start.seconds, 1.0, accuracy: 0.02)
    }

    func testBuildsOverlappingParallelTimelineTracksSeparately() async throws {
        let baseURL = temporaryURL(filename: "base.mp4")
        let overlayURL = temporaryURL(filename: "overlay.mp4")
        try await makeTinyVideo(at: baseURL, frameCount: 30)
        try await makeTinyVideo(at: overlayURL, frameCount: 30)

        let baseClip = mappedClip(
            id: "clip_base",
            sourceURL: baseURL,
            displayName: "base.mp4",
            timelineTrackID: "video_track_0",
            timelineTrackOrder: 0,
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )
        let overlayClip = mappedClip(
            id: "clip_overlay",
            sourceURL: overlayURL,
            displayName: "overlay.mp4",
            order: 1,
            timelineTrackID: "video_track_1",
            timelineTrackOrder: 1,
            timelineStartFrame: 0,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 30,
            sourceMediaFrameCount: 30
        )

        let composition = try await NLEMultisourceCompositionBuilder.build(
            clips: [overlayClip, baseClip],
            assetForClip: { clip in
                try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
            },
            timelineFPS: 30
        )

        let videoTracks = try await composition.loadTracks(withMediaType: .video)
        let duration = try await composition.load(.duration)
        XCTAssertEqual(videoTracks.count, 2)
        XCTAssertEqual(duration.seconds, 1.0, accuracy: 0.05)

        for videoTrack in videoTracks {
            XCTAssertEqual(videoTrack.segments.count, 1)
            let segment = try XCTUnwrap(videoTrack.segments.first)
            XCTAssertEqual(segment.timeMapping.target.start.seconds, 0, accuracy: 0.001)
            XCTAssertEqual(segment.timeMapping.target.duration.seconds, 1.0, accuracy: 0.05)
            XCTAssertEqual(segment.timeMapping.source.start.seconds, 0, accuracy: 0.001)
            XCTAssertEqual(segment.timeMapping.source.duration.seconds, 1.0, accuracy: 0.05)
        }
    }

    // MARK: - Superseded rebuild early bail-out (coalescing by cancellation)

    /// The pure coalescing decision: only the latest requested generation
    /// should build; a burst of N requests collapses to exactly one build.
    func testShouldBuildOnlyForLatestRequestedGeneration() {
        XCTAssertFalse(NLEMultisourceCompositionBuilder.shouldBuild(
            startedGeneration: 2,
            latestRequestedGeneration: 11
        ))
        XCTAssertTrue(NLEMultisourceCompositionBuilder.shouldBuild(
            startedGeneration: 11,
            latestRequestedGeneration: 11
        ))
        let latestGeneration = 5
        let generationsThatBuild = (1...latestGeneration).filter { generation in
            NLEMultisourceCompositionBuilder.shouldBuild(
                startedGeneration: generation,
                latestRequestedGeneration: latestGeneration
            )
        }
        XCTAssertEqual(generationsThatBuild, [latestGeneration])
    }

    /// A rebuild already superseded when it starts throws `.superseded` before
    /// requesting or loading any asset — no expensive work is performed.
    func testSupersededBuildBailsBeforeLoadingAnyAsset() async {
        let clip = mappedClip(
            id: "clip_superseded",
            sourceURL: temporaryURL(filename: "never-loaded.mp4"),
            displayName: "never-loaded.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 20,
            sourceStartFrame: 0,
            sourceFrameCount: 20,
            sourceMediaFrameCount: 60
        )
        var assetForClipCallCount = 0
        do {
            _ = try await NLEMultisourceCompositionBuilder.build(
                clips: [clip],
                assetForClip: { clip in
                    assetForClipCallCount += 1
                    return try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
                },
                timelineFPS: 30,
                isSuperseded: { true }
            )
            XCTFail("Expected a superseded build to throw")
        } catch let error as NLEMultisourceCompositionBuilder.BuildError {
            XCTAssertEqual(error, .superseded)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
        XCTAssertEqual(assetForClipCallCount, 0)
    }

    /// When a newer generation supersedes the build mid-way, the remaining
    /// clips' asset load + track insertion are skipped: only clips processed
    /// before supersession were loaded.
    func testSupersededMidBuildStopsRemainingClipWork() async throws {
        let firstURL = temporaryURL(filename: "mid-first.mp4")
        try await makeTinyVideo(at: firstURL, frameCount: 60)
        let firstClip = mappedClip(
            id: "clip_first",
            sourceURL: firstURL,
            displayName: "mid-first.mp4",
            timelineStartFrame: 0,
            timelineEndFrame: 20,
            sourceStartFrame: 0,
            sourceFrameCount: 20,
            sourceMediaFrameCount: 60
        )
        let secondClip = mappedClip(
            id: "clip_second",
            sourceURL: temporaryURL(filename: "mid-second-never-loaded.mp4"),
            displayName: "mid-second-never-loaded.mp4",
            order: 1,
            timelineStartFrame: 20,
            timelineEndFrame: 30,
            sourceStartFrame: 0,
            sourceFrameCount: 10,
            sourceMediaFrameCount: 60
        )
        // isSuperseded is polled once before the composition and once at the top
        // of each clip iteration: poll 1 = pre-composition, poll 2 = clip 1,
        // poll 3 = clip 2. Report supersession on poll 3 so clip 1 finishes but
        // clip 2 is skipped.
        var supersededPollCount = 0
        var loadedClipIDs: [String] = []
        do {
            _ = try await NLEMultisourceCompositionBuilder.build(
                clips: [firstClip, secondClip],
                assetForClip: { clip in
                    loadedClipIDs.append(clip.id)
                    return try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
                },
                timelineFPS: 30,
                isSuperseded: {
                    supersededPollCount += 1
                    return supersededPollCount >= 3
                }
            )
            XCTFail("Expected a superseded build to throw")
        } catch let error as NLEMultisourceCompositionBuilder.BuildError {
            XCTAssertEqual(error, .superseded)
        }
        XCTAssertEqual(loadedClipIDs, ["clip_first"])
    }

    /// A burst of N generations where only the latest survives produces exactly
    /// one composition, and it is identical to a lone, non-coalesced build of
    /// the same clips — proving coalescing does not change the final output.
    func testBurstBuildsOnlyLatestGenerationIdenticalToNonCoalescedResult() async throws {
        let firstURL = temporaryURL(filename: "burst-first.mp4")
        let secondURL = temporaryURL(filename: "burst-second.mp4")
        try await makeTinyVideo(at: firstURL, frameCount: 60)
        try await makeTinyVideo(at: secondURL, frameCount: 45)
        let clips = [
            mappedClip(
                id: "clip_first",
                sourceURL: firstURL,
                displayName: "burst-first.mp4",
                timelineStartFrame: 0,
                timelineEndFrame: 20,
                sourceStartFrame: 10,
                sourceFrameCount: 20,
                sourceMediaFrameCount: 60
            ),
            mappedClip(
                id: "clip_second",
                sourceURL: secondURL,
                displayName: "burst-second.mp4",
                order: 1,
                timelineStartFrame: 20,
                timelineEndFrame: 30,
                sourceStartFrame: 5,
                sourceFrameCount: 10,
                sourceMediaFrameCount: 45
            )
        ]
        let assetForClip: (AISSProjectMappedClip) async throws -> AVAsset = { clip in
            try XCTUnwrap(clip.sourceURL.map(AVURLAsset.init(url:)))
        }

        // Reference: a lone build that nothing supersedes.
        let reference = try await NLEMultisourceCompositionBuilder.build(
            clips: clips,
            assetForClip: assetForClip,
            timelineFPS: 30
        )

        let latestGeneration = 5
        var builtCompositionCount = 0
        var latestComposition: AVMutableComposition?
        for generation in 1...latestGeneration {
            let shouldSurvive = NLEMultisourceCompositionBuilder.shouldBuild(
                startedGeneration: generation,
                latestRequestedGeneration: latestGeneration
            )
            do {
                let composition = try await NLEMultisourceCompositionBuilder.build(
                    clips: clips,
                    assetForClip: assetForClip,
                    timelineFPS: 30,
                    isSuperseded: { !shouldSurvive }
                )
                builtCompositionCount += 1
                latestComposition = composition
                XCTAssertTrue(shouldSurvive, "Only the latest generation should build")
            } catch let error as NLEMultisourceCompositionBuilder.BuildError {
                XCTAssertEqual(error, .superseded)
                XCTAssertFalse(shouldSurvive, "The latest generation must never bail")
            }
        }

        XCTAssertEqual(builtCompositionCount, 1)
        let surviving = try XCTUnwrap(latestComposition)
        try await assertIdenticalVideoSegments(surviving, reference)
    }

    private func assertIdenticalVideoSegments(
        _ produced: AVMutableComposition,
        _ reference: AVMutableComposition,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let producedTracks = try await produced.loadTracks(withMediaType: .video)
        let referenceTracks = try await reference.loadTracks(withMediaType: .video)
        XCTAssertEqual(producedTracks.count, referenceTracks.count, "video track count", file: file, line: line)
        for (producedTrack, referenceTrack) in zip(producedTracks, referenceTracks) {
            XCTAssertEqual(
                producedTrack.segments.count,
                referenceTrack.segments.count,
                "segment count",
                file: file,
                line: line
            )
            for (producedSegment, referenceSegment) in zip(producedTrack.segments, referenceTrack.segments) {
                XCTAssertEqual(producedSegment.isEmpty, referenceSegment.isEmpty, file: file, line: line)
                XCTAssertEqual(
                    producedSegment.timeMapping.target.start.seconds,
                    referenceSegment.timeMapping.target.start.seconds,
                    accuracy: 0.0001,
                    file: file,
                    line: line
                )
                XCTAssertEqual(
                    producedSegment.timeMapping.target.duration.seconds,
                    referenceSegment.timeMapping.target.duration.seconds,
                    accuracy: 0.0001,
                    file: file,
                    line: line
                )
                XCTAssertEqual(
                    producedSegment.timeMapping.source.start.seconds,
                    referenceSegment.timeMapping.source.start.seconds,
                    accuracy: 0.0001,
                    file: file,
                    line: line
                )
                XCTAssertEqual(
                    producedSegment.timeMapping.source.duration.seconds,
                    referenceSegment.timeMapping.source.duration.seconds,
                    accuracy: 0.0001,
                    file: file,
                    line: line
                )
            }
        }
    }

    private func temporaryURL(filename: String) -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("NLEMultisourceCompositionBuilderTests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent(filename)
    }

    private func makeTinyVideo(
        at url: URL,
        width: Int = 160,
        height: Int = 90,
        frameRate: Int32 = 30,
        frameCount: Int,
        constantPixelValue: Int? = nil,
        topBottomPixelValues: (top: Int, bottom: Int)? = nil,
        preferredTransform: CGAffineTransform? = nil,
        quadrantPixelValues: (Int, Int, Int, Int)? = nil
    ) async throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? FileManager.default.removeItem(at: url)

        let videoWriter = try TinyVideoFixtureWriter(
            outputURL: url,
            width: width,
            height: height
        )
        if let preferredTransform {
            videoWriter.input.transform = preferredTransform
        }

        XCTAssertTrue(videoWriter.canAddInput)
        videoWriter.addInput()
        XCTAssertTrue(videoWriter.startWriting())
        videoWriter.startSession()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let queue = DispatchQueue(label: "NLEMultisourceCompositionBuilderTests.writer")
            videoWriter.requestMediaDataWhenReady(on: queue) {
                guard !videoWriter.hasFinished else { return }

                while videoWriter.canAppendMoreFrames(until: frameCount) {
                    do {
                        let currentFrame = videoWriter.currentFrame
                        let pixelBuffer = try Self.makePixelBuffer(
                            width: width,
                            height: height,
                            frame: currentFrame,
                            constantPixelValue: constantPixelValue,
                            topBottomPixelValues: topBottomPixelValues,
                            quadrantPixelValues: quadrantPixelValues
                        )
                        try videoWriter.append(
                            pixelBuffer,
                            frame: currentFrame,
                            frameRate: frameRate,
                            appendFailure: BuilderTestVideoError.appendFailed
                        )
                        videoWriter.advanceFrame()
                    } catch {
                        videoWriter.markDidFinish()
                        videoWriter.markAsFinished()
                        videoWriter.cancelWriting()
                        continuation.resume(throwing: error)
                        return
                    }
                }

                guard videoWriter.hasWrittenAllFrames(frameCount) else { return }
                videoWriter.markDidFinish()
                videoWriter.markAsFinished()
                videoWriter.finishWriting {
                    if videoWriter.status == .completed {
                        continuation.resume()
                    } else {
                        continuation.resume(throwing: videoWriter.error ?? BuilderTestVideoError.finishFailed)
                    }
                }
            }
        }
    }

    private static func makePixelBuffer(
        width: Int,
        height: Int,
        frame: Int,
        constantPixelValue: Int? = nil,
        topBottomPixelValues: (top: Int, bottom: Int)? = nil,
        quadrantPixelValues: (Int, Int, Int, Int)? = nil
    ) throws -> CVPixelBuffer {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [
                kCVPixelBufferCGImageCompatibilityKey as String: true,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ] as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw BuilderTestVideoError.pixelBufferFailed
        }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            throw BuilderTestVideoError.pixelBufferFailed
        }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let byteCount = bytesPerRow * height
        memset(
            baseAddress,
            Int32(constantPixelValue ?? ((frame * 17) % 255)),
            byteCount
        )
        if let quadrantPixelValues {
            let values = [
                quadrantPixelValues.0, quadrantPixelValues.1,
                quadrantPixelValues.2, quadrantPixelValues.3
            ]
            for row in 0..<height {
                let rowBase = baseAddress.advanced(by: row * bytesPerRow)
                for column in 0..<width {
                    memset(
                        rowBase.advanced(by: column * 4),
                        Int32(values[(row >= height / 2 ? 2 : 0)
                            + (column >= width / 2 ? 1 : 0)]),
                        4
                    )
                }
            }
        } else if let topBottomPixelValues {
            for row in 0..<height {
                memset(
                    baseAddress.advanced(by: row * bytesPerRow),
                    Int32(row < height / 2
                        ? topBottomPixelValues.top
                        : topBottomPixelValues.bottom),
                    bytesPerRow
                )
            }
        }
        return pixelBuffer
    }

    private func rasterTopBottom(_ image: CGImage) throws -> (top: Int, bottom: Int) {
        var pixels = [UInt8](repeating: 0, count: 8)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(
                data: bytes.baseAddress,
                width: 1,
                height: 2,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 2))
        }
        return (Int(pixels[0]), Int(pixels[4]))
    }

    private func rasterCorners(_ image: CGImage) throws -> [Int] {
        var pixels = [UInt8](repeating: 0, count: 16)
        try pixels.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(
                data: bytes.baseAddress,
                width: 2,
                height: 2,
                bitsPerComponent: 8,
                bytesPerRow: 8,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        }
        return [0, 4, 8, 12].map { Int(pixels[$0]) }
    }

    private func sortedCornerIndices(_ values: [Int]) -> [Int] {
        values.indices.sorted { values[$0] < values[$1] }
    }

    private func averageRGB(_ image: CGImage) throws -> Int {
        var pixel = [UInt8](repeating: 0, count: 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        return try pixel.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(
                data: bytes.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.interpolationQuality = .medium
            context.draw(
                image,
                in: CGRect(x: 0, y: 0, width: 1, height: 1)
            )
            let channels = bytes.bindMemory(to: UInt8.self)
            return (Int(channels[0]) + Int(channels[1]) + Int(channels[2])) / 3
        }
    }

    private func averageColorChannels(_ image: CGImage) throws -> [Int] {
        var pixel = [UInt8](repeating: 0, count: 4)
        return try pixel.withUnsafeMutableBytes { bytes in
            let context = try XCTUnwrap(CGContext(
                data: bytes.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let channels = bytes.bindMemory(to: UInt8.self)
            return (0..<3).map { Int(channels[$0]) }
        }
    }

    private func mappedClip(
        id: String,
        sourceURL: URL,
        displayName: String,
        order: Int = 0,
        timelineTrackID: String = "video_track_0",
        timelineTrackOrder: Int = 0,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        sourceStartFrame: Int,
        sourceFrameCount: Int,
        sourceMediaFrameCount: Int
    ) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            timelineTrackID: timelineTrackID,
            timelineTrackOrder: timelineTrackOrder,
            order: order,
            kind: .video,
            sourceURL: sourceURL,
            displayName: displayName,
            timelineStartFrame: timelineStartFrame,
            timelineEndFrame: timelineEndFrame,
            timelineStart: FrameClockSync.time(for: timelineStartFrame, fps: 30),
            timelineEnd: FrameClockSync.time(for: timelineEndFrame, fps: 30),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: 30),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceStartFrame + sourceFrameCount,
            sourceMediaFrameCount: sourceMediaFrameCount,
            fps: 30,
            sourceSize: CGSize(width: 160, height: 90)
        )
    }
}

private enum BuilderTestVideoError: Error {
    case appendFailed
    case finishFailed
    case pixelBufferFailed
}

private final class HDRTransitionFixtureBundleToken: NSObject {}
