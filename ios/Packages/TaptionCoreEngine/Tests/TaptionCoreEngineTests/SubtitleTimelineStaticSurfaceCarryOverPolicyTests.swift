import Testing
@testable import TaptionCoreEngine

/// Mirrors the app's `SubtitleTimelineStaticSurfaceCarryOverTests` policy cases.
/// The bounded store and its raster ownership stay in the app; only the
/// deterministic adoption/budget arithmetic is pinned here.
@Suite("TaptionCoreEngine static surface carry-over")
struct SubtitleTimelineStaticSurfaceCarryOverPolicyTests {

    // MARK: - 1. Reuse decision

    @Test func adoptsOnlyWhenTheIncomingKeyIsIdentical() {
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: false,
                isFirstResolvePass: true,
                byteBudget: 1_000
            )
        )
    }

    @Test func adoptionIsConfinedToTheFirstResolvePassAndAFundedCache() {
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: false,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: 0
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.adopts(
                keysMatch: true,
                isFirstResolvePass: true,
                byteBudget: -1
            )
        )
    }

    // MARK: - 2. Memory budget

    @Test func carryOverBudgetStaysUnderTheRoleLimit() {
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: 8_000_000
            ) == 4_000_000
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: 0
            ) == 0
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.carryOverByteBudget(
                roleByteLimit: -1
            ) == 0
        )
    }

    @Test func oversizedOrEmptyRasterIsNeverStored() {
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1_001,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 0,
                byteBudget: 1_000
            )
        )
        #expect(
            SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1_000,
                byteBudget: 1_000
            )
        )
        #expect(
            !SubtitleTimelineStaticSurfaceCarryOverPolicy.stores(
                byteCount: 1,
                byteBudget: -1
            )
        )
    }
}
