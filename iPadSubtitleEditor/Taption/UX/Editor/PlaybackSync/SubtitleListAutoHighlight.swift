import Foundation

enum SubtitleListAutoHighlight {
    static func shouldAutoScroll(
        previousActiveID: UUID?,
        nextActiveID: UUID?,
        allowsFollow: Bool
    ) -> Bool {
        guard allowsFollow,
              let nextActiveID,
              previousActiveID != nextActiveID else {
            return false
        }
        return true
    }

    static func rowAccessibilityValue(isActive: Bool, isOverlapping: Bool) -> String {
        switch (isActive, isOverlapping) {
        case (true, true):
            return "active overlap"
        case (true, false):
            return "active"
        case (false, true):
            return "overlap"
        case (false, false):
            return "ok"
        }
    }
}
