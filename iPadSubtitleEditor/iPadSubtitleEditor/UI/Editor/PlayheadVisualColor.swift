import SwiftUI

extension Color {
    static func playheadAccent(for state: PlayheadVisualState) -> Color {
        switch state {
        case .normal, .selected:
            return Color(red: 68.0 / 255.0, green: 1.0, blue: 136.0 / 255.0)
        case .moving:
            return Color(red: 191.0 / 255.0, green: 90.0 / 255.0, blue: 242.0 / 255.0)
        }
    }
}
