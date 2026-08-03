import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine interaction frame budget")
struct InteractionFrameBudgetPolicyTests {
    private let epsilon = 0.000_001

    @Test func slowerDisplaysNeverRelaxThe240HzWorkBudget() {
        #expect(
            abs(
                InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
                    - (1_000.0 / 240.0)
            ) < epsilon
        )
        #expect(
            InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
                < InteractionFrameBudgetPolicy.displayFrameMilliseconds(displayFPS: 120)
        )
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 60) == 240)
    }

    @Test func invalidRatesRemainFiniteAndExposeTheirSource() {
        #expect(InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 0).isFinite)
        #expect(
            InteractionFrameBudgetPolicy.budgetSource(displayFPS: 120)
                == "interaction_target_hz"
        )
        #expect(
            InteractionFrameBudgetPolicy.budgetSource(displayFPS: 120, targetHz: 60)
                == "display_refresh_hz"
        )
    }
}
