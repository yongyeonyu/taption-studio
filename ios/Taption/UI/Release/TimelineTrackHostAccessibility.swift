import UIKit

enum TimelineTrackHostAccessibility {
    /// The retained playhead is decorative. The editor's semantic playhead and
    /// adjustable timeline controls remain the sole accessibility owners.
    static func configureDecorativeSurface(_ view: UIView) {
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
    }
}
