import CoreGraphics

/// Layout-neutral progress policy shared by the iPad and iPhone menu adapters.
public enum BottomMenuProgressPresentation {
    public static let barHeight: CGFloat = 4
    public static let minimumVisibleFillFraction: CGFloat = 0.22
    public static let progressLayerZIndex: Double = 8
    public static let progressUsesLayoutNeutralOverlay = true

    public static func showsInlineSTTProgress(isPhone: Bool) -> Bool {
        !isPhone
    }

    public static func usesSolidSTTActivityTint(
        isRecognizing: Bool,
        showsInlineProgress: Bool
    ) -> Bool {
        isRecognizing && !showsInlineProgress
    }

    public static func visibleFillFraction(_ progressFraction: Double) -> CGFloat {
        guard progressFraction.isFinite else { return minimumVisibleFillFraction }
        return min(1, max(minimumVisibleFillFraction, CGFloat(progressFraction)))
    }

    public static func videoAnalysisIndicatorActive(
        isVADSpeechRegionLoading: Bool,
        clipAnalysisProgress: Double?
    ) -> Bool {
        _ = isVADSpeechRegionLoading
        return clipAnalysisProgress != nil
    }
}
