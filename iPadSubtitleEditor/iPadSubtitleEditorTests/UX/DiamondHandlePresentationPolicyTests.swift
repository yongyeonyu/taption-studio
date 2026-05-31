import Testing

@testable import iPadSubtitleEditor

struct DiamondHandlePresentationPolicyTests {
    @Test func aboveShowsOnlyTopHandles() {
        #expect(
            DiamondHandlePresentationPolicy.resolve(position: .above)
                == DiamondHandlePresentationPolicy(showsAbove: true, showsBelow: false)
        )
    }

    @Test func belowShowsOnlyBottomHandles() {
        #expect(
            DiamondHandlePresentationPolicy.resolve(position: .below)
                == DiamondHandlePresentationPolicy(showsAbove: false, showsBelow: true)
        )
    }

    @Test func bothShowsTopAndBottomHandles() {
        #expect(
            DiamondHandlePresentationPolicy.resolve(position: .both)
                == DiamondHandlePresentationPolicy(showsAbove: true, showsBelow: true)
        )
    }
}
