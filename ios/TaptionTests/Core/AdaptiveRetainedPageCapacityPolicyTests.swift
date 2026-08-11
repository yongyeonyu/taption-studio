import Combine
import CoreGraphics
import Foundation
import TaptionCoreEngine
import Testing

@testable import Taption

/// Owner item "Adaptive retained-page capacity and I/O throughput": one
/// deterministic, byte-capped capacity source for every retained timeline page.
struct AdaptiveRetainedPageCapacityPolicyTests {
    private typealias Policy = AdaptiveRetainedPageCapacityPolicy

    @MainActor
    private final class CapacitySource {
        var value: CGFloat

        init(_ value: CGFloat) {
            self.value = value
        }
    }

    private static let megabyte = 1_024 * 1_024

    private static func bytes(_ megabytes: Int) -> Int {
        megabytes * megabyte
    }

    private static func capacity(
        _ tier: DevicePerformanceTier,
        _ megabytes: Int,
        shedding: AdaptiveCacheSheddingLevel = .none
    ) -> CGFloat {
        Policy.residentViewportCount(
            tier: tier,
            cacheBudgetBytes: bytes(megabytes),
            sheddingLevel: shedding
        )
    }

    @Test func capacityStaysInsideTheFourToTenBandForEveryInput() {
        for tier in DevicePerformanceTier.allCases {
            for megabytes in [0, 1, 64, 128, 129, 192, 256, 320, 384, 4_096, 65_536] {
                for shedding in [
                    AdaptiveCacheSheddingLevel.none, .trimHalf, .purgeAll
                ] {
                    let value = Self.capacity(tier, megabytes, shedding: shedding)
                    #expect(value >= Policy.minimumResidentViewportCount)
                    #expect(value <= Policy.maximumResidentViewportCount)
                    #expect(value == value.rounded(.down))
                }
            }
        }
        #expect(Policy.minimumResidentViewportCount == 4)
        #expect(Policy.maximumResidentViewportCount == 10)
    }

    /// The published tier × budget table. Rounding is always downward, so an
    /// intermediate budget never buys a page it cannot hold.
    @Test func tierAndByteBudgetProduceTheDocumentedCapacityTable() {
        // Low tier never leaves the proven baseline.
        for megabytes in [0, 128, 256, 384, 4_096] {
            #expect(Self.capacity(.low, megabytes) == 4)
        }
        // Below/at the baseline budget every tier stays at 4.
        #expect(Self.capacity(.high, 0) == 4)
        #expect(Self.capacity(.high, 64) == 4)
        #expect(Self.capacity(.high, 128) == 4)
        #expect(Self.capacity(.medium, 128) == 4)

        #expect(Self.capacity(.medium, 192) == 4)
        #expect(Self.capacity(.medium, 256) == 5)
        #expect(Self.capacity(.medium, 320) == 6)
        #expect(Self.capacity(.medium, 384) == 7)
        #expect(Self.capacity(.medium, 4_096) == 7)

        #expect(Self.capacity(.high, 192) == 5)
        #expect(Self.capacity(.high, 256) == 7)
        #expect(Self.capacity(.high, 320) == 8)
        #expect(Self.capacity(.high, 384) == 10)
        #expect(Self.capacity(.high, 4_096) == 10)
    }

    @Test func capacityIsMonotonicInTheByteBudget() {
        for tier in DevicePerformanceTier.allCases {
            var previous = Policy.minimumResidentViewportCount
            for megabytes in stride(from: 0, through: 512, by: 8) {
                let value = Self.capacity(tier, megabytes)
                #expect(value >= previous)
                previous = value
            }
        }
    }

    /// Pressure wins outright and in the same call — a shedding budget can
    /// never keep an expanded page alive.
    @Test func anySheddingLevelContractsToTheBaselineImmediately() {
        for tier in DevicePerformanceTier.allCases {
            #expect(Self.capacity(tier, 4_096, shedding: .trimHalf) == 4)
            #expect(Self.capacity(tier, 4_096, shedding: .purgeAll) == 4)
        }
    }

