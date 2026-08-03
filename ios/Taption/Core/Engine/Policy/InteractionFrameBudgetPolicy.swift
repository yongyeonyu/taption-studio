import Foundation
import TaptionCoreEngine

/// Source-compatible app seam for the package-owned interaction budgets.
nonisolated enum InteractionFrameBudgetPolicy {
    static let targetRefreshHz =
        TaptionCoreEngine.InteractionFrameBudgetPolicy.targetRefreshHz
    static let stallRefreshHz =
        TaptionCoreEngine.InteractionFrameBudgetPolicy.stallRefreshHz
    static let visiblePresentationRefreshHz =
        TaptionCoreEngine.InteractionFrameBudgetPolicy.visiblePresentationRefreshHz

    static func budgetHz(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> Int {
        TaptionCoreEngine.InteractionFrameBudgetPolicy.budgetHz(
            displayFPS: displayFPS,
            targetHz: targetHz
        )
    }

    static func budgetMilliseconds(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> Double {
        TaptionCoreEngine.InteractionFrameBudgetPolicy.budgetMilliseconds(
            displayFPS: displayFPS,
            targetHz: targetHz
        )
    }

    static func displayFrameMilliseconds(
        displayFPS: Int = visiblePresentationRefreshHz
    ) -> Double {
        TaptionCoreEngine.InteractionFrameBudgetPolicy.displayFrameMilliseconds(
            displayFPS: displayFPS
        )
    }

    static var visiblePresentationMilliseconds: Double {
        TaptionCoreEngine.InteractionFrameBudgetPolicy.visiblePresentationMilliseconds
    }

    static var stallMilliseconds: Double {
        TaptionCoreEngine.InteractionFrameBudgetPolicy.stallMilliseconds
    }

    static func budgetSource(
        displayFPS: Int = targetRefreshHz,
        targetHz: Int = targetRefreshHz
    ) -> String {
        TaptionCoreEngine.InteractionFrameBudgetPolicy.budgetSource(
            displayFPS: displayFPS,
            targetHz: targetHz
        )
    }
}
