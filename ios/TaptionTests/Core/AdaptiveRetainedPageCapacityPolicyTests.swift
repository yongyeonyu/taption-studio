import CoreGraphics
import Testing

@testable import Taption

/// Owner item "Adaptive retained-page capacity and I/O throughput": one
/// deterministic, byte-capped capacity source for every retained timeline page.
struct AdaptiveRetainedPageCapacityPolicyTests {
    private typealias Policy = AdaptiveRetainedPageCapacityPolicy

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
}