    @Test func degenerateBudgetsFallBackToTheBaseline() {
        #expect(
            Policy.residentViewportCount(
                tier: .high,
                cacheBudgetBytes: 0,
                sheddingLevel: .none
            ) == 4
        )
        #expect(
            Policy.residentViewportCount(
                tier: .high,
                cacheBudgetBytes: -1,
                sheddingLevel: .none
            ) == 4
        )
        #expect(Policy.clamped(.nan) == 4)
        #expect(Policy.clamped(-100) == 4)
        #expect(Policy.clamped(1_000) == 10)
    }

    /// The symmetric pad at the baseline is exactly the shipping constant every
    /// retained lane used before this policy existed.
    @Test func baselinePaddingMatchesTheShippingLaneConstants() {
        let baselinePad = Policy.trailingPaddingViewportCount(
            residentViewportCount: Policy.minimumResidentViewportCount
        )

        #expect(baselinePad == 1.5)
        #expect(
            baselinePad
                == WaveformRetainedRenderWindowPolicy.residentPaddingViewportCount
        )
        #expect(
            baselinePad
                == TimelineRetainedContentLayerGeometry.residentPaddingViewportCount
        )
        #expect(
            baselinePad
                == SegmentTimelineGPUResidentPagePolicy.paddingViewportCount
        )
        #expect(
            WaveformRetainedRenderWindowPolicy.residentPagesPerWindow
                == Policy.minimumResidentViewportCount
        )
        #expect(
            TimelineRetainedContentLayerGeometry.residentViewportCount
                == Policy.minimumResidentViewportCount
        )
        #expect(
            SegmentTimelineGPUResidentPagePolicy.residentViewportCount
                == Policy.minimumResidentViewportCount
        )
    }

    @Test func padStaysSymmetricAndCenteredAsCapacityGrows() {
        #expect(Policy.trailingPaddingViewportCount(residentViewportCount: 4) == 1.5)
        #expect(Policy.trailingPaddingViewportCount(residentViewportCount: 7) == 3)
        #expect(Policy.trailingPaddingViewportCount(residentViewportCount: 10) == 4.5)
        // The page is always `1 + 2 * pad` viewports wide.
        for count in [CGFloat(4), 5, 7, 10] {
            let pad = Policy.trailingPaddingViewportCount(
                residentViewportCount: count
            )
            #expect(1 + (2 * pad) == count)
        }
    }

    @Test func directionalPadKeepsAViewportOfTrailingSafety() {
        let forward = Policy.trailingPaddingViewportCount(
            residentViewportCount: 10,
            direction: .towardLaterFrames
        )
        let backward = Policy.trailingPaddingViewportCount(
            residentViewportCount: 10,
            direction: .towardEarlierFrames
        )
        let stationary = Policy.trailingPaddingViewportCount(
            residentViewportCount: 10,
            direction: .stationary
        )

        #expect(forward == 1)
        #expect(backward == 8)
        #expect(stationary == 4.5)
        // The side being left behind always keeps at least one viewport.
        #expect(forward >= 1)
        #expect((10 - 1) - backward >= 1)
    }

    @Test func missingDirectionFallsBackToTheCenteredPadOrTheDeltaSign() {
        #expect(
            Policy.trailingPaddingViewportCount(
                residentViewportCount: 10,
                direction: nil
            ) == 4.5
        )
        #expect(
            Policy.trailingPaddingViewportCount(
                residentViewportCount: 10,
                direction: nil,
                recentCenterFrameDelta: 120
            ) == 1
        )
        #expect(
            Policy.trailingPaddingViewportCount(
                residentViewportCount: 10,
                direction: nil,
                recentCenterFrameDelta: -120
            ) == 8
        )
        // An explicit direction always wins over the delta sign.
        #expect(
            Policy.trailingPaddingViewportCount(
                residentViewportCount: 10,
                direction: .stationary,
                recentCenterFrameDelta: 120
            ) == 4.5
        )
        #expect(Policy.inferredDirection(recentCenterFrameDelta: 0) == .stationary)
        #expect(
            Policy.inferredDirection(recentCenterFrameDelta: 1)
                == .towardLaterFrames
        )
        #expect(
            Policy.inferredDirection(recentCenterFrameDelta: -1)
                == .towardEarlierFrames
        )
    }

    /// At the baseline capacity the directional bias cannot push the pad below
    /// the one-viewport safety strip.
    @Test func directionalPadAtBaselineCapacityKeepsBothSidesResident() {
        let forward = Policy.trailingPaddingViewportCount(
            residentViewportCount: Policy.minimumResidentViewportCount,
            direction: .towardLaterFrames
        )
        let backward = Policy.trailingPaddingViewportCount(
            residentViewportCount: Policy.minimumResidentViewportCount,
            direction: .towardEarlierFrames
        )

        #expect(forward == 1)
        #expect(backward == 2)
        #expect(forward >= 1)
        #expect((4 - 1) - backward >= 1)
    }

    /// The live accessor is only allowed to publish a value the pure policy
    /// could also have produced.
    @Test func liveAccessorReturnsAValueInsideTheBand() {
        let live = Policy.currentResidentViewportCount()

        #expect(live >= Policy.minimumResidentViewportCount)
        #expect(live <= Policy.maximumResidentViewportCount)
        #expect(live == live.rounded(.down))
    }

    // MARK: - gesture hold: (granted, held, interacting, shedding) -> published

    private static func resolved(
        granted: CGFloat,
        held: CGFloat?,
        interacting: Bool,
        shedding: Bool = false
    ) -> CGFloat {
        Policy.resolvedResidentViewportCount(
            grantedCount: granted,
            heldCount: held,
            isInteractionActive: interacting,
            isShedding: shedding
        )
    }

    /// Idle is the shipping behavior, byte for byte: the live grant passes
    /// straight through whatever is held and whatever the pressure state is.
    @Test func anIdleResolveAlwaysPublishesTheLiveGrant() {
        for granted in Self.capacityBand {
            for held in Self.heldValues {
                for shedding in [false, true] {
                    #expect(
                        Self.resolved(
                            granted: granted,
                            held: held,
                            interacting: false,
                            shedding: shedding
                        ) == granted
                    )
                }
            }
        }
    }

    /// The build-34 defect: the live budget moved 259–425 MB and re-granted
    /// 6↔10 viewports 42 times in one session. Every one of those changes fails
    /// `geometryMatches` and re-rasters the resident page, so during a gesture
    /// the page keeps the capacity its pixels were baked for — in BOTH
    /// directions, since a shrink re-rasters exactly as expensively as a grow.
    @Test func anInteractionHoldsTheCapacityItsPixelsWereBakedFor() {
        #expect(Self.resolved(granted: 10, held: 6, interacting: true) == 6)
        #expect(Self.resolved(granted: 6, held: 10, interacting: true) == 10)
        #expect(Self.resolved(granted: 4, held: 10, interacting: true) == 10)
        #expect(Self.resolved(granted: 10, held: 10, interacting: true) == 10)
    }

    /// Exception 1 — the memory contract survives the hold. Shedding grants the
    /// four-viewport floor, and that contraction lands in the same call, mid
    /// gesture included. `min` also means shedding can never be a back door for
    /// an increase.
    @Test func sheddingContractsImmediatelyEvenMidInteraction() {
        for tier in DevicePerformanceTier.allCases {
            for shedding in [AdaptiveCacheSheddingLevel.trimHalf, .purgeAll] {
                let granted = Self.capacity(tier, 4_096, shedding: shedding)
                #expect(granted == Policy.minimumResidentViewportCount)
                #expect(
                    Self.resolved(
                        granted: granted,
                        held: 10,
                        interacting: true,
                        shedding: true
                    ) == 4
                )
            }
        }
        // A shedding grant that is somehow larger than the held page still
        // cannot grow it mid-gesture.
        #expect(
            Self.resolved(
                granted: 10,
                held: 6,
                interacting: true,
                shedding: true
            ) == 6
        )
    }

    /// Nothing is resident before the first resolve, so there is no page to
    /// protect and the grant passes through even inside a gesture.
    @Test func theFirstResolveOfTheProcessAdoptsTheGrant() {
        #expect(Self.resolved(granted: 10, held: nil, interacting: true) == 10)
        #expect(
            Self.resolved(
                granted: 4,
                held: nil,
                interacting: true,
                shedding: true
            ) == 4
        )
    }

    /// The complete decision table, exhaustively.
    @Test func theHoldTableIsExhaustiveOverGrantHeldInteractionAndShedding() {
        for granted in Self.capacityBand {
            for held in Self.heldValues {
                for interacting in [false, true] {
                    for shedding in [false, true] {
                        let value = Self.resolved(
                            granted: granted,
                            held: held,
                            interacting: interacting,
                            shedding: shedding
                        )
                        #expect(value >= Policy.minimumResidentViewportCount)
                        #expect(value <= Policy.maximumResidentViewportCount)
                        #expect(value == value.rounded(.down))

                        guard interacting, let held else {
                            #expect(value == granted)
                            continue
                        }
                        // An interaction never grows a resident page...
                        #expect(value <= held)
                        // ...and only pressure is allowed to shrink one.
                        #expect(value == (shedding ? min(granted, held) : held))
                    }
                }
            }
        }
    }

    @Test func degenerateHoldInputsFallBackToTheBaseline() {
        #expect(
            Self.resolved(granted: .nan, held: 10, interacting: false) == 4
        )
        #expect(Self.resolved(granted: 10, held: .nan, interacting: true) == 4)
        #expect(Self.resolved(granted: 10, held: 1_000, interacting: true) == 10)
        #expect(Self.resolved(granted: 1_000, held: nil, interacting: false) == 10)
    }

    // MARK: - gesture hold: the shared held-grant carrier

    /// Idle resolves adopt the latest grant, which is where a grown budget
    /// becomes a bigger page — the one moment a re-raster is free.
    @Test func idleResolvesAdoptTheLatestGrant() {
        let hold = AdaptiveRetainedPageCapacityHold()

        #expect(hold.heldResidentViewportCount == nil)
        #expect(Self.publish(6, to: hold) == 6)
        #expect(hold.heldResidentViewportCount == 6)
        #expect(Self.publish(10, to: hold) == 10)
        #expect(Self.publish(4, to: hold) == 4)
        #expect(hold.heldResidentViewportCount == 4)
    }

    /// The field series, replayed: one gesture, a budget flapping across the
    /// 6↔10 boundary, and exactly one published capacity for the whole gesture.
    @Test func oneGesturePublishesExactlyOneCapacity() {
        let hold = AdaptiveRetainedPageCapacityHold()
        #expect(Self.publish(6, to: hold) == 6)

        let duringGesture = [10, 6, 10, 10, 4, 8, 10, 6].map {
            Self.publish(CGFloat($0), to: hold, interacting: true)
        }

        #expect(Set(duringGesture) == [6])
        #expect(hold.heldResidentViewportCount == 6)
        // The grant is deferred, never dropped: the first idle resolve after
        // the gesture adopts it.
        #expect(Self.publish(10, to: hold) == 10)
    }

    /// Exception 1 end to end: pressure shrinks the page during the gesture,
    /// and a budget that recovers before release still cannot re-expand it.
    @Test func sheddingShrinksMidGestureAndCannotReExpandBeforeRelease() {
        let hold = AdaptiveRetainedPageCapacityHold()
        #expect(Self.publish(10, to: hold) == 10)

        #expect(Self.publish(10, to: hold, interacting: true) == 10)
        #expect(
            Self.publish(4, to: hold, interacting: true, shedding: true) == 4
        )
        #expect(hold.heldResidentViewportCount == 4)
        #expect(Self.publish(10, to: hold, interacting: true) == 4)
        #expect(Self.publish(10, to: hold) == 10)
    }

    /// Adoption is a resolve, not a clock. A gesture that resumes before any
    /// lane resolved keeps the held page instead of paying for a re-raster
    /// nobody would have seen.
    @Test func reInteractionBeforeAnIdleResolveKeepsTheHeldPage() {
        let hold = AdaptiveRetainedPageCapacityHold()
        #expect(Self.publish(6, to: hold) == 6)
        #expect(Self.publish(10, to: hold, interacting: true) == 6)

        // Gate clears and re-engages with no resolve in between.
        #expect(Self.publish(10, to: hold, interacting: true) == 6)
        #expect(hold.heldResidentViewportCount == 6)

        #expect(Self.publish(10, to: hold) == 10)
    }

    /// The two retained lanes (waveform/ruler/clip pixel window and the
    /// retained content layer) resolve independently and may sample different
    /// live grants. One carrier means they cannot diverge.
    @Test func everyLaneInTheSameGesturePublishesTheSameCapacity() {
        let hold = AdaptiveRetainedPageCapacityHold()
        #expect(Self.publish(6, to: hold) == 6)

        let waveformLane = Self.publish(10, to: hold, interacting: true)
        let contentLayerLane = Self.publish(4, to: hold, interacting: true)
        let diagnosticsLane = Self.publish(8, to: hold, interacting: true)

        #expect(waveformLane == 6)
        #expect(contentLayerLane == 6)
        #expect(diagnosticsLane == 6)
    }

    /// The live accessor must resolve THROUGH the carrier; a lane that read the
    /// governor directly would re-place its page mid-drag again.
    @Test func theLiveAccessorPublishesThroughTheHeldGrant() {
        let hold = AdaptiveRetainedPageCapacityHold()

        let idle = Policy.currentResidentViewportCount(
            isInteractionActive: false,
            hold: hold
        )
        #expect(hold.heldResidentViewportCount == idle)

        let duringGesture = Policy.currentResidentViewportCount(
            isInteractionActive: true,
            hold: hold
        )
        #expect(duringGesture == idle)
        #expect(hold.heldResidentViewportCount == idle)
    }

    /// Every retained-page lane resolves capacity through either the shared
    /// accessor or the immutable retained-page resolution produced by that
    /// accessor, so all lanes inherit the same gate and held grant.
    @Test func everyRetainedPageLaneResolvesCapacityThroughTheSharedHold() throws {
        for path in [
            "Taption/Core/Engine/Waveform/WaveformRetainedRenderWindowPolicy.swift",
            "Taption/UI/Release/TimelineTrackHostView.swift",
            "Taption/UI/Release/WaveformPanelView.swift",
            "Taption/UI/Release/SubtitleFrameTrackView.swift",
            "Taption/UI/Release/SegmentTimelineRenderDiagnostics.swift"
        ] {
            let source = try retainedCapacityLaneSourceText(path)
            let calls = source.components(
                separatedBy: "currentResidentViewportCount("
            ).count - 1
            let sharedCalls = source.components(
                separatedBy: "currentResidentViewportCount()"
            ).count - 1
            let sharedResolutionReads = source.components(
                separatedBy: "retainedPageResolution?.residentViewportCount"
            ).count - 1

            #expect(sharedCalls > 0 || sharedResolutionReads > 0)
            if calls > 0 {
                // A lane that supplied its own gate or carrier could opt a
                // page out of the hold, which is the exact build-34 defect.
                #expect(calls == sharedCalls)
            }
            if sharedResolutionReads > 0 {
                #expect(
                    source.contains("minimumResidentViewportCount")
                        || source.contains(
                            "retainedPageResolution: TimelineRetainedContentLayerResolution?"
                        )
                )
            }
        }
    }

    /// Two independently mounted canvases for the same media scope must receive
    /// the exact same retained page while it still owns the visible runway.
    @MainActor
    @Test func oneImmutableRetainedPagePacketFeedsEveryLane() throws {
        let capacity = CapacitySource(10)
        let owner = TimelineRetainedPageResolutionOwner {
            capacity.value
        }
        let waveformPacket = owner.resolve(
            scopeID: "same-media",
            consumerID: "waveform",
            contentOffsetX: -12_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let subtitlePacket = owner.resolve(
            scopeID: "same-media",
            consumerID: "subtitle",
            contentOffsetX: -12_020,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        #expect(waveformPacket == subtitlePacket)
        #expect(waveformPacket.generation > 0)
        #expect(waveformPacket.frameRange == subtitlePacket.frameRange)
        #expect(waveformPacket.refillTrackerOwnerID
            == subtitlePacket.refillTrackerOwnerID)

        capacity.value = 4
        let contractedWaveformPacket = owner.resolve(
            scopeID: "same-media",
            consumerID: "waveform",
            contentOffsetX: -12_020,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let contractedSubtitlePacket = owner.resolve(
            scopeID: "same-media",
            consumerID: "subtitle",
            contentOffsetX: -12_020,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        #expect(contractedWaveformPacket == contractedSubtitlePacket)
        #expect(contractedWaveformPacket.generation
            > waveformPacket.generation)
        #expect(contractedWaveformPacket.residentViewportCount == 4)
        #expect(contractedWaveformPacket.window.width == 4_000)

        let canvas = try retainedCapacityLaneSourceText(
            "Taption/UI/Release/TimelineViewportCanvas.swift"
        )
        let host = try retainedCapacityLaneSourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        let subtitle = try retainedCapacityLaneSourceText(
            "Taption/UI/Release/SubtitleFrameTrackView.swift"
        )
        let materialization = try retainedCapacityLaneSourceText(
            "Taption/UI/Release/TimelineSegmentMaterializationWindowCache.swift"
        )
        let waveform = try retainedCapacityLaneSourceText(
            "Taption/UI/Release/WaveformPanelView.swift"
        )

        #expect(
            canvas.contains(
                "TimelineRetainedPageResolutionOwnerRegistry.shared.owner("
            )
        )
        #expect(canvas.contains("taptionAdaptiveCacheBudgetDidChange"))
        #expect(canvas.contains("@StateObject private var retainedPageResolutionOwner"))
        #expect(host.contains("@Published private(set) var publishedGeneration"))
        #expect(host.contains("let generation: UInt64"))
        #expect(host.contains("let frameRange: ClosedRange<Int>"))
        #expect(host.contains("requiresRetainedPageRefresh"))
        #expect(
            subtitle.contains(
                "retainedPageResolution: layout.retainedPageResolution"
            )
        )
        #expect(materialization.contains("retainedPageResolution.frameRange"))
        #expect(waveform.contains("retainedPageResolution.generation"))
    }

    @MainActor
    @Test func newlyResolvedPacketPublishesToSiblingCanvasObservers() async {
        let owner = TimelineRetainedPageResolutionOwner { 10 }
        let packet = owner.resolve(
            scopeID: "published-media",
            contentOffsetX: -12_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        #expect(owner.publishedGeneration == packet.generation)
    }

    /// The two canvases receive the same input on separate SwiftUI body passes.
    /// At the ordinary 0.25-viewport refill boundary, pixel rounding can put one
    /// pass just outside the safety strip while the other remains inside it.
    /// A follower must reconcile to the writer's still-covered page instead of
    /// publishing a fresh generation on every main turn.
    @MainActor
    @Test func phaseShiftedSiblingAnchorsConvergeWithoutPacketPingPong() {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        owner.registerConsumer("waveform")
        owner.registerConsumer("subtitle")
        let writer = owner.resolve(
            scopeID: "phase-shifted-media",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let followerOffset: CGFloat = -11_251
        #expect(
            !WaveformRetainedPagePlan.canReuseWindow(
                WaveformRetainedPageWindow(
                    originX: writer.window.originX,
                    width: writer.window.width
                ),
                contentOffsetX: followerOffset,
                viewportWidth: 1_000,
                contentWidth: 30_000
            )
        )

        for _ in 0..<8 {
            let writerPacket = owner.resolve(
                scopeID: "phase-shifted-media",
                consumerID: "waveform",
                contentOffsetX: -10_000,
                contentWidth: 30_000,
                viewportWidth: 1_000,
                totalFrames: 108_000
            )
            let followerPacket = owner.resolve(
                scopeID: "phase-shifted-media",
                consumerID: "subtitle",
                contentOffsetX: followerOffset,
                contentWidth: 30_000,
                viewportWidth: 1_000,
                totalFrames: 108_000
            )
            #expect(writerPacket == writer)
            #expect(followerPacket == writer)
        }

        let pressureCapacity = CapacitySource(10)
        let pressureOwner = TimelineRetainedPageResolutionOwner {
            pressureCapacity.value
        }
        pressureOwner.registerConsumer("waveform")
        pressureOwner.registerConsumer("subtitle")
        _ = pressureOwner.resolve(
            scopeID: "pressure-media",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        pressureCapacity.value = 4
        let contractedWriter = pressureOwner.resolve(
            scopeID: "pressure-media",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        #expect(contractedWriter.residentViewportCount == 4)
        for _ in 0..<8 {
            let followerPacket = pressureOwner.resolve(
                scopeID: "pressure-media",
                consumerID: "subtitle",
                contentOffsetX: followerOffset,
                contentWidth: 30_000,
                viewportWidth: 1_000,
                totalFrames: 108_000
            )
            let writerPacket = pressureOwner.resolve(
                scopeID: "pressure-media",
                consumerID: "waveform",
                contentOffsetX: -10_000,
                contentWidth: 30_000,
                viewportWidth: 1_000,
                totalFrames: 108_000
            )
            #expect(followerPacket == contractedWriter)
            #expect(writerPacket == contractedWriter)
        }
    }

    @MainActor
    @Test func survivingFollowerReplacesAnUnmountedWriterAtNormalSafety() {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        owner.registerConsumer("waveform")
        owner.registerConsumer("subtitle")
        let writer = owner.resolve(
            scopeID: "unmounted-writer-media",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let followerOffset: CGFloat = -11_251
        let reconciledFollower = owner.resolve(
            scopeID: "unmounted-writer-media",
            consumerID: "subtitle",
            contentOffsetX: followerOffset,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        #expect(reconciledFollower == writer)

        owner.unregisterConsumer("waveform")
        let promotedFollower = owner.resolve(
            scopeID: "unmounted-writer-media",
            consumerID: "subtitle",
            contentOffsetX: followerOffset,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        #expect(promotedFollower.generation > writer.generation)
        #expect(
            WaveformRetainedPagePlan.canReuseWindow(
                WaveformRetainedPageWindow(
                    originX: promotedFollower.window.originX,
                    width: promotedFollower.window.width
                ),
                contentOffsetX: followerOffset,
                viewportWidth: 1_000,
                contentWidth: 30_000
            )
        )
    }

    @MainActor
    @Test func writerThatMovesScopeCannotLeaveRelaxedRunwayBehind() {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        owner.registerConsumer("waveform")
        owner.registerConsumer("subtitle")
        let originalWriter = owner.resolve(
            scopeID: "scope-a",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        _ = owner.resolve(
            scopeID: "scope-a",
            consumerID: "subtitle",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        _ = owner.resolve(
            scopeID: "scope-b",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let followerOffset: CGFloat = -11_251
        let promotedFollower = owner.resolve(
            scopeID: "scope-a",
            consumerID: "subtitle",
            contentOffsetX: followerOffset,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        #expect(promotedFollower.generation > originalWriter.generation)
        #expect(
            WaveformRetainedPagePlan.canReuseWindow(
                WaveformRetainedPageWindow(
                    originX: promotedFollower.window.originX,
                    width: promotedFollower.window.width
                ),
                contentOffsetX: followerOffset,
                viewportWidth: 1_000,
                contentWidth: 30_000
            )
        )
    }

    @MainActor
    @Test func writerUnmountPublishesBeforeFollowerInput() async {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        owner.registerConsumer("waveform")
        owner.registerConsumer("subtitle")
        _ = owner.resolve(
            scopeID: "unmount-publication-media",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        _ = owner.resolve(
            scopeID: "unmount-publication-media",
            consumerID: "subtitle",
            contentOffsetX: -11_251,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        var publicationCount = 0
        let publication = owner.objectWillChange.sink {
            publicationCount += 1
        }
        owner.unregisterConsumer("waveform")
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        #expect(publicationCount == 1)
        publication.cancel()
    }

    @MainActor
    @Test func writerScopeExitPublishesWhenDestinationPacketIsCached() async {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        owner.registerConsumer("scope-b-seeder")
        owner.registerConsumer("waveform")
        owner.registerConsumer("subtitle")
        let cachedDestination = owner.resolve(
            scopeID: "scope-b",
            consumerID: "scope-b-seeder",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        _ = owner.resolve(
            scopeID: "scope-a",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        _ = owner.resolve(
            scopeID: "scope-a",
            consumerID: "subtitle",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        var publicationCount = 0
        let publication = owner.objectWillChange.sink {
            publicationCount += 1
        }
        let reusedDestination = owner.resolve(
            scopeID: "scope-b",
            consumerID: "waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }

        #expect(reusedDestination == cachedDestination)
        #expect(publicationCount == 1)
        publication.cancel()
    }

    @MainActor
    @Test func unresolvedLifecycleConsumerCannotActAsLiveWriter() {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        let speculativeWriter = owner.resolve(
            scopeID: "speculative-media",
            consumerID: "speculative-waveform",
            contentOffsetX: -10_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        owner.registerConsumer("subtitle")
        let followerOffset: CGFloat = -11_251
        let mountedPacket = owner.resolve(
            scopeID: "speculative-media",
            consumerID: "subtitle",
            contentOffsetX: followerOffset,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        #expect(mountedPacket.generation > speculativeWriter.generation)
        #expect(
            WaveformRetainedPagePlan.canReuseWindow(
                WaveformRetainedPageWindow(
                    originX: mountedPacket.window.originX,
                    width: mountedPacket.window.width
                ),
                contentOffsetX: followerOffset,
                viewportWidth: 1_000,
                contentWidth: 30_000
            )
        )
    }

    @MainActor
    @Test func retainedPageOwnersAreSharedWithinOneSessionOnly() {
        let registry = TimelineRetainedPageResolutionOwnerRegistry()
        let firstSession = NSObject()
        let secondSession = NSObject()
        let firstOwner = registry.owner(for: firstSession)
        let sameSessionOwner = registry.owner(for: firstSession)
        let secondOwner = registry.owner(for: secondSession)

        #expect(firstOwner === sameSessionOwner)
        #expect(firstOwner !== secondOwner)

        let firstPacket = firstOwner.resolve(
            scopeID: "same-media",
            contentOffsetX: -2_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let secondPacket = secondOwner.resolve(
            scopeID: "same-media",
            contentOffsetX: -20_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        _ = firstOwner.resolve(
            scopeID: "same-media",
            contentOffsetX: -20_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )
        let unchangedSecondPacket = secondOwner.resolve(
            scopeID: "same-media",
            contentOffsetX: -20_000,
            contentWidth: 30_000,
            viewportWidth: 1_000,
            totalFrames: 108_000
        )

        #expect(firstPacket.refillTrackerOwnerID
            != secondPacket.refillTrackerOwnerID)
        #expect(
            firstPacket.generation != secondPacket.generation,
            "process-wide telemetry cannot disambiguate equal generations"
        )
        #expect(unchangedSecondPacket == secondPacket)
    }

    @MainActor
    @Test func subpointGeometryChangeCreatesANewImmutablePacket() {
        let owner = TimelineRetainedPageResolutionOwner { 4 }
        let initial = owner.resolve(
            scopeID: "long-media",
            contentOffsetX: -10_000,
            contentWidth: 2_000_000,
            viewportWidth: 1_000,
            totalFrames: 7_200_000
        )
        let changed = owner.resolve(
            scopeID: "long-media",
            contentOffsetX: -10_000,
            contentWidth: 2_000_000.4,
            viewportWidth: 1_000.4,
            totalFrames: 7_200_000
        )

        #expect(changed.generation > initial.generation)
        #expect(changed.frameRange != initial.frameRange
            || changed.window != initial.window)
        #expect(
            changed.frameRange
                == TimelineRetainedContentLayerGeometry.frameRange(
                    for: changed.window,
                    contentWidth: 2_000_000.4,
                    totalFrames: 7_200_000
                )
        )
    }

    @Test func pressureContractionOverridesActivePinchDeferral() throws {
        #expect(
            TimelineRetainedPageUpdatePolicy.permitsInstall(
                pinchInputIsActive: true,
                currentResidentViewportCount: 10,
                candidateResidentViewportCount: 4
            )
        )
        #expect(
            !TimelineRetainedPageUpdatePolicy.permitsInstall(
                pinchInputIsActive: true,
                currentResidentViewportCount: 4,
                candidateResidentViewportCount: 10
            )
        )
        #expect(
            !TimelineRetainedPageUpdatePolicy.permitsInstall(
                pinchInputIsActive: true,
                currentResidentViewportCount: 4,
                candidateResidentViewportCount: 4
            )
        )
        #expect(
            TimelineRetainedPageUpdatePolicy.permitsInstall(
                pinchInputIsActive: false,
                currentResidentViewportCount: 4,
                candidateResidentViewportCount: 10
            )
        )
        let host = try retainedCapacityLaneSourceText(
            "Taption/UI/Release/TimelineTrackHostView.swift"
        )
        #expect(
            host.contains(
                "TimelineRetainedPageUpdatePolicy.permitsInstall("
            )
        )
    }

    private static let capacityBand: [CGFloat] = [4, 5, 6, 7, 8, 9, 10]

    private static let heldValues: [CGFloat?] =
        [nil] + capacityBand.map { Optional($0) }

    private static func publish(
        _ granted: CGFloat,
        to hold: AdaptiveRetainedPageCapacityHold,
        interacting: Bool = false,
        shedding: Bool = false
    ) -> CGFloat {
        hold.resolvedResidentViewportCount(
            grantedCount: granted,
            isInteractionActive: interacting,
            isShedding: shedding
        )
    }
}

private func retainedCapacityLaneSourceText(_ path: String) throws -> String {
    let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    return try String(
        contentsOf: iosRoot.appendingPathComponent(path),
        encoding: .utf8
    )
}
