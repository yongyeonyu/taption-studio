import CoreGraphics

/// Shared visible sizing for textual app actions. The visible control stays
/// compact while callers keep a 44-point outer hit region where space allows.
enum TaptionControlMetrics {
    static let popupTitleFontSize: CGFloat = 16
    static let textButtonFontSize: CGFloat = 14
    static let textButtonVisibleHeight: CGFloat = 36
    static let minimumTouchTargetHeight: CGFloat = 44
    static let textButtonHorizontalPadding: CGFloat = 16
}
