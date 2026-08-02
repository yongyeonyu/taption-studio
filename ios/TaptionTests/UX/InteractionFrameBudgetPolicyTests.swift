import Foundation
import Testing
@testable import Taption

struct InteractionFrameBudgetPolicyTests {
    private let epsilon = 0.000_001

    @Test func interactionBudgetIsTheExplicit240HzTargetNotOneDisplayFrame() {
        // The shipping iPad panel is 120 Hz. A display-derived budget would relax
        // back to 8.333 ms there, which is exactly the loosening the owner asked
        // to remove, so 120 Hz input must still produce the 240 Hz budget.
        let budget = InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)

        #expect(abs(budget - (1_000.0 / 240.0)) < epsilon)
        #expect(abs(budget - 4.166_666_666) < 0.000_01)
        #expect(budget < InteractionFrameBudgetPolicy.displayFrameMilliseconds(displayFPS: 120))
    }

    @Test func budgetIsHalfOfOneDisplayFrameOnThe120HzPanel() {
        let budget = InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
        let displayFrame = InteractionFrameBudgetPolicy.displayFrameMilliseconds(displayFPS: 120)

        #expect(abs(displayFrame - (1_000.0 / 120.0)) < epsilon)
        #expect(abs((displayFrame / budget) - 2.0) < epsilon)
    }

    @Test func tierBVisiblePresentationBudgetIsExactlyOne120HzFrame() {
        #expect(InteractionFrameBudgetPolicy.visiblePresentationRefreshHz == 120)
        #expect(abs(
            InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
                - (1_000.0 / 120.0)
        ) < epsilon)
    }

    @Test func aSlowerPanelNeverRelaxesTheInteractionBudget() {
        // 60 Hz changes what is visible, not what is responsive.
        #expect(
            abs(InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 60) - (1_000.0 / 240.0))
                < epsilon
        )
        #expect(
            abs(InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 30) - (1_000.0 / 240.0))
                < epsilon
        )
    }

    @Test func aFasterPanelOnlyTightensTheBudget() {
        // The display rate may lower the number, never raise it. `maximumDisplayFPS`
        // clamps at 240, so 240 is the tightest reachable value today.
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 240) == 240)
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 480) == 240)
        #expect(
            abs(InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 480) - (1_000.0 / 240.0))
                < epsilon
        )
        // A hypothetical panel above the target, with the target lowered, proves
        // `max` is really taken on the display side too.
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 120, targetHz: 60) == 120)
        #expect(
            abs(
                InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120, targetHz: 60)
                    - (1_000.0 / 120.0)
            ) < epsilon
        )
    }

    @Test func budgetHzBoundaryIsExactlyTheTargetWhenDisplayMatchesIt() {
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 239) == 240)
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 240) == 240)
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 241) == 240)
    }

    @Test func invalidDisplayRatesFallBackWithoutDivideByZero() {
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 0) == 240)
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: -5) == 240)
        #expect(InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 0).isFinite)
        #expect(InteractionFrameBudgetPolicy.budgetHz(displayFPS: 120, targetHz: 0) == 120)
        #expect(InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120, targetHz: 0).isFinite)
    }

    @Test func budgetSourceNamesWhichSideWon() {
        #expect(InteractionFrameBudgetPolicy.budgetSource(displayFPS: 120) == "interaction_target_hz")
        #expect(InteractionFrameBudgetPolicy.budgetSource(displayFPS: 240) == "interaction_target_hz")
        #expect(
            InteractionFrameBudgetPolicy.budgetSource(displayFPS: 120, targetHz: 60)
                == "display_refresh_hz"
        )
    }

    @Test func stallBoundaryStaysAtThirtyHertz() {
        #expect(abs(InteractionFrameBudgetPolicy.stallMilliseconds - (1_000.0 / 30.0)) < epsilon)
        #expect(
            InteractionFrameBudgetPolicy.stallMilliseconds
                > InteractionFrameBudgetPolicy.budgetMilliseconds(displayFPS: 120)
        )
    }
}
